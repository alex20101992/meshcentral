[← Pagina principală](../README.md)

# <img src="icons/printer.svg" width="32" height="32" alt="" align="center"> Administrare imprimante

Script: [`Manage-Printers.ps1`](../Manage-Printers.ps1)

Inventariază imprimantele instalate pe calculator și permite eliminarea lor, interactiv sau prin parametri.

## <img src="icons/usage.svg" width="24" height="24" alt="" align="center"> La ce se utilizează

- Inventarierea imprimantelor, a porturilor și a driverelor.
- Eliminarea imprimantelor vechi, duplicate sau virtuale.
- Identificarea imprimantei implicite a utilizatorilor conectați.
- Pregătirea reinstalării unei imprimante defecte.

## <img src="icons/gear.svg" width="24" height="24" alt="" align="center"> Funcții

| Funcție | Descriere |
|---|---|
| Inventar | Nume, tip, stare, port, driver, partajare și imprimanta implicită |
| Selecție interactivă | După număr, interval sau toate, cu confirmare |
| Selecție după nume | Nume exact, wildcard sau mai multe valori |
| Simulare | `-WhatIf` arată ce s-ar elimina, fără modificări |
| Confirmare strictă | Fără un răspuns explicit `DA`, nimic nu este eliminat; excepție face `-Force` |

## <img src="icons/checklist.svg" width="24" height="24" alt="" align="center"> Cerințe

- Windows 8.1 / Windows Server 2012 R2 sau o versiune mai nouă, cu Windows PowerShell 5.1.
- Cont SYSTEM sau administrator pentru eliminare.
- Serviciul Print Spooler pornit. `-ListOnly` și `-WhatIf` nu îl pornesc.

## <img src="icons/terminal.svg" width="24" height="24" alt="" align="center"> Pornire în MeshCentral

Doar listare, în **Terminal** sau prin **Run Commands**:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Manage-Printers.ps1' -OutFile 'C:\Program Files\ScripturiIT\Manage-Printers.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Manage-Printers.ps1' -ListOnly"
```

Selecție interactivă, numai în **Terminal**:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Manage-Printers.ps1' -OutFile 'C:\Program Files\ScripturiIT\Manage-Printers.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Manage-Printers.ps1'"
```

Simularea eliminării după nume:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Manage-Printers.ps1' -OutFile 'C:\Program Files\ScripturiIT\Manage-Printers.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Manage-Printers.ps1' -Name 'NUME IMPRIMANTA*' -WhatIf"
```

Eliminare după nume, **fără confirmare**, numai după verificarea simulării:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Manage-Printers.ps1' -OutFile 'C:\Program Files\ScripturiIT\Manage-Printers.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Manage-Printers.ps1' -Name 'NUME IMPRIMANTA*' -Force"
```

## <img src="icons/info.svg" width="24" height="24" alt="" align="center"> Parametri și coduri de ieșire

| Parametru | Efect |
|---|---|
| `-Name` | Numele imprimantelor; acceptă wildcard și mai multe valori separate prin virgulă |
| `-ListOnly` | Afișează inventarul, fără modificări |
| `-WhatIf` | Simulează eliminarea |
| `-Force` | Elimină **fără confirmare** |

| Cod | Semnificație |
|:---:|---|
| 0 | Operațiune încheiată sau anulată |
| 1 | Cel puțin o imprimantă nu a putut fi eliminată |
| 2 | Condiții neîndeplinite sau selecție fără rezultat |

Comenzile cu URL complet pot raporta orice cod nenul ca 1.

## <img src="icons/warning.svg" width="24" height="24" alt="" align="center"> Măsuri de siguranță

> [!WARNING]
> Eliminarea nu poate fi anulată de script. Nu folosiți `-Name '*' -Force`. Salvați mai întâi rezultatul `-ListOnly`: numele, portul și driverul sunt necesare pentru refacere.

- Preferințele de tipărire, permisiunile și documentele în așteptare se pot pierde.
- Driverele și porturile nu sunt eliminate.
- Sub SYSTEM sunt afișate imprimantele calculatorului. Pentru conexiunile de rețea ale utilizatorilor, folosiți [Conexiuni de rețea salvate](Manage-SavedCreds.md).
