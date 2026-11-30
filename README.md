# Administrare, monitorizare și securitate IT

Scripturi PowerShell pentru administrarea, diagnosticarea și mentenanța calculatoarelor și serverelor Windows. Pot fi rulate local sau de la distanță, prin [MeshCentral](https://meshcentral.com/).

## Platforme utilizate

| Platformă | Rol |
|---|---|
| [MeshCentral](https://meshcentral.com/) | Administrare la distanță: acces la echipamente, distribuirea și executarea scripturilor, diagnosticare și mentenanță |
| [Wazuh](https://wazuh.com/) | Monitorizarea securității: colectarea și analiza evenimentelor, detectarea amenințărilor, identificarea vulnerabilităților |

## Conținutul repository-ului

| Fișier | Descriere |
|---|---|
| [`AutorunManager0.ps1`](AutorunManager0.ps1) | **Manager PC**: consolă interactivă de administrare și mentenanță Windows |

## Manager PC

### Funcționalități

| Nr. | Modul | Operațiuni |
|:---:|---|---|
| 1 | Programe la pornire | Listarea elementelor din registru, folderele Startup și Task Scheduler, pentru toate profilurile; dezactivare reversibilă |
| 2 | Aplicații instalate | Dezinstalare standard, silențioasă sau forțată |
| 3 | Restaurare | Reactivarea elementelor de pornire dezactivate |
| 4 | Extensii de browser | Listare, eliminare și blocarea reinstalării prin politică, acolo unde browserul o permite (Chrome, Edge, Brave, Chromium) |
| 5 | Curățare | Fișiere temporare, cache-uri, rapoarte de erori, coș de reciclare, jurnale vechi |
| 6 | Mentenanță | Informații despre sistem, servicii, evenimente, SFC, DISM, chkdsk, rețea, imprimare, repornire programată |
| 7 | Windows Update | Căutare, instalare, ascundere, istoric, dezinstalare și resetarea componentelor; compatibil WSUS |

### Cerințe

- Windows 7 / Windows Server 2008 R2 sau o versiune mai nouă.
- Windows PowerShell, de preferat 5.1. PowerShell 7 nu este compatibil (`Get-WmiObject` și `Get-EventLog` lipsesc).
- Drepturi de administrator sau cont SYSTEM.
- Consolă interactivă.

### Rulare locală

Într-o fereastră PowerShell deschisă ca administrator, din folderul scriptului:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\AutorunManager0.ps1
```

### Rulare prin MeshCentral

1. Încărcați scriptul pe calculatorul administrat, din fila **Files**.
2. Deschideți fila **Terminal** și porniți o sesiune PowerShell cu drepturi de administrator.
3. Executați comanda de mai sus, cu calea completă a fișierului.

> [!NOTE]
> Scriptul necesită răspunsuri de la operator, deci nu este potrivit pentru execuție neasistată prin **Run Commands**. Fără consolă interactivă, se oprește automat.

### Utilizare

| Răspuns | Efect |
|---|---|
| `3` | Selectează elementul 3 |
| `1,4` | Selectează elementele 1 și 4 |
| `2-6` | Selectează intervalul 2–6 |
| `A` | Selectează toate elementele (în modulele care afișează această opțiune) |
| `D` / `N` | Confirmă sau refuză operațiunea |
| `Enter` | Revine la meniul anterior, fără modificări |

## Măsuri de siguranță

> [!WARNING]
> Eliminarea forțată a aplicațiilor, curățarea fișierelor și opțiunea DISM `/ResetBase` sunt ireversibile. Creați o copie de siguranță și testați scriptul înainte de utilizarea în producție.

- Datele necesare restaurării programelor de pornire sunt păstrate în `%ProgramData%\AutorunManager`. Nu ștergeți acest folder cât timp există elemente dezactivate.
- Eliminarea forțată exclude folderele de sistem și rădăcinile profilurilor, însă caută date reziduale și după numele aplicației. Verificați selecția înainte de confirmare.
- Blocarea extensiilor scrie politici la nivel de calculator și poate interacționa cu politicile de grup ale organizației.
- Utilizați scripturile exclusiv pe sisteme pe care sunteți autorizat să le administrați.
- După rulare, verificați în Wazuh eventualele alerte generate de modificări, acolo unde agentul este instalat.

## Direcții de utilizare

- Automatizarea operațiunilor de mentenanță și depanare.
- Inventarierea calculatoarelor și a serverelor.
- Verificarea configurațiilor de securitate și a politicilor Windows.
- Investigarea alertelor de securitate din Wazuh și verificarea stării agenților.
- Administrarea centralizată a mai multor sisteme Windows.
