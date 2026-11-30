[← Pagina principală](../README.md)

# <img src="icons/editor.svg" width="32" height="32" alt="" align="center"> Actualizare Notepad++

Script: [`Update-NotepadPlusPlus.ps1`](../Update-NotepadPlusPlus.ps1)

Afișează versiunea instalată, determină ultima versiune stabilă din sursa oficială și actualizează sau instalează Notepad++ fără ferestre.

## <img src="icons/usage.svg" width="24" height="24" alt="" align="center"> La ce se utilizează

- Actualizarea Notepad++ pe mai multe calculatoare, prin MeshCentral.
- Remedierea vulnerabilităților Notepad++ semnalate de Wazuh.
- Instalarea Notepad++ pe calculatoarele noi.

## <img src="icons/gear.svg" width="24" height="24" alt="" align="center"> Funcții

| Funcție | Descriere |
|---|---|
| Versiunea curentă | Afișată înainte de orice operațiune; dacă programul lipsește, este instalat |
| Ultima versiune | Citită de pe `notepad-plus-plus.org`, cu pagina oficială GitHub ca rezervă; versiunile beta sunt ignorate |
| Arhitectură | La actualizare se păstrează arhitectura instalată, deoarece pluginurile x86 nu funcționează în versiunea x64; la instalare se alege cea a sistemului |
| Tip de pachet | Instalările EXE se actualizează prin EXE, iar cele MSI prin MSI |
| Verificare | Suma SHA-256 publicată de GitHub, înainte de orice modificare |
| Program deschis | Nu este închis automat; actualizarea este omisă |

## <img src="icons/checklist.svg" width="24" height="24" alt="" align="center"> Cerințe

- Windows 10 / Windows Server 2016 sau o versiune mai nouă, cu Windows PowerShell 5.1.
- Cont SYSTEM sau administrator.
- Acces la `notepad-plus-plus.org`, `github.com` și `release-assets.githubusercontent.com`.

## <img src="icons/terminal.svg" width="24" height="24" alt="" align="center"> Pornire în MeshCentral

**Varianta 1 – automată, pentru grupuri de calculatoare.** Selectați dispozitivele, apoi **Group Action → Run commands**, **Windows PowerShell**, rulare cu agentul (SYSTEM). Nu pune întrebări.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-NotepadPlusPlus.ps1' -OutFile 'C:\Program Files\ScripturiIT\Update-NotepadPlusPlus.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Update-NotepadPlusPlus.ps1'"
```

**Varianta 2 – cu confirmare.** Deschideți **Terminal** pe un calculator, cu drepturi de administrator. Se afișează versiunea curentă și cea nouă, apoi se cere `D` sau `N`; fără un răspuns afirmativ nu se modifică nimic.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-NotepadPlusPlus.ps1' -OutFile 'C:\Program Files\ScripturiIT\Update-NotepadPlusPlus.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Update-NotepadPlusPlus.ps1' -Interactive"
```

## <img src="icons/info.svg" width="24" height="24" alt="" align="center"> Parametri și coduri de ieșire

| Parametru | Efect |
|---|---|
| `-Interactive` | Afișează versiunea curentă și cere confirmarea |
| `-CheckOnly` | Compară versiunile, fără descărcarea pachetului |
| `-OnlyIfInstalled` | Nu instalează programul acolo unde lipsește |
| `-ForceClose` | Închide forțat programul; **modificările nesalvate se pot pierde** |

| Cod | Semnificație |
|:---:|---|
| 0 | Actualizat sau nicio acțiune necesară |
| 1 | Eroare |
| 3 | Programul rulează, actualizarea a fost omisă |
| 10 | Este disponibilă o actualizare (`-CheckOnly`) |

Comenzile cu URL complet pot raporta orice cod nenul ca 1.

## <img src="icons/warning.svg" width="24" height="24" alt="" align="center"> Măsuri de siguranță

- Dacă descărcarea sau verificarea eșuează, programul instalat rămâne neschimbat.
- Semnătura digitală este afișată în rezultat; un pachet cu semnătură alterată este respins.
- Pluginurile și setările sunt păstrate, dar verificați compatibilitatea pluginurilor importante.
- Instalările învechite din locații nestandard nu sunt modificate.
- Dacă programul rulează, repetați comanda mai târziu.
