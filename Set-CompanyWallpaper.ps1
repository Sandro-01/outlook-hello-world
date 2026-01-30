<#
.SYNOPSIS
    Imposta lo sfondo aziendale per desktop e schermata di blocco.

.DESCRIPTION
    Questo script configura lo sfondo del desktop e della schermata di blocco
    con un'immagine aziendale, impedendo agli utenti di modificarlo.

.PARAMETER WallpaperUrl
    URL da cui scaricare l'immagine dello sfondo (opzionale se si usa WallpaperPath)

.PARAMETER WallpaperPath
    Percorso locale dell'immagine dello sfondo

.PARAMETER LockscreenUrl
    URL da cui scaricare l'immagine della schermata di blocco (opzionale)

.PARAMETER LockscreenPath
    Percorso locale dell'immagine della schermata di blocco

.EXAMPLE
    .\Set-CompanyWallpaper.ps1 -WallpaperPath "C:\Company\wallpaper.jpg" -LockscreenPath "C:\Company\lockscreen.jpg"

.NOTES
    Autore: IT Department
    Richiede privilegi di amministratore
#>

[CmdletBinding()]
param(
    [Parameter()]
    [string]$WallpaperUrl,

    [Parameter()]
    [string]$WallpaperPath = "C:\Company\Wallpapers\desktop.jpg",

    [Parameter()]
    [string]$LockscreenUrl,

    [Parameter()]
    [string]$LockscreenPath = "C:\Company\Wallpapers\lockscreen.jpg"
)

#Requires -RunAsAdministrator

$ErrorActionPreference = "Stop"

# Funzione per logging
function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $logMessage = "[$timestamp] [$Level] $Message"
    Write-Host $logMessage
    Add-Content -Path "C:\Company\Logs\wallpaper.log" -Value $logMessage -ErrorAction SilentlyContinue
}

# Crea le cartelle necessarie
function Initialize-Folders {
    $folders = @(
        "C:\Company\Wallpapers",
        "C:\Company\Logs"
    )

    foreach ($folder in $folders) {
        if (-not (Test-Path $folder)) {
            New-Item -ItemType Directory -Path $folder -Force | Out-Null
            Write-Log "Creata cartella: $folder"
        }
    }
}

# Scarica l'immagine da URL
function Get-ImageFromUrl {
    param(
        [string]$Url,
        [string]$DestinationPath
    )

    try {
        Write-Log "Download immagine da: $Url"
        Invoke-WebRequest -Uri $Url -OutFile $DestinationPath -UseBasicParsing
        Write-Log "Immagine salvata in: $DestinationPath"
        return $true
    }
    catch {
        Write-Log "Errore nel download: $_" -Level "ERROR"
        return $false
    }
}

# Imposta il wallpaper del desktop
function Set-DesktopWallpaper {
    param([string]$ImagePath)

    if (-not (Test-Path $ImagePath)) {
        Write-Log "Immagine wallpaper non trovata: $ImagePath" -Level "ERROR"
        return $false
    }

    try {
        # Metodo 1: Registry per tutti gli utenti
        $regPath = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\PersonalizationCSP"

        if (-not (Test-Path $regPath)) {
            New-Item -Path $regPath -Force | Out-Null
        }

        # Imposta wallpaper
        Set-ItemProperty -Path $regPath -Name "DesktopImagePath" -Value $ImagePath -Type String
        Set-ItemProperty -Path $regPath -Name "DesktopImageUrl" -Value $ImagePath -Type String
        Set-ItemProperty -Path $regPath -Name "DesktopImageStatus" -Value 1 -Type DWord

        Write-Log "Wallpaper desktop impostato: $ImagePath"

        # Blocca la modifica del wallpaper
        $policyPath = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System"
        if (-not (Test-Path $policyPath)) {
            New-Item -Path $policyPath -Force | Out-Null
        }
        Set-ItemProperty -Path $policyPath -Name "Wallpaper" -Value $ImagePath -Type String
        Set-ItemProperty -Path $policyPath -Name "WallpaperStyle" -Value "10" -Type String  # 10 = Fill

        # Disabilita la modifica dello sfondo tramite policy
        $activeDesktopPath = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\ActiveDesktop"
        if (-not (Test-Path $activeDesktopPath)) {
            New-Item -Path $activeDesktopPath -Force | Out-Null
        }
        Set-ItemProperty -Path $activeDesktopPath -Name "NoChangingWallPaper" -Value 1 -Type DWord

        Write-Log "Modifica wallpaper bloccata per gli utenti"
        return $true
    }
    catch {
        Write-Log "Errore nell'impostazione del wallpaper: $_" -Level "ERROR"
        return $false
    }
}

# Imposta la schermata di blocco
function Set-LockScreen {
    param([string]$ImagePath)

    if (-not (Test-Path $ImagePath)) {
        Write-Log "Immagine lockscreen non trovata: $ImagePath" -Level "ERROR"
        return $false
    }

    try {
        # Imposta lockscreen tramite PersonalizationCSP
        $regPath = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\PersonalizationCSP"

        if (-not (Test-Path $regPath)) {
            New-Item -Path $regPath -Force | Out-Null
        }

        Set-ItemProperty -Path $regPath -Name "LockScreenImagePath" -Value $ImagePath -Type String
        Set-ItemProperty -Path $regPath -Name "LockScreenImageUrl" -Value $ImagePath -Type String
        Set-ItemProperty -Path $regPath -Name "LockScreenImageStatus" -Value 1 -Type DWord

        Write-Log "Schermata di blocco impostata: $ImagePath"

        # Blocca la modifica della schermata di blocco
        $personalizePath = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Personalization"
        if (-not (Test-Path $personalizePath)) {
            New-Item -Path $personalizePath -Force | Out-Null
        }

        Set-ItemProperty -Path $personalizePath -Name "LockScreenImage" -Value $ImagePath -Type String
        Set-ItemProperty -Path $personalizePath -Name "NoChangingLockScreen" -Value 1 -Type DWord

        # Disabilita Windows Spotlight (suggerimenti sulla lockscreen)
        $cloudContentPath = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent"
        if (-not (Test-Path $cloudContentPath)) {
            New-Item -Path $cloudContentPath -Force | Out-Null
        }
        Set-ItemProperty -Path $cloudContentPath -Name "DisableWindowsSpotlightFeatures" -Value 1 -Type DWord
        Set-ItemProperty -Path $cloudContentPath -Name "DisableWindowsSpotlightOnLockScreen" -Value 1 -Type DWord

        Write-Log "Modifica schermata di blocco bloccata per gli utenti"
        return $true
    }
    catch {
        Write-Log "Errore nell'impostazione della lockscreen: $_" -Level "ERROR"
        return $false
    }
}

# Applica le impostazioni per l'utente corrente (fallback)
function Set-CurrentUserWallpaper {
    param([string]$ImagePath)

    try {
        Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

public class Wallpaper {
    [DllImport("user32.dll", CharSet = CharSet.Auto)]
    public static extern int SystemParametersInfo(int uAction, int uParam, string lpvParam, int fuWinIni);
}
"@

        $SPI_SETDESKWALLPAPER = 0x0014
        $SPIF_UPDATEINIFILE = 0x01
        $SPIF_SENDCHANGE = 0x02

        [Wallpaper]::SystemParametersInfo($SPI_SETDESKWALLPAPER, 0, $ImagePath, $SPIF_UPDATEINIFILE -bor $SPIF_SENDCHANGE)

        Write-Log "Wallpaper applicato all'utente corrente"
    }
    catch {
        Write-Log "Errore nell'applicazione immediata del wallpaper: $_" -Level "WARNING"
    }
}

# Main
Write-Log "=== Avvio configurazione sfondo aziendale ==="

# Inizializza le cartelle
Initialize-Folders

# Download immagini se specificati URL
if ($WallpaperUrl) {
    Get-ImageFromUrl -Url $WallpaperUrl -DestinationPath $WallpaperPath
}

if ($LockscreenUrl) {
    Get-ImageFromUrl -Url $LockscreenUrl -DestinationPath $LockscreenPath
}

# Verifica che le immagini esistano
if (-not (Test-Path $WallpaperPath)) {
    Write-Log "ATTENZIONE: Immagine wallpaper non presente in $WallpaperPath" -Level "WARNING"
    Write-Log "Copiare l'immagine nella posizione indicata prima di eseguire lo script"
}

if (-not (Test-Path $LockscreenPath)) {
    Write-Log "ATTENZIONE: Immagine lockscreen non presente in $LockscreenPath" -Level "WARNING"
    Write-Log "Copiare l'immagine nella posizione indicata prima di eseguire lo script"
}

# Imposta wallpaper desktop
if (Test-Path $WallpaperPath) {
    $resultWallpaper = Set-DesktopWallpaper -ImagePath $WallpaperPath
    Set-CurrentUserWallpaper -ImagePath $WallpaperPath
}

# Imposta lockscreen
if (Test-Path $LockscreenPath) {
    $resultLockscreen = Set-LockScreen -ImagePath $LockscreenPath
}

Write-Log "=== Configurazione completata ==="
Write-Log "Potrebbe essere necessario un riavvio per applicare tutte le modifiche"

# Riepilogo
Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "RIEPILOGO CONFIGURAZIONE" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Wallpaper Desktop: $WallpaperPath"
Write-Host "Lockscreen: $LockscreenPath"
Write-Host "Log: C:\Company\Logs\wallpaper.log"
Write-Host "`nGli utenti NON potranno modificare lo sfondo." -ForegroundColor Yellow
Write-Host "Riavviare il computer per applicare le modifiche." -ForegroundColor Yellow
