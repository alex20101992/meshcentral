[← Pagina principală](../README.md)

# <img src="icons/archive.svg" width="32" height="32" alt="" align="center"> Actualizare WinRAR

Script: [`Update-WinRAR.ps1`](../Update-WinRAR.ps1)

Determină automat ultima versiune stabilă WinRAR de pe site-ul oficial și o instalează silențios, dacă este necesar.

## <img src="icons/usage.svg" width="24" height="24" alt="" align="center"> La ce se utilizează

- Actualizarea WinRAR pe mai multe calculatoare, prin MeshCentral.
- Remedierea vulnerabilităților WinRAR semnalate de Wazuh.
- Inventarierea versiunilor instalate, fără modificări.
- Înlocuirea versiunii pe 32 de biți cu cea pe 64 de biți.

## <img src="icons/gear.svg" width="24" height="24" alt="" align="center"> Funcții

| Funcție | Descriere |
|---|---|
| Ultima versiune | Citită de pe `www.win-rar.com`, cu `www.rarlab.com` ca rezervă; versiunile beta sunt ignorate |
| Comparare | Se oprește dacă versiunea instalată este deja la zi |
| Verificare | Acceptă numai un instalator cu semnătură digitală validă, emisă pentru win.rar GmbH |
| Instalare | Silențioasă, peste versiunea existentă; licența `rarreg.key` este păstrată |
| 32 de biți | Pe Windows 64-bit, versiunea veche pe 32 de biți este eliminată după verificarea instalatorului |
| Confirmare | Verifică versiunea instalată la final |

## <img src="icons/checklist.svg" width="24" height="24" alt="" align="center"> Cerințe

- Windows pe 64 de biți. Site-ul oficial nu mai oferă o versiune stabilă pe 32 de biți.
- Windows PowerShell 3.0–5.1.
- Cont SYSTEM sau administrator; `-CheckOnly` nu necesită drepturi ridicate.
- Acces la `www.win-rar.com` sau `www.rarlab.com`.

## <img src="icons/terminal.svg" width="24" height="24" alt="" align="center"> Pornire în MeshCentral

**Varianta 1 – automată, pentru grupuri de calculatoare.** Selectați dispozitivele, apoi **Group Action → Run commands**, **Windows PowerShell**, rulare cu agentul (SYSTEM). Nu pune întrebări.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-WinRAR.ps1' -OutFile 'C:\Program Files\ScripturiIT\Update-WinRAR.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Update-WinRAR.ps1'"
```

**Varianta 2 – cu confirmare.** Deschideți **Terminal** pe un calculator, cu drepturi de administrator. Se afișează versiunea curentă și cea nouă, apoi se cere `D` sau `N`; fără un răspuns afirmativ nu se modifică nimic.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-WinRAR.ps1' -OutFile 'C:\Program Files\ScripturiIT\Update-WinRAR.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Update-WinRAR.ps1' -Interactive"
```

## <img src="icons/info.svg" width="24" height="24" alt="" align="center"> Parametri și coduri de ieșire

| Parametru | Efect |
|---|---|
| `-Interactive` | Afișează versiunea curentă și cere confirmarea |
| `-Language` | Limba instalatorului: `ru` (implicit), `ro`, `en` și altele; dacă lipsește pentru ultima versiune, se folosește engleza |
| `-CheckOnly` | Compară versiunile, fără descărcarea instalatorului WinRAR |
| `-OnlyIfInstalled` | Nu instalează WinRAR acolo unde lipsește |
| `-ForceClose` | Închide forțat WinRAR; **o arhivare în curs se poate pierde** |

| Cod | Semnificație |
|:---:|---|
| 0 | Actualizat sau nicio acțiune necesară |
| 1 | Eroare |
| 2 | Nu există o versiune pentru arhitectura calculatorului |
| 3 | WinRAR rulează, actualizarea a fost omisă |
| 10 | Este disponibilă o actualizare (`-CheckOnly`) |

Codurile exacte se obțin prin `powershell.exe -File`. Comenzile cu URL complet pot raporta orice cod nenul ca 1.

## <img src="icons/warning.svg" width="24" height="24" alt="" align="center"> Măsuri de siguranță

> [!WARNING]
> `-ForceClose` închide forțat WinRAR, iar o arhivare în curs se poate pierde. Implicit, dacă WinRAR rulează, actualizarea este omisă; repetați comanda mai târziu.

- Dacă descărcarea sau verificarea semnăturii eșuează, WinRAR rămâne neschimbat.
- Limba interfeței se poate schimba la actualizare; indicați-o prin `-Language`.
- Instalările din locații nestandard nu sunt modificate.
- WinRAR necesită licență. Scriptul nu oferă și nu modifică licențe.
