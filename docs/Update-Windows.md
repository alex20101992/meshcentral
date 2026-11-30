[← Pagina principală](../README.md)

# <img src="icons/system.svg" width="32" height="32" alt="" align="center"> Actualizare Windows și drivere

Script: [`Update-Windows.ps1`](../Update-Windows.ps1)

Detectează sistemul de operare, afișează versiunea curentă și instalează actualizările și driverele disponibile prin serviciul Windows Update.

## <img src="icons/usage.svg" width="24" height="24" alt="" align="center"> La ce se utilizează

- Aducerea la zi a mai multor calculatoare, prin MeshCentral.
- Remedierea vulnerabilităților Windows semnalate de Wazuh.
- Instalarea driverelor lipsă sau mai noi.
- Actualizarea unui calculator individual, cu verificarea listei.

## <img src="icons/gear.svg" width="24" height="24" alt="" align="center"> Funcții

| Funcție | Descriere |
|---|---|
| Sistem de operare | Windows 10, Windows 11 sau Windows Server, cu ediția, versiunea, compilarea și arhitectura |
| Actualizări | Securitate, cumulative, .NET, Defender și altele oferite pentru calculator |
| Drivere | Cele recomandate și cele opționale, oferite prin Windows Update |
| Servicii dezactivate | Activate temporar și readuse la starea inițială la final |
| Căutare repetată | Până la trei runde, pentru actualizările care apar după instalarea altora |
| Repornire | Numai cu `-Reboot` sau după confirmare, cu avertizare de 5 minute |

**Excluse implicit:** versiunile noi de Windows (upgrade), firmware/BIOS, actualizările de previzualizare, cele ascunse și cele care cer răspunsuri.

## <img src="icons/checklist.svg" width="24" height="24" alt="" align="center"> Cerințe

- Windows 10 / Windows Server 2016 sau o versiune mai nouă, cu Windows PowerShell 5.1.
- Cont SYSTEM sau administrator și cel puțin 10 GB liberi pe discul sistemului.
- Acces la Windows Update sau la serverul WSUS configurat.

## <img src="icons/terminal.svg" width="24" height="24" alt="" align="center"> Pornire în MeshCentral

**Varianta 1 – automată, pentru grupuri de calculatoare.** Selectați dispozitivele, apoi **Group Action → Run commands**, **Windows PowerShell**, rulare cu agentul (SYSTEM). Nu pune întrebări. Operațiunea poate dura mult; rezultatul complet este în jurnal.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-Windows.ps1' -OutFile 'C:\Program Files\ScripturiIT\Update-Windows.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Update-Windows.ps1'"
```

**Varianta 2 – individuală, cu confirmare.** Deschideți **Terminal** pe un calculator, cu drepturi de administrator. Se afișează sistemul și lista actualizărilor, apoi se cere `D` sau `N` pentru instalare și, separat, pentru repornire.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-Windows.ps1' -OutFile 'C:\Program Files\ScripturiIT\Update-Windows.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Update-Windows.ps1' -Interactive"
```

## <img src="icons/info.svg" width="24" height="24" alt="" align="center"> Parametri și coduri de ieșire

| Parametru | Efect |
|---|---|
| `-Interactive` | Afișează lista și cere confirmarea |
| `-CheckOnly` | Doar caută și afișează actualizările |
| `-NoDrivers` | Nu instalează drivere |
| `-IncludeFirmware` | Include firmware/BIOS |
| `-IncludeUpgrade` | Include versiunile noi de Windows |
| `-Online` | Caută direct pe serverele Microsoft, ocolind WSUS |
| `-Reboot` | Repornește, dacă este necesar, după 5 minute; **vizibil pentru utilizator** |

| Cod | Semnificație |
|:---:|---|
| 0 | Actualizat sau nicio acțiune necesară |
| 1 | Cel puțin o eroare |
| 2 | Sistem de operare neacceptat |
| 3 | O altă instalare este în curs |
| 10 | Sunt disponibile actualizări (`-CheckOnly`) |
| 3010 | Instalat, este necesară repornirea |

Comenzile cu URL complet pot raporta orice cod nenul ca 1. Jurnal: `C:\Windows\Logs\ScripturiIT\windows_update.log`.

## <img src="icons/warning.svg" width="24" height="24" alt="" align="center"> Măsuri de siguranță

> [!WARNING]
> Un driver sau o actualizare poate afecta funcționarea calculatorului. Testați pe un grup mic și asigurați copii de siguranță înainte de rularea pe toate calculatoarele.

- Instalarea driverelor video, de rețea sau audio poate fi observată: ecran care clipește sau întreruperea temporară a conexiunii, inclusiv MeshCentral.
- Firmware/BIOS se include numai după pregătirea cheilor de recuperare BitLocker.
- Nu includeți servere critice, controlere de domeniu sau noduri de cluster în grupurile automate.
- Până la repornire, unele actualizări nu protejează calculatorul.
- Pe laptopuri, verificați să fie conectate la alimentare.
- `-Online` ocolește aprobările din WSUS; folosiți-l doar cu acordul administratorului.
