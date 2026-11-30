[← Pagina principală](../README.md)

# <img src="icons/remote.svg" width="32" height="32" alt="" align="center"> Actualizare AnyDesk

Script: [`Update-AnyDesk.ps1`](../Update-AnyDesk.ps1)

Afișează versiunea instalată și actualizează sau instalează AnyDesk silențios.

## <img src="icons/usage.svg" width="24" height="24" alt="" align="center"> La ce se utilizează

- Actualizarea AnyDesk pe mai multe calculatoare.
- Remedierea vulnerabilităților AnyDesk semnalate de Wazuh.
- Identificarea clienților personalizați, care necesită actualizare separată.

## <img src="icons/gear.svg" width="24" height="24" alt="" align="center"> Funcții

| Funcție | Descriere |
|---|---|
| Versiunea curentă | Afișată înainte de orice operațiune; dacă AnyDesk lipsește, este instalat |
| Ultima versiune | Citită din jurnalul oficial `download.anydesk.com`, numai pentru Windows |
| Verificare | Semnătura digitală AnyDesk Software GmbH și versiunea pachetului descărcat |
| Utilizare activă | Dacă fereastra este deschisă sau o sesiune poate fi activă, actualizarea este omisă |
| Fără AnyDesk Printer | Dacă imprimanta apare în timpul instalării, este eliminată; imprimantele existente dinainte nu sunt modificate |
| Clienți personalizați și MSI | Sunt semnalați, nu modificați |

## <img src="icons/checklist.svg" width="24" height="24" alt="" align="center"> Cerințe

- Windows 10 / Windows Server 2016 sau o versiune mai nouă, cu Windows PowerShell 5.1.
- Cont SYSTEM sau administrator.
- Acces la `download.anydesk.com`.

## <img src="icons/terminal.svg" width="24" height="24" alt="" align="center"> Pornire în MeshCentral

**Varianta 1 – automată, pentru grupuri de calculatoare.** Selectați dispozitivele, apoi **Group Action → Run commands**, **Windows PowerShell**, rulare cu agentul (SYSTEM). Nu pune întrebări.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-AnyDesk.ps1' -OutFile 'C:\Program Files\ScripturiIT\Update-AnyDesk.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Update-AnyDesk.ps1'"
```

**Varianta 2 – cu confirmare.** Deschideți **Terminal** pe un calculator, cu drepturi de administrator. Se afișează versiunea curentă și cea nouă, apoi se cere `D` sau `N`; fără un răspuns afirmativ nu se modifică nimic.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-AnyDesk.ps1' -OutFile 'C:\Program Files\ScripturiIT\Update-AnyDesk.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Update-AnyDesk.ps1' -Interactive"
```

## <img src="icons/info.svg" width="24" height="24" alt="" align="center"> Parametri și coduri de ieșire

| Parametru | Efect |
|---|---|
| `-Interactive` | Afișează versiunea curentă și cere confirmarea |
| `-CheckOnly` | Compară versiunile, fără descărcarea pachetului |
| `-OnlyIfInstalled` | Nu instalează programul acolo unde lipsește |
| `-ForceUpdate` | Actualizează și dacă AnyDesk este utilizat; **sesiunile active se întrerup** |

| Cod | Semnificație |
|:---:|---|
| 0 | Actualizat sau nicio acțiune necesară |
| 1 | Eroare |
| 3 | AnyDesk este utilizat, actualizarea a fost omisă |
| 4 | Client personalizat, MSI sau locație nestandard, nemodificat |
| 10 | Este disponibilă o actualizare (`-CheckOnly`) |

Comenzile cu URL complet pot raporta orice cod nenul ca 1.

## <img src="icons/warning.svg" width="24" height="24" alt="" align="center"> Măsuri de siguranță

> [!WARNING]
> Varianta 1 instalează AnyDesk și pe calculatoarele pe care lipsește. Este un program de acces la distanță: selectați numai grupurile pe care utilizarea lui este aprobată sau adăugați `-OnlyIfInstalled`.

- Scriptul nu folosește sume SHA-256, pentru că nu a fost identificată o sursă oficială; verificarea se bazează pe semnătura digitală.
- Nu rulați actualizarea printr-o sesiune AnyDesk; folosiți MeshCentral.
- După prima actualizare de probă, verificați identificatorul AnyDesk, parola de acces și setarea de actualizare automată.
- Pictograma AnyDesk poate apărea în zona de notificare a utilizatorului.
- Verificați dacă licența permite utilizarea în organizație.
