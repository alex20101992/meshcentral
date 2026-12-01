[← Pagina principală](../README.md)

# <img src="icons/search.svg" width="32" height="32" alt="" align="center"> Investigare autentificări eșuate

Script: [`Investigare-LogonEsuat.ps1`](../Investigare-LogonEsuat.ps1)

Identifică utilizatorul, programul sau configurarea de pe un calculator care generează autentificări eșuate către un server. **Parolele nu sunt citite.**

## <img src="icons/usage.svg" width="24" height="24" alt="" align="center"> La ce se utilizează

- Investigarea alertelor Wazuh pentru evenimentul 4625 (NTLM, LogonType 3).
- Identificarea cauzei blocării repetate a unui cont.
- Găsirea programului care se conectează la un server retras sau redenumit.
- Pregătirea remedierii, împreună cu [Conexiuni de rețea salvate](Manage-SavedCreds.md).

## <img src="icons/gear.svg" width="24" height="24" alt="" align="center"> Funcții

| Secțiunea raportului | Ce verifică |
|---|---|
| 1. Informații generale | Sistem, utilizatori conectați, conturi locale |
| 2. Registrul utilizatorilor | Unități mapate, imprimante, istoric Explorer și RDP, autorun, pentru toate profilurile |
| 3. Configurația sistemului | Sesiuni SMB, imprimante, sarcini programate, servicii, procese, fișierul hosts |
| 4. Fișiere | Comenzi rapide, liste recente și fișiere de configurare care menționează ținta |
| 5. Jurnale | SMBClient și Security 4648, din ultimele 24 de ore |
| 6. Utilizatori conectați | `net use`, Credential Manager fără parole, imprimante |
| 7. Monitorizare | Procesul, utilizatorul și portul conexiunilor către țintă, în timp real |
| 8. Concluzii | Elementele găsite și modul de remediere |

## <img src="icons/checklist.svg" width="24" height="24" alt="" align="center"> Cerințe

- Windows 10 / Windows Server 2016 sau o versiune mai nouă, cu Windows PowerShell 5.1.
- Cont SYSTEM sau administrator; pentru secțiunea 6, contul SYSTEM este recomandat.
- Adresa IP sau numele serverului țintă, din alertă.

## <img src="icons/terminal.svg" width="24" height="24" alt="" align="center"> Pornire în MeshCentral

Selectați **calculatorul sursă**, deschideți **Terminal** cu drepturi de administrator (SYSTEM) și lipiți comanda. Scriptul solicită ținta, rulează câteva minute, apoi afișează raportul. Nu folosiți **Run Commands** pe grupuri de calculatoare.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Investigare-LogonEsuat.ps1' -OutFile 'C:\Program Files\ScripturiIT\Investigare-LogonEsuat.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Investigare-LogonEsuat.ps1'"
```

## <img src="icons/info.svg" width="24" height="24" alt="" align="center"> Parametri și coduri de ieșire

| Parametru | Efect |
|---|---|
| `-TargetIP`, `-TargetName` | Serverul țintă; dacă lipsesc, sunt solicitate |
| `-SourceName` | Numele sursei din alertă, pentru comparare (opțional) |
| `-SentUser` | Contul din alertă (opțional) |
| `-MonitorSeconds` | Durata monitorizării, 10–3600 secunde; implicit 120 |
| `-OutDir` | Folderul raportului; implicit `C:\Program Files\ScripturiIT\Rapoarte` |
| `-NoDeepSearch` | Nu caută în fișierele de configurare |
| `-NoAudit` | Nu activează auditul temporar |

| Cod | Semnificație |
|:---:|---|
| 0 | Raport creat |
| 1 | Eroare |
| 2 | Drepturi insuficiente sau țintă neindicată |

Comenzile cu URL complet pot raporta orice cod nenul ca 1.

## <img src="icons/warning.svg" width="24" height="24" alt="" align="center"> Măsuri de siguranță

> [!WARNING]
> Raportul conține nume de conturi, servere, programe și căi de fișiere. Păstrați-l confidențial și ștergeți-l după investigație.

- Auditul conexiunilor este activat temporar, numai dacă era oprit, și readus la starea inițială. Dacă rularea este întreruptă forțat, opriți-l, dacă era oprit înainte, cu `auditpol /set /subcategory:"{0CCE9226-69AE-11D9-BED3-505054503030}" /success:disable`.
- Profilurile utilizatorilor neconectați sunt încărcate temporar din registru și eliberate după citire.
- Datele utilizatorilor conectați sunt citite fără fereastră, prin sarcini programate temporare. Respectați politica internă privind informarea utilizatorilor.
- Scriptul nu șterge și nu corectează elementele găsite.
- Folderul indicat prin `-OutDir`, dacă există deja, își păstrează permisiunile; alegeți unul restricționat.
