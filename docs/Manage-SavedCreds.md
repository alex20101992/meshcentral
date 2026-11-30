[← Pagina principală](../README.md)

# <img src="icons/key.svg" width="32" height="32" alt="" align="center"> Conexiuni de rețea salvate

Script: [`Manage-SavedCreds.ps1`](../Manage-SavedCreds.ps1)

Inventariază conexiunile de rețea salvate în Windows, verifică dacă mai funcționează și permite eliminarea celor selectate. **Parolele nu sunt citite și nu sunt afișate.**

## <img src="icons/usage.svg" width="24" height="24" alt="" align="center"> La ce se utilizează

- Identificarea credențialelor vechi care produc erori de autentificare sau blocarea conturilor.
- Investigarea evenimentelor 4625 și a traficului NTLM semnalate în Wazuh.
- Eliminarea legăturilor către servere retrase, redenumite sau mutate.
- Corectarea unităților mapate și a imprimantelor care nu se mai conectează.
- Verificarea unui calculator după schimbarea parolei unui utilizator.

## <img src="icons/gear.svg" width="24" height="24" alt="" align="center"> Funcții

| Element | Inventariere și verificare | Eliminare |
|---|---|---|
| Credențiale Windows | Listare; verificare pentru credențialele de server și RDP (la RDP, doar accesibilitatea) | Da |
| Unități mapate și salvate | Server, folder partajat și acces | Da |
| Sesiuni SMB deschise | Server, utilizator, fișiere deschise | Închidere; opțional, repornirea serviciului Workstation |
| Imprimante de rețea | Accesibilitatea serverului, starea imprimantei | Da |
| Acces rapid | Folderele de rețea | Da |
| Locații de rețea | Destinația și accesul | Da |
| Comenzi rapide de pe Desktop | Destinațiile de rețea | Da |

Elementele cu probleme apar cu roșu, iar cele legate de serverele urmărite sunt marcate cu `*`.

## <img src="icons/checklist.svg" width="24" height="24" alt="" align="center"> Cerințe

- Windows 8.1 / Windows Server 2012 R2 sau o versiune mai nouă.
- Windows PowerShell 4.0–5.1.
- Cont SYSTEM pentru verificarea tuturor utilizatorilor conectați; altfel, este verificat doar contul curent.

## <img src="icons/terminal.svg" width="24" height="24" alt="" align="center"> Pornire în MeshCentral

### 1. Copierea scriptului pe calculatorul administrat

În MeshCentral, selectați dispozitivul și deschideți fila **Terminal**. Porniți o sesiune **PowerShell cu drepturi de administrator** (de obicei SYSTEM), apoi descărcați scriptul:

```powershell
$d = "$env:ProgramFiles\ScripturiIT"; New-Item $d -ItemType Directory -Force | Out-Null
```

```powershell
[Net.ServicePointManager]::SecurityProtocol = 'Tls12'; Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Manage-SavedCreds.ps1' -OutFile "$d\Manage-SavedCreds.ps1"
```

Fără acces la internet, creați folderul cu prima comandă și încărcați fișierul în `C:\Program Files\ScripturiIT` din fila **Files**.

### 2. Pornirea scriptului

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$env:ProgramFiles\ScripturiIT\Manage-SavedCreds.ps1" -ListOnly -NoCheck
```

Comanda doar listează elementele, fără verificări și fără modificări. Pentru selecția interactivă, eliminați `-ListOnly -NoCheck` și rulați scriptul din **Terminal**.

> [!NOTE]
> Listarea cu `-ListOnly` și ștergerea cu `-Select` nu cer răspunsuri, deci pot fi rulate și prin **Run Commands**, în Windows PowerShell, cu agentul rulat ca SYSTEM.

### 3. Exemple

Afișarea elementelor legate de anumite servere:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$env:ProgramFiles\ScripturiIT\Manage-SavedCreds.ps1" -Targets "SERVER01,192.0.2.10" -OnlyTarget -ListOnly
```

Eliminarea tuturor elementelor cu probleme, **fără confirmare**:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$env:ProgramFiles\ScripturiIT\Manage-SavedCreds.ps1" -Select e
```

## <img src="icons/info.svg" width="24" height="24" alt="" align="center"> Parametri și selecție

| Parametru | Efect |
|---|---|
| `-Targets` | Servere urmărite, separate prin virgulă |
| `-OnlyTarget` | Afișează doar elementele legate de `-Targets` |
| `-NoCheck` | Nu verifică accesibilitatea și autentificarea |
| `-ListOnly` | Afișează lista, fără modificări |
| `-Select` | Elimină automat selecția, **fără confirmare** |
| `-ForceSmbReset` | Repornește serviciul Workstation fără confirmare, dacă rămân sesiuni deschise |
| `-WorkDir` | Folderul jurnalului; implicit `C:\Users\Public\Detectie_NTLM` |

| Selecție | Elemente |
|---|---|
| `1,3,5-7` | Cele indicate |
| `e` | Toate cele cu probleme |
| `t` | Toate cele marcate cu `*` |
| `a` | Toate |
| `Enter` | Ieșire fără modificări |

## <img src="icons/warning.svg" width="24" height="24" alt="" align="center"> Măsuri de siguranță

> [!WARNING]
> Elementele eliminate nu pot fi restaurate de script. Începeți întotdeauna cu `-ListOnly`.

- Verificarea încearcă autentificarea pe servere. O parolă greșită poate genera evenimentul 4625 și poate contribui la blocarea contului; folosiți `-NoCheck` pentru a o evita.
- Starea „cu probleme” poate fi temporară, de exemplu când serverul este oprit. Verificați lista înainte de `-Select e`.
- Repornirea serviciului Workstation închide toate conexiunile SMB. Salvați în prealabil fișierele deschise.
- Sub SYSTEM, scriptul rulează fără fereastră în sesiunile utilizatorilor, prin sarcini programate temporare. Respectați politica internă privind informarea utilizatorilor.
- Jurnalul conține nume de conturi și servere, iar folderul implicit este accesibil utilizatorilor locali. Indicați prin `-WorkDir` un folder restricționat sau ștergeți jurnalul după analiză.
