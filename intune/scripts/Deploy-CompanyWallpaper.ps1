<#
.SYNOPSIS
    Script di deployment per Intune - Scarica e installa le immagini aziendali.

.DESCRIPTION
    Questo script viene eseguito da Intune per:
    1. Creare la cartella locale per le immagini
    2. Scaricare le immagini da Azure Blob Storage o SharePoint
    3. Impostare le chiavi di registro per wallpaper e lockscreen
    4. Bloccare le modifiche da parte degli utenti

.NOTES
    Deployment: Intune > Devices > Scripts
    Esegui come: System
    Esegui in contesto a 64 bit: Si
#>

$ErrorActionPreference = "Stop"

#region === CONFIGURAZIONE - MODIFICARE QUESTI VALORI ===

# URL delle immagini (Azure Blob Storage, SharePoint, o altro URL pubblico/con SAS token)
$DesktopWallpaperUrl = "https://YOURSTORAGEACCOUNT.blob.core.windows.net/wallpapers/desktop.jpg?sv=YOUR_SAS_TOKEN"
$LockscreenImageUrl = "https://YOURSTORAGEACCOUNT.blob.core.windows.net/wallpapers/lockscreen.jpg?sv=YOUR_SAS_TOKEN"

# Percorsi locali dove salvare le immagini
$LocalWallpaperPath = "C:\Company\Wallpapers\desktop.jpg"
$LocalLockscreenPath = "C:\Company\Wallpapers\lockscreen.jpg"

# Cartella locale
$LocalFolder = "C:\Company\Wallpapers"

# Log file
$LogFile = "C:\Company\Logs\WallpaperDeployment.log"

#endregion

#region === FUNZIONI ===

function Write-Log {
    param(
        [string]$Message,
        [string]$Level = "INFO"
    )
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $logEntry = "[$timestamp] [$Level] $Message"

    # Crea cartella log se non esiste
    $logFolder = Split-Path -Path $LogFile -Parent
    if (-not (Test-Path $logFolder)) {
        New-Item -ItemType Directory -Path $logFolder -Force | Out-Null
    }

    Add-Content -Path $LogFile -Value $logEntry -ErrorAction SilentlyContinue
    Write-Output $logEntry
}

function Download-Image {
    param(
        [string]$Url,
        [string]$DestinationPath
    )

    try {
        Write-Log "Downloading: $Url"

        # Crea cartella se non esiste
        $folder = Split-Path -Path $DestinationPath -Parent
        if (-not (Test-Path $folder)) {
            New-Item -ItemType Directory -Path $folder -Force | Out-Null
        }

        # Download con retry
        $maxRetries = 3
        $retryCount = 0
        $success = $false

        while (-not $success -and $retryCount -lt $maxRetries) {
            try {
                Invoke-WebRequest -Uri $Url -OutFile $DestinationPath -UseBasicParsing -TimeoutSec 60
                $success = $true
                Write-Log "Download completato: $DestinationPath"
            }
            catch {
                $retryCount++
                Write-Log "Tentativo $retryCount fallito: $_" -Level "WARNING"
                if ($retryCount -lt $maxRetries) {
                    Start-Sleep -Seconds 5
                }
            }
        }

        if (-not $success) {
            throw "Download fallito dopo $maxRetries tentativi"
        }

        return $true
    }
    catch {
        Write-Log "Errore download: $_" -Level "ERROR"
        return $false
    }
}

function Set-WallpaperRegistry {
    param(
        [string]$WallpaperPath,
        [string]$LockscreenPath
    )

    try {
        # === PERSONALIZATION CSP (per Intune) ===
        $cspPath = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\PersonalizationCSP"

        if (-not (Test-Path $cspPath)) {
            New-Item -Path $cspPath -Force | Out-Null
        }

        # Desktop Wallpaper
        if (Test-Path $WallpaperPath) {
            Set-ItemProperty -Path $cspPath -Name "DesktopImagePath" -Value $WallpaperPath -Type String
            Set-ItemProperty -Path $cspPath -Name "DesktopImageUrl" -Value $WallpaperPath -Type String
            Set-ItemProperty -Path $cspPath -Name "DesktopImageStatus" -Value 1 -Type DWord
            Write-Log "Desktop wallpaper configurato: $WallpaperPath"
        }

        # Lockscreen
        if (Test-Path $LockscreenPath) {
            Set-ItemProperty -Path $cspPath -Name "LockScreenImagePath" -Value $LockscreenPath -Type String
            Set-ItemProperty -Path $cspPath -Name "LockScreenImageUrl" -Value $LockscreenPath -Type String
            Set-ItemProperty -Path $cspPath -Name "LockScreenImageStatus" -Value 1 -Type DWord
            Write-Log "Lockscreen configurata: $LockscreenPath"
        }

        # === BLOCCO MODIFICHE WALLPAPER ===
        $policyPath = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System"
        if (-not (Test-Path $policyPath)) {
            New-Item -Path $policyPath -Force | Out-Null
        }
        Set-ItemProperty -Path $policyPath -Name "Wallpaper" -Value $WallpaperPath -Type String
        Set-ItemProperty -Path $policyPath -Name "WallpaperStyle" -Value "10" -Type String

        $activeDesktopPath = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\ActiveDesktop"
        if (-not (Test-Path $activeDesktopPath)) {
            New-Item -Path $activeDesktopPath -Force | Out-Null
        }
        Set-ItemProperty -Path $activeDesktopPath -Name "NoChangingWallPaper" -Value 1 -Type DWord
        Write-Log "Modifica wallpaper bloccata"

        # === BLOCCO MODIFICHE LOCKSCREEN ===
        $personalizePath = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Personalization"
        if (-not (Test-Path $personalizePath)) {
            New-Item -Path $personalizePath -Force | Out-Null
        }
        Set-ItemProperty -Path $personalizePath -Name "LockScreenImage" -Value $LockscreenPath -Type String
        Set-ItemProperty -Path $personalizePath -Name "NoChangingLockScreen" -Value 1 -Type DWord
        Write-Log "Modifica lockscreen bloccata"

        # === DISABILITA WINDOWS SPOTLIGHT ===
        $cloudContentPath = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent"
        if (-not (Test-Path $cloudContentPath)) {
            New-Item -Path $cloudContentPath -Force | Out-Null
        }
        Set-ItemProperty -Path $cloudContentPath -Name "DisableWindowsSpotlightFeatures" -Value 1 -Type DWord
        Set-ItemProperty -Path $cloudContentPath -Name "DisableWindowsSpotlightOnLockScreen" -Value 1 -Type DWord
        Set-ItemProperty -Path $cloudContentPath -Name "DisableWindowsConsumerFeatures" -Value 1 -Type DWord
        Set-ItemProperty -Path $cloudContentPath -Name "DisableTailoredExperiencesWithDiagnosticData" -Value 1 -Type DWord
        Write-Log "Windows Spotlight disabilitato"

        return $true
    }
    catch {
        Write-Log "Errore configurazione registry: $_" -Level "ERROR"
        return $false
    }
}

#endregion

#region === MAIN ===

Write-Log "========== INIZIO DEPLOYMENT WALLPAPER AZIENDALE =========="
Write-Log "Computer: $env:COMPUTERNAME"
Write-Log "User: $env:USERNAME"

# Step 1: Crea cartella locale
Write-Log "Step 1: Creazione cartella locale"
if (-not (Test-Path $LocalFolder)) {
    New-Item -ItemType Directory -Path $LocalFolder -Force | Out-Null
    Write-Log "Cartella creata: $LocalFolder"
}

# Step 2: Download immagini
Write-Log "Step 2: Download immagini"

$wallpaperDownloaded = $false
$lockscreenDownloaded = $false

if ($DesktopWallpaperUrl -and $DesktopWallpaperUrl -notlike "*YOURSTORAGEACCOUNT*") {
    $wallpaperDownloaded = Download-Image -Url $DesktopWallpaperUrl -DestinationPath $LocalWallpaperPath
}
else {
    Write-Log "URL wallpaper non configurato - verificare se l'immagine esiste gia" -Level "WARNING"
    if (Test-Path $LocalWallpaperPath) {
        $wallpaperDownloaded = $true
        Write-Log "Immagine wallpaper esistente trovata"
    }
}

if ($LockscreenImageUrl -and $LockscreenImageUrl -notlike "*YOURSTORAGEACCOUNT*") {
    $lockscreenDownloaded = Download-Image -Url $LockscreenImageUrl -DestinationPath $LocalLockscreenPath
}
else {
    Write-Log "URL lockscreen non configurato - verificare se l'immagine esiste gia" -Level "WARNING"
    if (Test-Path $LocalLockscreenPath) {
        $lockscreenDownloaded = $true
        Write-Log "Immagine lockscreen esistente trovata"
    }
}

# Step 3: Configura registry
Write-Log "Step 3: Configurazione registry"
$registryConfigured = Set-WallpaperRegistry -WallpaperPath $LocalWallpaperPath -LockscreenPath $LocalLockscreenPath

# Step 4: Verifica
Write-Log "Step 4: Verifica configurazione"
$verification = @{
    WallpaperExists = Test-Path $LocalWallpaperPath
    LockscreenExists = Test-Path $LocalLockscreenPath
    RegistrySet = $registryConfigured
}

Write-Log "Risultati verifica:"
Write-Log "  - Wallpaper presente: $($verification.WallpaperExists)"
Write-Log "  - Lockscreen presente: $($verification.LockscreenExists)"
Write-Log "  - Registry configurato: $($verification.RegistrySet)"

if ($verification.WallpaperExists -and $verification.LockscreenExists -and $verification.RegistrySet) {
    Write-Log "========== DEPLOYMENT COMPLETATO CON SUCCESSO =========="
    exit 0
}
else {
    Write-Log "========== DEPLOYMENT COMPLETATO CON AVVISI ==========" -Level "WARNING"
    exit 0  # Exit 0 per non bloccare Intune, ma con log degli avvisi
}

#endregion
