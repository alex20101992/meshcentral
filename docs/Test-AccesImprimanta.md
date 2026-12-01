[← Pagina principală](../README.md)

# <img src="icons/printer-check.svg" width="32" height="32" alt="" align="center"> Test acces imprimantă

Script: [`Test-AccesImprimanta.ps1`](../Test-AccesImprimanta.ps1)

Verifică dacă utilizatorul conectat are acces la un calculator sau server cu imprimante partajate. Testul rulează în sesiunea utilizatorului, **fără fereastră pe ecran**. **Parolele nu sunt citite.**

## <img src="icons/usage.svg" width="24" height="24" alt="" align="center"> La ce se utilizează

- Utilizatorul nu poate tipări la o imprimantă partajată.
- Verificarea accesului după schimbarea parolei, a adresei IP sau a numelui serverului.
- Deosebirea problemelor de rețea de cele de cont sau de drepturi.
- Confirmarea remedierii după [Investigare autentificări eșuate](Investigare-LogonEsuat.md) sau [Conexiuni de rețea salvate](Manage-SavedCreds.md).

## <img src="icons/gear.svg" width="24" height="24" alt="" align="center"> Funcții

| Verificare | Rulează ca | Ce arată |
|---|---|---|
| Nume și porturi 445, 135 | SYSTEM | Dacă ținta răspunde; fără autentificare |
| Credential Manager | Utilizator | Contul salvat pentru țintă, fără parolă |
| Lista resurselor partajate | Utilizator | Dacă ținta acceptă contul |
| Acces la `print$` | Utilizator | Dacă driverele de imprimantă sunt accesibile |
| Serviciul de imprimare | Utilizator | Imprimantele vizibile prin RPC |
| Conexiuni SMB active | SYSTEM | Contul folosit pentru conectare |

La final, fiecare țintă primește un rezultat: `OK` (acces complet), `PARTIAL` sau `ESUAT`.

## <img src="icons/checklist.svg" width="24" height="24" alt="" align="center"> Cerințe

- Windows 10 1809 / Windows Server 2019 sau o versiune mai nouă, cu Windows PowerShell 5.1.
- Cont SYSTEM sau administrator.
- Utilizatorul testat conectat, cu desktopul activ.
- Adresa IP sau numele calculatorului cu imprimanta.

## <img src="icons/terminal.svg" width="24" height="24" alt="" align="center"> Pornire în MeshCentral

Selectați **calculatorul utilizatorului**, deschideți **Terminal** cu drepturi de administrator (SYSTEM) și lipiți comanda. Scriptul solicită ținta; pentru mai multe, separați-le prin virgulă. Dacă sunt conectați mai mulți utilizatori, scriptul solicită selectarea unuia. Nu folosiți **Run Commands** pe grupuri de calculatoare.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Test-AccesImprimanta.ps1' -OutFile 'C:\Program Files\ScripturiIT\Test-AccesImprimanta.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Test-AccesImprimanta.ps1'"
```

## <img src="icons/info.svg" width="24" height="24" alt="" align="center"> Parametri și coduri de ieșire

| Parametru | Efect |
|---|---|
| `-Target` | Adrese IP sau nume, separate prin virgulă, cel mult 10; dacă lipsesc, sunt solicitate |
| `-User` | Utilizatorul testat, când sunt conectați mai mulți |
| `-TimeoutSeconds` | Durata maximă a testului, 30–600 secunde; implicit 180 |

| Cod | Semnificație |
|:---:|---|
| 0 | Acces complet la toate țintele |
| 1 | Eroare sau test neîncheiat |
| 2 | Drepturi insuficiente, țintă nevalidă sau utilizator neconectat |
| 3 | Test încheiat, cu probleme de acces |

Comenzile cu URL complet pot raporta orice cod nenul ca 1.

## <img src="icons/search.svg" width="24" height="24" alt="" align="center"> Erori frecvente

| Cod afișat | Cauză probabilă | Ce verificați |
|:---:|---|---|
| 5 | Cont acceptat, fără drepturi | Permisiunile resursei partajate și ale imprimantei |
| 53 | Țintă inaccesibilă | Numele, adresa IP și firewallul |
| 86, 1326 | Cont sau parolă greșită | Credențialele salvate pentru țintă |
| 1219 | Conexiune existentă cu alt cont | Conexiunile active către același server |
| 1272 | Acces Guest blocat | Folosirea unui cont cu parolă pe țintă |
| 1909 | Cont blocat | Deblocarea contului, după găsirea cauzei |

## <img src="icons/warning.svg" width="24" height="24" alt="" align="center"> Măsuri de siguranță

> [!WARNING]
> Testul se autentifică la țintă cu datele utilizatorului. Dacă acestea sunt greșite, pe țintă apar evenimente 4625, iar rulările repetate pot bloca contul.

- La prima eroare de autentificare, celelalte teste pentru aceeași țintă sunt omise. Windows poate totuși trimite mai multe încercări pentru un singur test.
- Țintele care nu răspund pe niciun port nu sunt testate în sesiunea utilizatorului.
- Scriptul nu modifică imprimante, conturi sau credențiale.
- Sarcina programată și fișierele temporare sunt protejate și șterse la final. Dacă rularea este întreruptă forțat, pot rămâne elemente cu prefixul `TestAcces_` în Task Scheduler și în `C:\ProgramData`.
- Rezultatele conțin nume de conturi, servere și imprimante. Respectați politica internă privind informarea utilizatorilor.
