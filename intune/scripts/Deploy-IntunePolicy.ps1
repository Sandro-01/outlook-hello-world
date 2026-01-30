<#
.SYNOPSIS
    Crea e assegna le policy Intune per wallpaper aziendale usando Microsoft Graph.

.DESCRIPTION
    Questo script:
    1. Crea un Configuration Profile personalizzato (OMA-URI)
    2. Crea un Device Restrictions Profile
    3. Assegna entrambi i profili al gruppo Azure AD specificato

.PARAMETER GroupId
    ID del gruppo Azure AD a cui assegnare le policy

.PARAMETER GroupName
    Nome del gruppo Azure AD (alternativo a GroupId)

.EXAMPLE
    .\Deploy-IntunePolicy.ps1 -GroupName "SG-Intune-CompanyWallpaper"

.NOTES
    Prerequisiti:
    - Modulo Microsoft.Graph installato
    - Permessi: DeviceManagementConfiguration.ReadWrite.All
#>

[CmdletBinding()]
param(
    [Parameter()]
    [string]$GroupId,

    [Parameter()]
    [string]$GroupName = "SG-Intune-CompanyWallpaper"
)

#region === CONFIGURAZIONE ===

$WallpaperPath = "C:\Company\Wallpapers\desktop.jpg"
$LockscreenPath = "C:\Company\Wallpapers\lockscreen.jpg"

#endregion

# Importa moduli necessari
$requiredModules = @(
    "Microsoft.Graph.Authentication",
    "Microsoft.Graph.Groups",
    "Microsoft.Graph.DeviceManagement"
)

foreach ($module in $requiredModules) {
    if (-not (Get-Module -ListAvailable -Name $module)) {
        Write-Host "Installazione modulo $module..." -ForegroundColor Yellow
        Install-Module $module -Scope CurrentUser -Force
    }
    Import-Module $module
}

# Connessione a Microsoft Graph
Write-Host "Connessione a Microsoft Graph..." -ForegroundColor Cyan
Connect-MgGraph -Scopes "DeviceManagementConfiguration.ReadWrite.All", "Group.Read.All"

# Ottieni Group ID se non specificato
if (-not $GroupId) {
    Write-Host "Ricerca gruppo '$GroupName'..." -ForegroundColor Cyan
    $group = Get-MgGroup -Filter "displayName eq '$GroupName'"
    if (-not $group) {
        Write-Host "Gruppo non trovato! Esegui prima Create-AzureADGroup.ps1" -ForegroundColor Red
        exit 1
    }
    $GroupId = $group.Id
    Write-Host "Group ID trovato: $GroupId" -ForegroundColor Green
}

#region === CREAZIONE PROFILO OMA-URI ===

Write-Host "`nCreazione Configuration Profile (OMA-URI)..." -ForegroundColor Cyan

$omaUriPolicyName = "Company Wallpaper - OMA-URI Configuration"

# Verifica se esiste già
$existingPolicy = Invoke-MgGraphRequest -Method GET -Uri "https://graph.microsoft.com/beta/deviceManagement/deviceConfigurations" |
    Select-Object -ExpandProperty value |
    Where-Object { $_.displayName -eq $omaUriPolicyName }

if ($existingPolicy) {
    Write-Host "Policy OMA-URI già esistente: $($existingPolicy.id)" -ForegroundColor Yellow
    $omaUriPolicyId = $existingPolicy.id
}
else {
    $omaUriPolicy = @{
        "@odata.type"  = "#microsoft.graph.windows10CustomConfiguration"
        displayName    = $omaUriPolicyName
        description    = "Configura wallpaper desktop e lockscreen aziendali tramite OMA-URI. Gli utenti non possono modificare lo sfondo."
        omaSettings    = @(
            @{
                "@odata.type" = "#microsoft.graph.omaSettingString"
                displayName   = "Desktop Wallpaper Path"
                description   = "Percorso immagine wallpaper desktop"
                omaUri        = "./Vendor/MSFT/Personalization/DesktopImageUrl"
                value         = $WallpaperPath
            },
            @{
                "@odata.type" = "#microsoft.graph.omaSettingInteger"
                displayName   = "Desktop Wallpaper Status"
                description   = "Abilita wallpaper desktop"
                omaUri        = "./Vendor/MSFT/Personalization/DesktopImageStatus"
                value         = 1
            },
            @{
                "@odata.type" = "#microsoft.graph.omaSettingString"
                displayName   = "Lockscreen Image Path"
                description   = "Percorso immagine lockscreen"
                omaUri        = "./Vendor/MSFT/Personalization/LockScreenImageUrl"
                value         = $LockscreenPath
            },
            @{
                "@odata.type" = "#microsoft.graph.omaSettingInteger"
                displayName   = "Lockscreen Status"
                description   = "Abilita lockscreen"
                omaUri        = "./Vendor/MSFT/Personalization/LockScreenImageStatus"
                value         = 1
            }
        )
    }

    $response = Invoke-MgGraphRequest -Method POST -Uri "https://graph.microsoft.com/beta/deviceManagement/deviceConfigurations" -Body ($omaUriPolicy | ConvertTo-Json -Depth 10)
    $omaUriPolicyId = $response.id
    Write-Host "Policy OMA-URI creata: $omaUriPolicyId" -ForegroundColor Green
}

#endregion

#region === CREAZIONE PROFILO DEVICE RESTRICTIONS ===

Write-Host "`nCreazione Device Restrictions Profile..." -ForegroundColor Cyan

$restrictionsPolicyName = "Company Wallpaper - Device Restrictions"

$existingRestrictions = Invoke-MgGraphRequest -Method GET -Uri "https://graph.microsoft.com/beta/deviceManagement/deviceConfigurations" |
    Select-Object -ExpandProperty value |
    Where-Object { $_.displayName -eq $restrictionsPolicyName }

if ($existingRestrictions) {
    Write-Host "Policy Restrictions già esistente: $($existingRestrictions.id)" -ForegroundColor Yellow
    $restrictionsPolicyId = $existingRestrictions.id
}
else {
    $restrictionsPolicy = @{
        "@odata.type"                              = "#microsoft.graph.windows10GeneralConfiguration"
        displayName                                = $restrictionsPolicyName
        description                                = "Blocca la modifica di wallpaper e lockscreen. Disabilita Windows Spotlight."
        personalizationDesktopImageUrl             = $WallpaperPath
        personalizationLockScreenImageUrl          = $LockscreenPath
        windowsSpotlightBlocked                    = $true
        windowsSpotlightBlockOnActionCenter        = $true
        windowsSpotlightBlockTailoredExperiences   = $true
        windowsSpotlightBlockThirdPartyNotifications = $true
        windowsSpotlightBlockWelcomeExperience     = $true
        windowsSpotlightBlockWindowsTips           = $true
        lockScreenBlockCortana                     = $true
    }

    $response = Invoke-MgGraphRequest -Method POST -Uri "https://graph.microsoft.com/beta/deviceManagement/deviceConfigurations" -Body ($restrictionsPolicy | ConvertTo-Json -Depth 10)
    $restrictionsPolicyId = $response.id
    Write-Host "Policy Restrictions creata: $restrictionsPolicyId" -ForegroundColor Green
}

#endregion

#region === ASSEGNAZIONE POLICY AL GRUPPO ===

Write-Host "`nAssegnazione policy al gruppo..." -ForegroundColor Cyan

$assignment = @{
    assignments = @(
        @{
            target = @{
                "@odata.type" = "#microsoft.graph.groupAssignmentTarget"
                groupId       = $GroupId
            }
        }
    )
}

# Assegna OMA-URI Policy
try {
    Invoke-MgGraphRequest -Method POST -Uri "https://graph.microsoft.com/beta/deviceManagement/deviceConfigurations/$omaUriPolicyId/assign" -Body ($assignment | ConvertTo-Json -Depth 10)
    Write-Host "Policy OMA-URI assegnata al gruppo" -ForegroundColor Green
}
catch {
    Write-Host "Errore assegnazione OMA-URI (potrebbe essere già assegnata): $_" -ForegroundColor Yellow
}

# Assegna Restrictions Policy
try {
    Invoke-MgGraphRequest -Method POST -Uri "https://graph.microsoft.com/beta/deviceManagement/deviceConfigurations/$restrictionsPolicyId/assign" -Body ($assignment | ConvertTo-Json -Depth 10)
    Write-Host "Policy Restrictions assegnata al gruppo" -ForegroundColor Green
}
catch {
    Write-Host "Errore assegnazione Restrictions (potrebbe essere già assegnata): $_" -ForegroundColor Yellow
}

#endregion

#region === RIEPILOGO ===

Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "DEPLOYMENT COMPLETATO" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Policy create e assegnate:" -ForegroundColor White
Write-Host "  1. $omaUriPolicyName" -ForegroundColor Gray
Write-Host "     ID: $omaUriPolicyId" -ForegroundColor Gray
Write-Host "  2. $restrictionsPolicyName" -ForegroundColor Gray
Write-Host "     ID: $restrictionsPolicyId" -ForegroundColor Gray
Write-Host ""
Write-Host "Gruppo target:" -ForegroundColor White
Write-Host "  Nome: $GroupName" -ForegroundColor Gray
Write-Host "  ID: $GroupId" -ForegroundColor Gray
Write-Host ""
Write-Host "NOTA: Le immagini devono essere distribuite sui dispositivi!" -ForegroundColor Yellow
Write-Host "Usa lo script Deploy-CompanyWallpaper.ps1 come Intune Script o Remediation."
Write-Host ""

#endregion

Disconnect-MgGraph
