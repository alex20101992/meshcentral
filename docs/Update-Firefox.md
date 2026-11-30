[← Pagina principală](../README.md)

# <img src="icons/window.svg" width="32" height="32" alt="" align="center"> Actualizare Mozilla Firefox

Script: [`Update-Firefox.ps1`](../Update-Firefox.ps1)

Afișează versiunea instalată și actualizează sau instalează Firefox fără ferestre.

## <img src="icons/usage.svg" width="24" height="24" alt="" align="center"> La ce se utilizează

- Actualizarea Firefox Release și ESR pe mai multe calculatoare.
- Remedierea vulnerabilităților Firefox semnalate de Wazuh.
- Instalarea Firefox pe calculatoarele noi.

## <img src="icons/gear.svg" width="24" height="24" alt="" align="center"> Funcții

| Funcție | Descriere |
|---|---|
| Versiunea curentă | Versiune, arhitectură, canal și limbă, afișate înainte de orice operațiune |
| Actualizare | Păstrează canalul (Release sau ESR), arhitectura și limba |
| Instalare | Firefox Release, cu arhitectura și limba sistemului; dacă limba lipsește, în engleză |
| Verificare | Suma SHA-256 publicată de Mozilla și semnătura digitală Mozilla Corporation |
| Browser deschis | Nu este închis automat; actualizarea este omisă |

## <img src="icons/checklist.svg" width="24" height="24" alt="" align="center"> Cerințe

- Windows 10 / Windows Server 2016 sau o versiune mai nouă, cu Windows PowerShell 5.1.
- Cont SYSTEM sau administrator.
- Acces la `product-details.mozilla.org` și `releases.mozilla.org`.

## <img src="icons/terminal.svg" width="24" height="24" alt="" align="center"> Pornire în MeshCentral

**Varianta 1 – automată, pentru grupuri de calculatoare.** Selectați dispozitivele, apoi **Group Action → Run commands**, **Windows PowerShell**, rulare cu agentul (SYSTEM). Nu pune întrebări.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-Firefox.ps1' -OutFile 'C:\Program Files\ScripturiIT\Update-Firefox.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Update-Firefox.ps1'"
```

**Varianta 2 – cu confirmare.** Deschideți **Terminal** pe un calculator, cu drepturi de administrator. Se afișează versiunea curentă și cea nouă, apoi se cere `D` sau `N`; fără un răspuns afirmativ nu se modifică nimic.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-Firefox.ps1' -OutFile 'C:\Program Files\ScripturiIT\Update-Firefox.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Update-Firefox.ps1' -Interactive"
```

## <img src="icons/info.svg" width="24" height="24" alt="" align="center"> Parametri și coduri de ieșire

| Parametru | Efect |
|---|---|
| `-Interactive` | Afișează versiunea curentă și cere confirmarea |
| `-CheckOnly` | Compară versiunile, fără descărcarea pachetului |
| `-OnlyIfInstalled` | Nu instalează programul acolo unde lipsește |
| `-Language` | Limba pentru o instalare nouă, de exemplu `ro`, `ru` sau `en-US` |
| `-ForceClose` | Închide forțat Firefox; **datele nesalvate se pot pierde** |

| Cod | Semnificație |
|:---:|---|
| 0 | Actualizat sau nicio acțiune necesară |
| 1 | Eroare |
| 3 | Firefox rulează, actualizarea a fost omisă |
| 10 | Este disponibilă o actualizare (`-CheckOnly`) |

Comenzile cu URL complet pot raporta orice cod nenul ca 1.

## <img src="icons/warning.svg" width="24" height="24" alt="" align="center"> Măsuri de siguranță

- Dacă descărcarea sau verificarea eșuează, Firefox rămâne neschimbat.
- Versiunile Beta, Developer și Nightly nu sunt modificate.
- Instalările învechite din locații nestandard și cele din profilul utilizatorului nu sunt actualizate.
- La o instalare nouă, Firefox poate adăuga o comandă rapidă pe Desktop.
- Dacă Firefox rulează, repetați comanda mai târziu.
