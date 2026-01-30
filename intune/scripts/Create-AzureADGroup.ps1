<#
.SYNOPSIS
    Crea il gruppo Azure AD per l'assegnazione delle policy wallpaper.

.DESCRIPTION
    Questo script crea un gruppo Azure AD (statico o dinamico) che verrà usato
    per assegnare le policy Intune per wallpaper e lockscreen.

.PARAMETER GroupType
    Tipo di gruppo: "Static" o "Dynamic"

.PARAMETER GroupName
    Nome del gruppo (default: "SG-Intune-CompanyWallpaper")

.EXAMPLE
    # Gruppo statico (membri aggiunti manualmente)
    .\Create-AzureADGroup.ps1 -GroupType Static

    # Gruppo dinamico (tutti i dispositivi Windows)
    .\Create-AzureADGroup.ps1 -GroupType Dynamic

.NOTES
    Prerequisiti:
    - Modulo Microsoft.Graph installato
    - Permessi: Group.ReadWrite.All, Directory.ReadWrite.All
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet("Static", "Dynamic")]
    [string]$GroupType,

    [Parameter()]
    [string]$GroupName = "SG-Intune-CompanyWallpaper",

    [Parameter()]
    [string]$GroupDescription = "Gruppo per assegnazione policy wallpaper e lockscreen aziendali"
)

# Verifica e importa modulo Microsoft.Graph
if (-not (Get-Module -ListAvailable -Name Microsoft.Graph)) {
    Write-Host "Installazione modulo Microsoft.Graph..." -ForegroundColor Yellow
    Install-Module Microsoft.Graph -Scope CurrentUser -Force
}

Import-Module Microsoft.Graph.Groups
Import-Module Microsoft.Graph.Identity.DirectoryManagement

# Connessione a Microsoft Graph
Write-Host "Connessione a Microsoft Graph..." -ForegroundColor Cyan
Connect-MgGraph -Scopes "Group.ReadWrite.All", "Directory.ReadWrite.All"

# Verifica se il gruppo esiste già
$existingGroup = Get-MgGroup -Filter "displayName eq '$GroupName'" -ErrorAction SilentlyContinue

if ($existingGroup) {
    Write-Host "Il gruppo '$GroupName' esiste già!" -ForegroundColor Yellow
    Write-Host "Group ID: $($existingGroup.Id)"
    exit 0
}

# Creazione gruppo
Write-Host "Creazione gruppo '$GroupName'..." -ForegroundColor Cyan

if ($GroupType -eq "Static") {
    # Gruppo statico - i membri vengono aggiunti manualmente
    $groupParams = @{
        DisplayName        = $GroupName
        Description        = $GroupDescription
        MailEnabled        = $false
        MailNickname       = $GroupName.Replace(" ", "").Replace("-", "")
        SecurityEnabled    = $true
        GroupTypes         = @()
    }

    $newGroup = New-MgGroup -BodyParameter $groupParams

    Write-Host "`nGruppo STATICO creato con successo!" -ForegroundColor Green
    Write-Host "Group ID: $($newGroup.Id)" -ForegroundColor Cyan
    Write-Host "`nProssimi passi:" -ForegroundColor Yellow
    Write-Host "1. Vai su Azure Portal > Azure Active Directory > Groups"
    Write-Host "2. Seleziona il gruppo '$GroupName'"
    Write-Host "3. Aggiungi i dispositivi o utenti manualmente"
}
else {
    # Gruppo dinamico - membership basata su regole

    # Opzione 1: Tutti i dispositivi Windows
    $dynamicRuleAllWindows = '(device.deviceOSType -eq "Windows")'

    # Opzione 2: Solo dispositivi Windows gestiti da Intune
    $dynamicRuleIntuneManaged = '(device.deviceOSType -eq "Windows") and (device.managementType -eq "MDM")'

    # Opzione 3: Dispositivi Windows in un dominio specifico
    # $dynamicRuleDomain = '(device.deviceOSType -eq "Windows") and (device.deviceOwnership -eq "Company")'

    # Usa la regola per dispositivi Intune-managed
    $membershipRule = $dynamicRuleIntuneManaged

    $groupParams = @{
        DisplayName                   = $GroupName
        Description                   = "$GroupDescription (Gruppo dinamico)"
        MailEnabled                   = $false
        MailNickname                  = $GroupName.Replace(" ", "").Replace("-", "")
        SecurityEnabled               = $true
        GroupTypes                    = @("DynamicMembership")
        MembershipRule                = $membershipRule
        MembershipRuleProcessingState = "On"
    }

    $newGroup = New-MgGroup -BodyParameter $groupParams

    Write-Host "`nGruppo DINAMICO creato con successo!" -ForegroundColor Green
    Write-Host "Group ID: $($newGroup.Id)" -ForegroundColor Cyan
    Write-Host "Membership Rule: $membershipRule" -ForegroundColor Gray
    Write-Host "`nIl gruppo si popolerà automaticamente con tutti i dispositivi Windows gestiti da Intune."
}

Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "RIEPILOGO" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Nome Gruppo: $GroupName"
Write-Host "Tipo: $GroupType"
Write-Host "Group ID: $($newGroup.Id)"
Write-Host "`nUsa questo Group ID per assegnare le policy Intune."

# Output Group ID per uso successivo
$newGroup.Id | Out-File -FilePath ".\group-id.txt" -Force
Write-Host "`nGroup ID salvato in: .\group-id.txt"

# Disconnessione
Disconnect-MgGraph
