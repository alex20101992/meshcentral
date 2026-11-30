[← Pagina principală](../README.md)

# <img src="icons/browser.svg" width="32" height="32" alt="" align="center"> Actualizare Google Chrome

Script: [`Update-GoogleChrome.ps1`](../Update-GoogleChrome.ps1)

Afișează versiunea instalată, determină ultima versiune stabilă și actualizează sau instalează Chrome fără ferestre.

## <img src="icons/usage.svg" width="24" height="24" alt="" align="center"> La ce se utilizează

- Actualizarea Chrome pe mai multe calculatoare, fără întreruperea utilizatorilor.
- Remedierea vulnerabilităților Chrome semnalate de Wazuh.
- Instalarea Chrome pe calculatoarele noi.
- Inventarierea versiunilor instalate.

## <img src="icons/gear.svg" width="24" height="24" alt="" align="center"> Funcții

| Funcție | Descriere |
|---|---|
| Versiunea curentă | Afișată înainte de orice operațiune, inclusiv actualizarea aflată în așteptare; dacă Chrome lipsește, este instalat |
| Ultima versiune | Citită din API-ul oficial Google; versiunile cu difuzare sub 10% sunt ignorate |
| Actualizare | Activează pachetul deja descărcat, apoi încearcă actualizatorul Google și, la nevoie, pachetul MSI oficial |
| Verificare | Semnătură digitală Google LLC pentru fișierele pe care scriptul le pornește sau le descarcă |
| Browser deschis | Chrome nu este închis; versiunea nouă se activează la următoarea pornire |

## <img src="icons/checklist.svg" width="24" height="24" alt="" align="center"> Cerințe

- Windows 10 / Windows Server 2016 sau o versiune mai nouă, cu Windows PowerShell 5.1.
- Cont SYSTEM sau administrator; `-CheckOnly` nu necesită drepturi ridicate.
- Acces la `versionhistory.googleapis.com` și la serverele de descărcare Google.

## <img src="icons/terminal.svg" width="24" height="24" alt="" align="center"> Pornire în MeshCentral

Rulați în **Terminal** sau prin **Run Commands**, în Windows PowerShell, cu agentul rulat ca SYSTEM.

Doar verificarea versiunii:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-GoogleChrome.ps1' -OutFile 'C:\Program Files\ScripturiIT\Update-GoogleChrome.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Update-GoogleChrome.ps1' -CheckOnly"
```

Actualizare sau instalare:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-GoogleChrome.ps1' -OutFile 'C:\Program Files\ScripturiIT\Update-GoogleChrome.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Update-GoogleChrome.ps1'"
```

Numai pe calculatoarele cu Chrome instalat:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-GoogleChrome.ps1' -OutFile 'C:\Program Files\ScripturiIT\Update-GoogleChrome.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Update-GoogleChrome.ps1' -OnlyIfInstalled"
```

## <img src="icons/info.svg" width="24" height="24" alt="" align="center"> Parametri și coduri de ieșire

| Parametru | Efect |
|---|---|
| `-CheckOnly` | Compară versiunile, fără modificări ale Chrome |
| `-OnlyIfInstalled` | Nu instalează Chrome acolo unde lipsește |
| `-CloseChrome` | Închide forțat Chrome; **vizibil pentru utilizator** |

| Cod | Semnificație |
|:---:|---|
| 0 | Actualizat sau nicio acțiune necesară |
| 1 | Eroare |
| 10 | Este disponibilă o actualizare (`-CheckOnly`) |

Comenzile cu URL complet pot raporta orice cod nenul ca 1. Jurnal: `C:\Windows\Logs\ScripturiIT\chrome_update.log`.

## <img src="icons/warning.svg" width="24" height="24" alt="" align="center"> Măsuri de siguranță

- `-CloseChrome` poate duce la pierderea datelor nesalvate din pagini.
- Pachetul MSI are aproximativ 175 MB; planificați rularea pe mai multe calculatoare.
- La o instalare nouă, Chrome poate adăuga o comandă rapidă pe Desktop.
- Instalările separate, din profilul unui utilizator, sunt doar afișate.
- Politicile organizației pot bloca actualizatorul Google.
