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
> Comanda rulează întotdeauna ultima versiune din ramura `main`, de obicei ca SYSTEM. Antivirusul sau Wazuh poate semnala descărcarea și executarea unui script. Pentru execuție prin **Run Commands**, folosiți doar comenzile marcate „fără interacțiune”.

Pentru copiere, folosiți butonul din dreapta fiecărei comenzi.

<a id="cmd-manager"></a>

### <img src="docs/icons/monitor.svg" width="24" height="24" alt="" align="center"> Manager PC

URL complet: <https://raw.githubusercontent.com/alex20101992/meshcentral/main/AutorunManager0.ps1>

**Pornire interactivă**

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/AutorunManager0.ps1' -OutFile 'C:\Program Files\ScripturiIT\AutorunManager0.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\AutorunManager0.ps1'"
```

<a id="cmd-conexiuni"></a>

### <img src="docs/icons/key.svg" width="24" height="24" alt="" align="center"> Conexiuni de rețea salvate

URL complet: <https://raw.githubusercontent.com/alex20101992/meshcentral/main/Manage-SavedCreds.ps1>

**Doar listare, fără interacțiune și fără modificarea conexiunilor**

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Manage-SavedCreds.ps1' -OutFile 'C:\Program Files\ScripturiIT\Manage-SavedCreds.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Manage-SavedCreds.ps1' -ListOnly -NoCheck"
```

**Pornire interactivă, cu verificare și selecție pentru eliminare**

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Manage-SavedCreds.ps1' -OutFile 'C:\Program Files\ScripturiIT\Manage-SavedCreds.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Manage-SavedCreds.ps1'"
```

<a id="cmd-winrar"></a>

### <img src="docs/icons/archive.svg" width="24" height="24" alt="" align="center"> Actualizare WinRAR

Instalează automat ultima versiune stabilă WinRAR de pe site-ul oficial, după verificarea semnăturii digitale. [Documentație](docs/Update-WinRAR.md)

URL complet: <https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-WinRAR.ps1>

**Doar verificarea versiunii, fără interacțiune și fără modificări ale WinRAR**

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-WinRAR.ps1' -OutFile 'C:\Program Files\ScripturiIT\Update-WinRAR.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Update-WinRAR.ps1' -CheckOnly"
```

**Actualizare sau instalare, fără interacțiune (închide WinRAR dacă rulează)**

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol='Tls12'; md 'C:\Program Files\ScripturiIT' -Force | Out-Null; try { iwr -UseBasicParsing 'https://raw.githubusercontent.com/alex20101992/meshcentral/main/Update-WinRAR.ps1' -OutFile 'C:\Program Files\ScripturiIT\Update-WinRAR.ps1' -ErrorAction Stop } catch { Write-Host 'EROARE: descarcarea a esuat.'; exit 1 }; & 'C:\Program Files\ScripturiIT\Update-WinRAR.ps1'"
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
