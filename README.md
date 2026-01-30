# Company Wallpaper & Lockscreen Configuration

Configurazione per impostare lo sfondo aziendale (desktop e schermata di blocco) per tutti gli utenti, impedendo loro di modificarlo.

## Quick Start - Intune con Gruppo AD

**Per l'implementazione completa con Intune e Azure AD, segui la guida: [GUIDA-INTUNE-AD.md](GUIDA-INTUNE-AD.md)**

## Requisiti

- Windows 10/11 Pro, Enterprise o Education
- Privilegi di amministratore
- Immagini in formato JPG o PNG (consigliato: 1920x1080 o superiore)
- Per Intune: licenze Microsoft 365 E3/E5 o Intune standalone

## Struttura del Progetto

```
.
├── Set-CompanyWallpaper.ps1       # Script PowerShell per deployment manuale/SCCM
├── GUIDA-INTUNE-AD.md             # Guida passo-passo per Intune + Azure AD
├── intune/
│   ├── custom-oma-uri.json        # Configurazione OMA-URI per Intune
│   ├── device-restrictions.json   # Restrizioni dispositivo per Intune
│   └── scripts/
│       ├── Create-AzureADGroup.ps1     # Crea gruppo Azure AD
│       ├── Deploy-CompanyWallpaper.ps1 # Script deployment immagini (per Intune)
│       ├── Detect-CompanyWallpaper.ps1 # Script detection (per Remediation)
│       └── Deploy-IntunePolicy.ps1     # Crea e assegna policy via Graph API
├── gpo/
│   └── wallpaper-gpo-instructions.txt  # Istruzioni per GPO
└── README.md
```

---

## Metodo 1: Script PowerShell (Deployment Manuale o SCCM)

### Preparazione

1. Creare la cartella `C:\Company\Wallpapers\` sui dispositivi
2. Copiare le immagini:
   - `C:\Company\Wallpapers\desktop.jpg` (sfondo desktop)
   - `C:\Company\Wallpapers\lockscreen.jpg` (schermata di blocco)

### Esecuzione

```powershell
# Esecuzione con immagini locali
.\Set-CompanyWallpaper.ps1

# Esecuzione con download da URL
.\Set-CompanyWallpaper.ps1 -WallpaperUrl "https://azienda.com/wallpaper.jpg" -LockscreenUrl "https://azienda.com/lockscreen.jpg"

# Esecuzione con percorsi personalizzati
.\Set-CompanyWallpaper.ps1 -WallpaperPath "D:\Images\desktop.jpg" -LockscreenPath "D:\Images\lockscreen.jpg"
```

### Deployment tramite SCCM/MECM

1. Creare un package con lo script e le immagini
2. Usare la command line:
   ```
   powershell.exe -ExecutionPolicy Bypass -File Set-CompanyWallpaper.ps1
   ```
3. Eseguire come SYSTEM

---

## Metodo 2: Microsoft Intune

### Opzione A: Profilo Personalizzato (OMA-URI)

1. Accedere a **Microsoft Endpoint Manager Admin Center**
2. Andare su **Devices > Configuration profiles > Create profile**
3. Selezionare:
   - Platform: **Windows 10 and later**
   - Profile type: **Templates > Custom**
4. Aggiungere le seguenti impostazioni OMA-URI:

| Nome | OMA-URI | Tipo | Valore |
|------|---------|------|--------|
| Desktop Wallpaper | `./Vendor/MSFT/Personalization/DesktopImageUrl` | String | `C:\Company\Wallpapers\desktop.jpg` |
| Desktop Status | `./Vendor/MSFT/Personalization/DesktopImageStatus` | Integer | `1` |
| Lockscreen Image | `./Vendor/MSFT/Personalization/LockScreenImageUrl` | String | `C:\Company\Wallpapers\lockscreen.jpg` |
| Lockscreen Status | `./Vendor/MSFT/Personalization/LockScreenImageStatus` | Integer | `1` |

### Opzione B: Device Restrictions Profile

1. Accedere a **Microsoft Endpoint Manager Admin Center**
2. Andare su **Devices > Configuration profiles > Create profile**
3. Selezionare:
   - Platform: **Windows 10 and later**
   - Profile type: **Templates > Device restrictions**
4. Nella sezione **Personalization**:
   - **Desktop background picture URL**: percorso locale o URL dell'immagine
   - **Lock screen picture URL**: percorso locale o URL dell'immagine
5. Nella sezione **Locked Screen Experience**:
   - **Windows Spotlight**: Block

### Distribuzione Immagini con Intune

Per distribuire le immagini sui dispositivi, usare uno script PowerShell di remediation:

```powershell
# Detection Script
$wallpaperPath = "C:\Company\Wallpapers\desktop.jpg"
if (Test-Path $wallpaperPath) {
    Write-Output "Wallpaper presente"
    exit 0
} else {
    Write-Output "Wallpaper mancante"
    exit 1
}
```

```powershell
# Remediation Script
$imageUrl = "https://yourstorageaccount.blob.core.windows.net/images/desktop.jpg"
$destinationPath = "C:\Company\Wallpapers\desktop.jpg"

New-Item -ItemType Directory -Path "C:\Company\Wallpapers" -Force
Invoke-WebRequest -Uri $imageUrl -OutFile $destinationPath
```

---

## Metodo 3: Group Policy (GPO)

### Configurazione Sfondo Desktop

1. Aprire **Group Policy Management Console (GPMC)**
2. Creare o modificare una GPO collegata all'OU degli utenti
3. Navigare a:
   ```
   User Configuration > Policies > Administrative Templates > Desktop > Desktop
   ```
4. Configurare **Desktop Wallpaper**:
   - Stato: **Enabled**
   - Wallpaper Name: `\\server\share\wallpaper.jpg` (o percorso locale)
   - Wallpaper Style: **Fill**

5. Configurare **Prevent changing desktop background**:
   - Stato: **Enabled**

### Configurazione Schermata di Blocco

1. Navigare a:
   ```
   Computer Configuration > Policies > Administrative Templates > Control Panel > Personalization
   ```
2. Configurare **Force a specific default lock screen and logon image**:
   - Stato: **Enabled**
   - Path to local lock screen image: `C:\Company\Wallpapers\lockscreen.jpg`

3. Configurare **Prevent changing lock screen and logon image**:
   - Stato: **Enabled**

### Disabilitare Windows Spotlight

1. Navigare a:
   ```
   Computer Configuration > Policies > Administrative Templates > Windows Components > Cloud Content
   ```
2. Abilitare:
   - **Turn off all Windows Spotlight features**
   - **Do not suggest third-party content in Windows spotlight**

### Percorsi Registro Modificati dalla GPO

| Percorso | Valore | Descrizione |
|----------|--------|-------------|
| `HKLM\SOFTWARE\Policies\Microsoft\Windows\Personalization\LockScreenImage` | Percorso immagine | Schermata di blocco |
| `HKLM\SOFTWARE\Policies\Microsoft\Windows\Personalization\NoChangingLockScreen` | 1 | Blocca modifiche lockscreen |
| `HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System\Wallpaper` | Percorso immagine | Sfondo desktop |
| `HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\ActiveDesktop\NoChangingWallPaper` | 1 | Blocca modifiche wallpaper |

---

## Risoluzione Problemi

### Lo sfondo non viene applicato

1. Verificare che l'immagine esista nel percorso specificato
2. Verificare i permessi di lettura sulla cartella/file
3. Eseguire `gpupdate /force` se si usa GPO
4. Riavviare il dispositivo

### L'utente riesce ancora a modificare lo sfondo

1. Verificare che la policy "NoChangingWallPaper" sia impostata a 1
2. Controllare che non ci siano GPO in conflitto
3. Verificare l'ordine di applicazione delle policy (rsop.msc)

### Windows Spotlight sovrascrive la lockscreen

1. Assicurarsi di aver disabilitato Windows Spotlight tramite GPO o Intune
2. Verificare il valore di registro:
   ```
   HKLM\SOFTWARE\Policies\Microsoft\Windows\CloudContent\DisableWindowsSpotlightFeatures = 1
   ```

### Verifica Applicazione Policy

```powershell
# Verifica impostazioni lockscreen
Get-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Personalization" -ErrorAction SilentlyContinue

# Verifica impostazioni wallpaper
Get-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\PersonalizationCSP" -ErrorAction SilentlyContinue

# Verifica policy attive
gpresult /h gpresult.html
```

---

## Note Importanti

- **Windows 10/11 Home** non supporta tutte le policy GPO
- Le immagini devono essere accessibili a tutti gli utenti (permessi di lettura)
- Per Intune, le immagini possono essere ospitate su Azure Blob Storage o SharePoint
- Il riavvio potrebbe essere necessario per applicare le modifiche alla lockscreen

## Licenza

Uso interno aziendale.
