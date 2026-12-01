# <img src="docs/icons/shield.svg" width="32" height="32" alt="" align="center"> Administrare, monitorizare și securitate IT

Colecție de scripturi PowerShell pentru administrarea, diagnosticarea, mentenanța și securizarea calculatoarelor și serverelor Windows. Scripturile pot fi rulate local sau de la distanță, prin [MeshCentral](https://meshcentral.com/).

## <img src="docs/icons/terminal.svg" width="24" height="24" alt="" align="center"> Cum se rulează un script

Fiecare script poate fi pornit cu o singură comandă, care conține URL-ul complet al fișierului PowerShell din acest repository.

1. În MeshCentral, selectați dispozitivul și deschideți fila **Terminal**, cu drepturi de administrator.
2. Copiați comanda scriptului dorit, din secțiunile de mai jos, cu butonul de copiere din colțul blocului de cod.
3. Lipiți comanda în terminal și apăsați **Enter**. Comanda funcționează atât din CMD, cât și din PowerShell.

Comanda descarcă versiunea curentă a scriptului în `C:\Program Files\ScripturiIT`, apoi o pornește. Dacă descărcarea eșuează, scriptul nu este pornit.

Modelul general, în care `NUME_SCRIPT.ps1` se înlocuiește cu numele fișierului:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/NUME_SCRIPT.ps1' -OutFile 'C:\Program Files\ScripturiIT\NUME_SCRIPT.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\NUME_SCRIPT.ps1'"
```

> [!NOTE]
> Sunt necesare Windows PowerShell 3.0 sau mai nou, drepturi de administrator și acces la `raw.githubusercontent.com`. Fără internet, încărcați fișierul din fila **Files**, conform documentației scriptului.

> [!IMPORTANT]
> Comanda rulează întotdeauna ultima versiune din ramura `main`, de obicei ca SYSTEM. Antivirusul sau Wazuh poate semnala descărcarea și executarea unui script. Prin **Run Commands**, folosiți doar varianta 1 a scripturilor din categoria A.

### Rulare invizibilă pentru utilizator

- Rulați comenzile cu agentul MeshCentral (cont **SYSTEM**): procesele rămân în sesiunea 0, fără ferestre pe ecranul utilizatorului.
- Nu folosiți opțiunile de rulare ca utilizator conectat; acestea pot afișa consola.
- Notificările și cererile de consimțământ MeshCentral depind de configurația serverului și nu sunt modificate de scripturi.
- Varianta 1 din categoria A nu deschide ferestre și nu pune întrebări.
- Efectele rămân vizibile, de exemplu o aplicație nouă, o imprimantă eliminată sau o aplicație închisă la cererea operatorului.

## <img src="docs/icons/folder.svg" width="24" height="24" alt="" align="center"> Clasificarea scripturilor

| Categorie | Variante | Rulare în MeshCentral | Scripturi |
|---|---|---|---|
| **A. Instalare și actualizare software** | 1. Automată, fără confirmare<br>2. Cu versiunea curentă și confirmare | 1. Grup de calculatoare, prin **Run Commands**<br>2. Un calculator, prin **Terminal** | [Windows și drivere](#cmd-windows), [WinRAR](#cmd-winrar), [Google Chrome](#cmd-chrome), [7-Zip](#cmd-7zip), [Notepad++](#cmd-notepad), [Firefox](#cmd-firefox), [AnyDesk](#cmd-anydesk) |
| **B. Administrare interactivă** | Una singură, cu meniu sau selecție | Un calculator, prin **Terminal** | [Manager PC](#cmd-manager), [Conexiuni de rețea salvate](#cmd-conexiuni), [Administrare imprimante](#cmd-imprimante) |
| **C. Diagnosticare, testare și investigare** | Una singură, cu rezultat afișat | Un calculator, prin **Terminal** | [Autentificări eșuate](#cmd-logon), [Test acces imprimantă](#cmd-test-imprimanta) |

## <img src="docs/icons/refresh.svg" width="24" height="24" alt="" align="center"> A. Instalare și actualizare software

**Pentru un grup de calculatoare:** în MeshCentral selectați dispozitivele, apoi **Group Action → Run commands**, alegeți **Windows PowerShell** și rularea cu **agentul** (SYSTEM). Lipiți comanda din varianta 1.

Ambele variante afișează versiunea curentă. Dacă programul lipsește, este instalat; dacă este la zi, nu se modifică nimic. Varianta 1 nu închide programele deschise.

<a id="cmd-windows"></a>

### <img src="docs/icons/system.svg" width="24" height="24" alt="" align="center"> Actualizare Windows și drivere

Detectează automat sistemul de operare și instalează actualizările și driverele disponibile prin Windows Update. Nu repornește calculatorul fără cerere explicită. [Documentație](docs/Update-Windows.md)

URL complet: <https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-Windows.ps1>

**Varianta 1 – Automată, pentru grupuri de calculatoare (fără confirmare)**

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-Windows.ps1' -OutFile 'C:\Program Files\ScripturiIT\Update-Windows.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Update-Windows.ps1'"
```

**Varianta 2 – Individuală, cu afișarea versiunii curente și confirmare**

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-Windows.ps1' -OutFile 'C:\Program Files\ScripturiIT\Update-Windows.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Update-Windows.ps1' -Interactive"
```

<a id="cmd-winrar"></a>

### <img src="docs/icons/archive.svg" width="24" height="24" alt="" align="center"> Actualizare WinRAR

Ultima versiune stabilă de pe site-ul oficial, cu verificarea semnăturii digitale. [Documentație](docs/Update-WinRAR.md)

URL complet: <https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-WinRAR.ps1>

**Varianta 1 – Automată, pentru grupuri de calculatoare (fără confirmare)**

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-WinRAR.ps1' -OutFile 'C:\Program Files\ScripturiIT\Update-WinRAR.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Update-WinRAR.ps1'"
```

**Varianta 2 – Cu afișarea versiunii curente și confirmare**

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-WinRAR.ps1' -OutFile 'C:\Program Files\ScripturiIT\Update-WinRAR.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Update-WinRAR.ps1' -Interactive"
```

<a id="cmd-chrome"></a>

### <img src="docs/icons/browser.svg" width="24" height="24" alt="" align="center"> Actualizare Google Chrome

Ultima versiune stabilă, prin serviciile oficiale Google. Dacă browserul este deschis, versiunea nouă se activează la următoarea pornire. [Documentație](docs/Update-GoogleChrome.md)

URL complet: <https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-GoogleChrome.ps1>

**Varianta 1 – Automată, pentru grupuri de calculatoare (fără confirmare)**

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-GoogleChrome.ps1' -OutFile 'C:\Program Files\ScripturiIT\Update-GoogleChrome.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Update-GoogleChrome.ps1'"
```

**Varianta 2 – Cu afișarea versiunii curente și confirmare**

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-GoogleChrome.ps1' -OutFile 'C:\Program Files\ScripturiIT\Update-GoogleChrome.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Update-GoogleChrome.ps1' -Interactive"
```

<a id="cmd-7zip"></a>

### <img src="docs/icons/compress.svg" width="24" height="24" alt="" align="center"> Actualizare 7-Zip

Ultima versiune stabilă de pe site-ul oficial, cu detectarea automată a arhitecturii (x86, x64, ARM64) și verificarea SHA-256. [Documentație](docs/Update-7Zip.md)

URL complet: <https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-7Zip.ps1>

**Varianta 1 – Automată, pentru grupuri de calculatoare (fără confirmare)**

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-7Zip.ps1' -OutFile 'C:\Program Files\ScripturiIT\Update-7Zip.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Update-7Zip.ps1'"
```

**Varianta 2 – Cu afișarea versiunii curente și confirmare**

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-7Zip.ps1' -OutFile 'C:\Program Files\ScripturiIT\Update-7Zip.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Update-7Zip.ps1' -Interactive"
```

<a id="cmd-notepad"></a>

### <img src="docs/icons/editor.svg" width="24" height="24" alt="" align="center"> Actualizare Notepad++

Ultima versiune stabilă de pe site-ul oficial, cu detectarea automată a arhitecturii (x86, x64, ARM64) și verificarea SHA-256. [Documentație](docs/Update-NotepadPlusPlus.md)

URL complet: <https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-NotepadPlusPlus.ps1>

**Varianta 1 – Automată, pentru grupuri de calculatoare (fără confirmare)**

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-NotepadPlusPlus.ps1' -OutFile 'C:\Program Files\ScripturiIT\Update-NotepadPlusPlus.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Update-NotepadPlusPlus.ps1'"
```

**Varianta 2 – Cu afișarea versiunii curente și confirmare**

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-NotepadPlusPlus.ps1' -OutFile 'C:\Program Files\ScripturiIT\Update-NotepadPlusPlus.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Update-NotepadPlusPlus.ps1' -Interactive"
```

<a id="cmd-firefox"></a>

### <img src="docs/icons/window.svg" width="24" height="24" alt="" align="center"> Actualizare Mozilla Firefox

Ultima versiune din sursa oficială Mozilla; păstrează canalul, arhitectura și limba instalării existente. [Documentație](docs/Update-Firefox.md)

URL complet: <https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-Firefox.ps1>

**Varianta 1 – Automată, pentru grupuri de calculatoare (fără confirmare)**

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-Firefox.ps1' -OutFile 'C:\Program Files\ScripturiIT\Update-Firefox.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Update-Firefox.ps1'"
```

**Varianta 2 – Cu afișarea versiunii curente și confirmare**

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-Firefox.ps1' -OutFile 'C:\Program Files\ScripturiIT\Update-Firefox.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Update-Firefox.ps1' -Interactive"
```

<a id="cmd-anydesk"></a>

### <img src="docs/icons/remote.svg" width="24" height="24" alt="" align="center"> Actualizare AnyDesk

Ultima versiune din sursa oficială AnyDesk; nu întrerupe programul utilizat și nu modifică clienții personalizați. Instalează acces la distanță acolo unde lipsește. [Documentație](docs/Update-AnyDesk.md)

URL complet: <https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-AnyDesk.ps1>

**Varianta 1 – Automată, pentru grupuri de calculatoare (fără confirmare)**

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-AnyDesk.ps1' -OutFile 'C:\Program Files\ScripturiIT\Update-AnyDesk.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Update-AnyDesk.ps1'"
```

**Varianta 2 – Cu afișarea versiunii curente și confirmare**

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-AnyDesk.ps1' -OutFile 'C:\Program Files\ScripturiIT\Update-AnyDesk.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Update-AnyDesk.ps1' -Interactive"
```

## <img src="docs/icons/gear.svg" width="24" height="24" alt="" align="center"> B. Administrare interactivă

> [!WARNING]
> Porniți aceste scripturi pe un singur calculator, din **Terminal**. Nu le folosiți prin **Run Commands** pe grupuri: necesită răspunsurile operatorului.

<a id="cmd-manager"></a>

### <img src="docs/icons/monitor.svg" width="24" height="24" alt="" align="center"> Manager PC

Programe la pornire, aplicații instalate, extensii de browser, curățare, mentenanță și Windows Update. [Documentație](docs/AutorunManager0.md)

URL complet: <https://raw.githubusercontent.com/alex20101992/meshcentral/main/AutorunManager0.ps1>

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/AutorunManager0.ps1' -OutFile 'C:\Program Files\ScripturiIT\AutorunManager0.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\AutorunManager0.ps1'"
```

<a id="cmd-conexiuni"></a>

### <img src="docs/icons/key.svg" width="24" height="24" alt="" align="center"> Conexiuni de rețea salvate

Inventariază și verifică credențiale, unități mapate, sesiuni SMB, imprimante și comenzi rapide de rețea, apoi elimină elementele selectate. Verificarea încearcă autentificarea pe servere. [Documentație](docs/Manage-SavedCreds.md)

URL complet: <https://raw.githubusercontent.com/alex20101992/meshcentral/main/Manage-SavedCreds.ps1>

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Manage-SavedCreds.ps1' -OutFile 'C:\Program Files\ScripturiIT\Manage-SavedCreds.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Manage-SavedCreds.ps1'"
```

<a id="cmd-imprimante"></a>

### <img src="docs/icons/printer.svg" width="24" height="24" alt="" align="center"> Administrare imprimante

Inventariază imprimantele calculatorului și le elimină pe cele selectate, după confirmare. [Documentație](docs/Manage-Printers.md)

URL complet: <https://raw.githubusercontent.com/alex20101992/meshcentral/main/Manage-Printers.ps1>

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Manage-Printers.ps1' -OutFile 'C:\Program Files\ScripturiIT\Manage-Printers.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Manage-Printers.ps1'"
```

## <img src="docs/icons/search.svg" width="24" height="24" alt="" align="center"> C. Diagnosticare, testare și investigare

> [!NOTE]
> Porniți scriptul pe calculatorul investigat. Rezultatele conțin date sensibile; nu le publicați.

<a id="cmd-logon"></a>

### <img src="docs/icons/search.svg" width="24" height="24" alt="" align="center"> Investigare autentificări eșuate

Solicită serverul țintă, apoi identifică utilizatorul, programul sau configurarea care generează autentificări eșuate către acesta. [Documentație](docs/Investigare-LogonEsuat.md)

URL complet: <https://raw.githubusercontent.com/alex20101992/meshcentral/main/Investigare-LogonEsuat.ps1>

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Investigare-LogonEsuat.ps1' -OutFile 'C:\Program Files\ScripturiIT\Investigare-LogonEsuat.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Investigare-LogonEsuat.ps1'"
```

<a id="cmd-test-imprimanta"></a>

### <img src="docs/icons/printer-check.svg" width="24" height="24" alt="" align="center"> Test acces imprimantă

Solicită calculatorul cu imprimanta partajată, apoi verifică accesul utilizatorului conectat, fără fereastră pe ecranul acestuia. [Documentație](docs/Test-AccesImprimanta.md)

URL complet: <https://raw.githubusercontent.com/alex20101992/meshcentral/main/Test-AccesImprimanta.ps1>

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Test-AccesImprimanta.ps1' -OutFile 'C:\Program Files\ScripturiIT\Test-AccesImprimanta.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Test-AccesImprimanta.ps1'"
```

## <img src="docs/icons/platform.svg" width="24" height="24" alt="" align="center"> Platforme utilizate

| Platformă | Rol |
|---|---|
| [MeshCentral](https://meshcentral.com/) | Acces la distanță, distribuirea și executarea scripturilor, diagnosticare și mentenanță |
| [Wazuh](https://wazuh.com/) | Colectarea și analiza evenimentelor de securitate, detectarea amenințărilor, identificarea vulnerabilităților |

## <img src="docs/icons/usage.svg" width="24" height="24" alt="" align="center"> Domenii de utilizare

- Administrarea de la distanță a sistemelor Windows.
- Automatizarea operațiunilor de mentenanță și depanare.
- Inventarierea și verificarea configurațiilor.
- Investigarea alertelor de securitate și a erorilor de autentificare semnalate în Wazuh.

## <img src="docs/icons/warning.svg" width="24" height="24" alt="" align="center"> Utilizare responsabilă

Scripturile pot modifica sau șterge date. Testați-le înainte de utilizarea în producție și rulați-le numai pe sisteme pe care sunteți autorizat să le administrați.
