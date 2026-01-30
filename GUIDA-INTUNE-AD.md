# Guida Implementazione: Sfondo Aziendale con Intune e Gruppo AD

Questa guida ti accompagna passo-passo nella configurazione dello sfondo aziendale (desktop e lockscreen) usando Microsoft Intune e un gruppo Azure AD.

## Indice

1. [Prerequisiti](#prerequisiti)
2. [Step 1: Preparare le immagini](#step-1-preparare-le-immagini)
3. [Step 2: Creare il gruppo Azure AD](#step-2-creare-il-gruppo-azure-ad)
4. [Step 3: Configurare lo script di distribuzione immagini](#step-3-configurare-lo-script-di-distribuzione-immagini)
5. [Step 4: Creare le policy Intune](#step-4-creare-le-policy-intune)
6. [Step 5: Verifica e troubleshooting](#step-5-verifica-e-troubleshooting)

---

## Prerequisiti

- [ ] Licenze Microsoft 365 con Intune (E3, E5, Business Premium, o Intune standalone)
- [ ] Accesso admin a Microsoft Endpoint Manager (Intune)
- [ ] Accesso admin ad Azure Active Directory
- [ ] Immagini wallpaper in formato JPG/PNG (consigliato: 1920x1080 o superiore)
- [ ] (Opzionale) Azure Storage Account per ospitare le immagini

---

## Step 1: Preparare le immagini

### Opzione A: Azure Blob Storage (Consigliato)

1. **Creare uno Storage Account** (se non esiste):
   - Vai su [Azure Portal](https://portal.azure.com)
   - Crea un nuovo Storage Account
   - Crea un container chiamato `wallpapers`

2. **Caricare le immagini**:
   - Carica `desktop.jpg` e `lockscreen.jpg` nel container

3. **Generare SAS Token**:
   - Seleziona ogni file > "Generate SAS"
   - Permessi: Read
   - Scadenza: consigliato 1+ anno
   - Copia gli URL con SAS token

   Esempio URL:
   ```
   https://mystorageaccount.blob.core.windows.net/wallpapers/desktop.jpg?sv=2021-06-08&se=2025-12-31...
   ```

### Opzione B: SharePoint

1. Carica le immagini su SharePoint
2. Ottieni il link di download diretto
3. Assicurati che il link sia accessibile dai dispositivi (senza autenticazione se possibile)

---

## Step 2: Creare il gruppo Azure AD

### Metodo 1: Tramite Script PowerShell (Automatizzato)

```powershell
# Installa i moduli necessari (se non installati)
Install-Module Microsoft.Graph -Scope CurrentUser

# Esegui lo script
.\intune\scripts\Create-AzureADGroup.ps1 -GroupType Dynamic
```

**Tipi di gruppo disponibili:**

| Tipo | Descrizione | Quando usarlo |
|------|-------------|---------------|
| `Static` | Membri aggiunti manualmente | Quando vuoi controllare esattamente quali dispositivi ricevono lo sfondo |
| `Dynamic` | Membri aggiunti automaticamente tramite regole | Quando vuoi che TUTTI i dispositivi Windows gestiti da Intune ricevano lo sfondo |

### Metodo 2: Tramite Azure Portal (Manuale)

1. Vai su [Azure Portal](https://portal.azure.com) > **Azure Active Directory** > **Groups**

2. Click **New group**

3. Configura:
   - **Group type**: Security
   - **Group name**: `SG-Intune-CompanyWallpaper`
   - **Group description**: Gruppo per policy wallpaper aziendale
   - **Membership type**:
     - `Assigned` (statico) oppure
     - `Dynamic Device` (dinamico)

4. **Se scegli Dynamic Device**, aggiungi questa regola:
   ```
   (device.deviceOSType -eq "Windows") and (device.managementType -eq "MDM")
   ```
   Questa regola include automaticamente tutti i dispositivi Windows gestiti da Intune.

5. Click **Create**

6. **Prendi nota del Group ID** (lo trovi nelle proprietà del gruppo)

---

## Step 3: Configurare lo script di distribuzione immagini

Le immagini devono essere presenti sui dispositivi prima che le policy possano applicarle.

### 3.1 Modifica lo script di deployment

Apri `intune/scripts/Deploy-CompanyWallpaper.ps1` e modifica le variabili all'inizio:

```powershell
# URL delle immagini (sostituisci con i tuoi URL)
$DesktopWallpaperUrl = "https://TUOSTORAGEACCOUNT.blob.core.windows.net/wallpapers/desktop.jpg?sv=TUO_SAS_TOKEN"
$LockscreenImageUrl = "https://TUOSTORAGEACCOUNT.blob.core.windows.net/wallpapers/lockscreen.jpg?sv=TUO_SAS_TOKEN"
```

### 3.2 Carica lo script su Intune

1. Vai su [Microsoft Endpoint Manager](https://endpoint.microsoft.com)

2. Naviga a: **Devices** > **Scripts** > **Add** > **Windows 10 and later**

3. Configura:
   - **Name**: `Deploy Company Wallpaper Images`
   - **Description**: Scarica e configura le immagini wallpaper aziendali

4. **Script settings**:
   - **Script location**: Carica `Deploy-CompanyWallpaper.ps1`
   - **Run this script using the logged on credentials**: No
   - **Enforce script signature check**: No
   - **Run script in 64 bit PowerShell Host**: Yes

5. **Assignments**:
   - Click **Add groups**
   - Seleziona il gruppo `SG-Intune-CompanyWallpaper`

6. Click **Create**

### 3.3 (Alternativa) Usa Proactive Remediation

Per un deployment più robusto con detection automatica:

1. Vai su **Devices** > **Remediations** > **Create script package**

2. **Basics**:
   - Name: `Company Wallpaper Remediation`

3. **Settings**:
   - **Detection script**: Carica `Detect-CompanyWallpaper.ps1`
   - **Remediation script**: Carica `Deploy-CompanyWallpaper.ps1`
   - **Run this script using the logged on credentials**: No
   - **Run script in 64-bit PowerShell**: Yes

4. **Assignments**:
   - Seleziona il gruppo `SG-Intune-CompanyWallpaper`
   - **Schedule**: Daily o secondo necessità

---

## Step 4: Creare le policy Intune

### Metodo 1: Tramite Script PowerShell (Automatizzato)

```powershell
.\intune\scripts\Deploy-IntunePolicy.ps1 -GroupName "SG-Intune-CompanyWallpaper"
```

### Metodo 2: Tramite Endpoint Manager (Manuale)

#### 4.1 Creare Configuration Profile (OMA-URI)

1. Vai su [Endpoint Manager](https://endpoint.microsoft.com) > **Devices** > **Configuration profiles**

2. Click **Create profile**:
   - **Platform**: Windows 10 and later
   - **Profile type**: Templates > Custom

3. **Basics**:
   - **Name**: `Company Wallpaper - OMA-URI`
   - **Description**: Configura wallpaper desktop e lockscreen

4. **Configuration settings** - Aggiungi queste OMA-URI:

   | Name | OMA-URI | Data type | Value |
   |------|---------|-----------|-------|
   | Desktop Image | `./Vendor/MSFT/Personalization/DesktopImageUrl` | String | `C:\Company\Wallpapers\desktop.jpg` |
   | Desktop Status | `./Vendor/MSFT/Personalization/DesktopImageStatus` | Integer | `1` |
   | Lockscreen Image | `./Vendor/MSFT/Personalization/LockScreenImageUrl` | String | `C:\Company\Wallpapers\lockscreen.jpg` |
   | Lockscreen Status | `./Vendor/MSFT/Personalization/LockScreenImageStatus` | Integer | `1` |

5. **Assignments**:
   - Click **Add groups**
   - Seleziona `SG-Intune-CompanyWallpaper`

6. Click **Create**

#### 4.2 Creare Device Restrictions Profile (Blocco modifiche)

1. **Devices** > **Configuration profiles** > **Create profile**:
   - **Platform**: Windows 10 and later
   - **Profile type**: Templates > Device restrictions

2. **Basics**:
   - **Name**: `Company Wallpaper - Block Changes`
   - **Description**: Blocca modifiche a wallpaper e lockscreen

3. **Configuration settings**:

   Nella sezione **Personalization**:
   - **Desktop background picture URL**: `C:\Company\Wallpapers\desktop.jpg`
   - **Lock screen picture URL**: `C:\Company\Wallpapers\lockscreen.jpg`

   Nella sezione **Locked Screen Experience**:
   - **Windows Spotlight**: Block
   - **Windows Spotlight on lock screen**: Block
   - **Windows Tips**: Block

4. **Assignments**:
   - Seleziona `SG-Intune-CompanyWallpaper`

5. Click **Create**

---

## Step 5: Verifica e Troubleshooting

### Timeline del deployment

| Fase | Tempo stimato |
|------|---------------|
| Sync policy su dispositivo | 1-8 ore (o forza sync manuale) |
| Download immagini | 5-15 minuti |
| Applicazione wallpaper | Immediato dopo download |
| Applicazione lockscreen | Al prossimo riavvio |

### Forzare sync su un dispositivo

Sul dispositivo Windows:
```
Settings > Accounts > Access work or school > [account] > Info > Sync
```

Oppure da PowerShell (come admin):
```powershell
Start-Process "ms-settings:workplace"
# Poi click su Sync manualmente
```

### Verificare lo stato del deployment

**Da Endpoint Manager:**
1. Vai su **Devices** > **Monitor** > **Device configuration status**
2. Seleziona la policy per vedere lo stato per dispositivo

**Sul dispositivo:**
```powershell
# Verifica chiavi di registro
Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\PersonalizationCSP"

# Verifica file immagini
Test-Path "C:\Company\Wallpapers\desktop.jpg"
Test-Path "C:\Company\Wallpapers\lockscreen.jpg"

# Verifica log deployment
Get-Content "C:\Company\Logs\WallpaperDeployment.log"
```

### Problemi comuni

| Problema | Soluzione |
|----------|-----------|
| Wallpaper non cambia | Verificare che l'immagine esista nel percorso locale |
| Lockscreen non cambia | Riavviare il dispositivo |
| L'utente riesce a cambiare lo sfondo | Verificare che la policy "Block Changes" sia applicata |
| Windows Spotlight sovrascrive la lockscreen | Verificare che Windows Spotlight sia bloccato nella policy |
| Script non viene eseguito | Verificare che il dispositivo sia nel gruppo e che abbia sincronizzato |

### Log utili

```powershell
# Log Intune Management Extension
Get-Content "C:\ProgramData\Microsoft\IntuneManagementExtension\Logs\IntuneManagementExtension.log" -Tail 100

# Event log
Get-WinEvent -LogName "Microsoft-Windows-DeviceManagement-Enterprise-Diagnostics-Provider/Admin" -MaxEvents 50
```

---

## Riepilogo Architettura

```
┌─────────────────────┐
│   Azure AD Group    │
│ SG-Intune-Company   │
│     Wallpaper       │
└─────────┬───────────┘
          │
          │ Assegnato a
          ▼
┌─────────────────────────────────────────────────────┐
│              Microsoft Intune                        │
├─────────────────────┬───────────────────────────────┤
│  PowerShell Script  │    Configuration Profiles      │
│  (Deploy Images)    │    (OMA-URI + Restrictions)    │
└─────────────────────┴───────────────────────────────┘
          │
          │ Distribuito a
          ▼
┌─────────────────────────────────────────────────────┐
│              Dispositivi Windows                     │
│  ┌─────────────────┐  ┌─────────────────────────┐  │
│  │ C:\Company\     │  │ Registry                │  │
│  │ Wallpapers\     │  │ PersonalizationCSP      │  │
│  │ - desktop.jpg   │  │ - DesktopImageUrl       │  │
│  │ - lockscreen.jpg│  │ - LockScreenImageUrl    │  │
│  └─────────────────┘  └─────────────────────────┘  │
└─────────────────────────────────────────────────────┘
```

---

## Checklist finale

- [ ] Immagini caricate su Azure Storage/SharePoint
- [ ] Gruppo Azure AD creato
- [ ] Script di deployment configurato con URL corretti
- [ ] Script caricato su Intune e assegnato al gruppo
- [ ] Configuration Profile OMA-URI creato e assegnato
- [ ] Device Restrictions Profile creato e assegnato
- [ ] Test su un dispositivo pilota
- [ ] Verifica che l'utente non possa modificare lo sfondo
