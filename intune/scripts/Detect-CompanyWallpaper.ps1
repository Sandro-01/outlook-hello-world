<#
.SYNOPSIS
    Script di detection per Intune - Verifica se il wallpaper aziendale è configurato.

.DESCRIPTION
    Questo script viene usato da Intune Proactive Remediation per verificare
    se il wallpaper e la lockscreen aziendali sono correttamente configurati.

    Exit 0 = Compliant (configurato correttamente)
    Exit 1 = Non-Compliant (richiede remediation)

.NOTES
    Deployment: Intune > Devices > Remediations
    Esegui come: System
#>

$WallpaperPath = "C:\Company\Wallpapers\desktop.jpg"
$LockscreenPath = "C:\Company\Wallpapers\lockscreen.jpg"

$issues = @()

# Verifica file wallpaper
if (-not (Test-Path $WallpaperPath)) {
    $issues += "Wallpaper file mancante: $WallpaperPath"
}

# Verifica file lockscreen
if (-not (Test-Path $LockscreenPath)) {
    $issues += "Lockscreen file mancante: $LockscreenPath"
}

# Verifica registry PersonalizationCSP
$cspPath = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\PersonalizationCSP"
if (Test-Path $cspPath) {
    $desktopStatus = Get-ItemProperty -Path $cspPath -Name "DesktopImageStatus" -ErrorAction SilentlyContinue
    $lockscreenStatus = Get-ItemProperty -Path $cspPath -Name "LockScreenImageStatus" -ErrorAction SilentlyContinue

    if ($desktopStatus.DesktopImageStatus -ne 1) {
        $issues += "Desktop wallpaper non configurato in PersonalizationCSP"
    }
    if ($lockscreenStatus.LockScreenImageStatus -ne 1) {
        $issues += "Lockscreen non configurata in PersonalizationCSP"
    }
}
else {
    $issues += "Chiave PersonalizationCSP mancante"
}

# Verifica blocco modifiche
$activeDesktopPath = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\ActiveDesktop"
if (Test-Path $activeDesktopPath) {
    $noChanging = Get-ItemProperty -Path $activeDesktopPath -Name "NoChangingWallPaper" -ErrorAction SilentlyContinue
    if ($noChanging.NoChangingWallPaper -ne 1) {
        $issues += "Blocco modifica wallpaper non attivo"
    }
}
else {
    $issues += "Policy ActiveDesktop mancante"
}

# Risultato
if ($issues.Count -eq 0) {
    Write-Output "COMPLIANT: Wallpaper aziendale configurato correttamente"
    exit 0
}
else {
    Write-Output "NON-COMPLIANT: $($issues -join '; ')"
    exit 1
}
