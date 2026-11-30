[← Pagina principală](../README.md)

# <img src="icons/monitor.svg" width="32" height="32" alt="" align="center"> Manager PC

Script: [`AutorunManager0.ps1`](../AutorunManager0.ps1)

Consolă interactivă care reunește operațiunile uzuale de administrare și mentenanță Windows.

## <img src="icons/usage.svg" width="24" height="24" alt="" align="center"> La ce se utilizează

- Accelerarea pornirii calculatorului.
- Eliminarea aplicațiilor nedorite și a extensiilor de browser suspecte.
- Eliberarea spațiului pe disc.
- Diagnosticarea și repararea sistemului.
- Instalarea și depanarea actualizărilor Windows.

## <img src="icons/gear.svg" width="24" height="24" alt="" align="center"> Funcții

| Nr. | Modul | Operațiuni |
|:---:|---|---|
| 1 | Programe la pornire | Listarea elementelor din registru, folderele Startup și Task Scheduler, pentru toate profilurile; dezactivare reversibilă |
| 2 | Aplicații instalate | Dezinstalare standard, silențioasă sau forțată |
| 3 | Restaurare | Reactivarea elementelor de pornire dezactivate |
| 4 | Extensii de browser | Listare și eliminare; blocarea reinstalării prin politică pentru Chrome, Edge, Brave și Chromium |
| 5 | Curățare | Fișiere temporare, cache-uri, rapoarte de erori, coș de reciclare, jurnale vechi |
| 6 | Mentenanță | Informații despre sistem, servicii, evenimente, SFC, DISM, chkdsk, rețea, imprimare, repornire programată |
| 7 | Windows Update | Căutare, instalare, ascundere, istoric, dezinstalare și resetarea componentelor; compatibil WSUS |

## <img src="icons/checklist.svg" width="24" height="24" alt="" align="center"> Cerințe

- Windows 7 / Windows Server 2008 R2 sau o versiune mai nouă.
- Windows PowerShell, de preferat 5.1; PowerShell 7 nu este compatibil.
- Drepturi de administrator sau cont SYSTEM și o consolă interactivă.
- Comanda de descărcare de mai jos necesită PowerShell 3.0 sau mai nou; pe versiuni mai vechi, folosiți fila **Files**.

## <img src="icons/terminal.svg" width="24" height="24" alt="" align="center"> Pornire în MeshCentral

### 1. Copierea scriptului pe calculatorul administrat

În MeshCentral, selectați dispozitivul și deschideți fila **Terminal**. Porniți o sesiune **PowerShell cu drepturi de administrator** (de obicei SYSTEM), apoi descărcați scriptul:

```powershell
$d = "$env:ProgramFiles\ScripturiIT"; New-Item $d -ItemType Directory -Force | Out-Null
```

```powershell
[Net.ServicePointManager]::SecurityProtocol = 'Tls12'; Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/AutorunManager0.ps1' -OutFile "$d\AutorunManager0.ps1"
```

Fără acces la internet, creați folderul cu prima comandă și încărcați fișierul în `C:\Program Files\ScripturiIT` din fila **Files**.

### 2. Pornirea scriptului

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$env:ProgramFiles\ScripturiIT\AutorunManager0.ps1"
```

> [!NOTE]
> Scriptul așteaptă răspunsuri de la operator. Folosiți **Terminal**, nu **Run Commands**; fără consolă interactivă, se oprește automat.

## <img src="icons/info.svg" width="24" height="24" alt="" align="center"> Mod de utilizare

| Răspuns | Efect |
|---|---|
| `3` | Selectează elementul 3 |
| `1,4` | Selectează elementele 1 și 4 |
| `2-6` | Selectează intervalul 2–6 |
| `A` | Selectează toate elementele, unde opțiunea este afișată |
| `D` / `N` | Confirmă sau refuză operațiunea |
| `Enter` | În module, revine fără modificări |
| `0` | Închide meniul sau scriptul |

## <img src="icons/warning.svg" width="24" height="24" alt="" align="center"> Măsuri de siguranță

> [!WARNING]
> Eliminarea forțată a aplicațiilor, curățarea fișierelor și opțiunea DISM `/ResetBase` sunt ireversibile.

- Datele pentru restaurarea programelor de pornire se află în `%ProgramData%\AutorunManager`. Păstrați acest folder cât timp există elemente dezactivate.
- Eliminarea forțată caută date reziduale și după numele aplicației. Verificați selecția înainte de confirmare.
- Sub SYSTEM nu sunt listate aplicațiile instalate doar pentru un utilizator.
- Blocarea extensiilor scrie politici la nivel de calculator și poate interacționa cu politicile de grup.
