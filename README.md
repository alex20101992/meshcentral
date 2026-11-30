# <img src="docs/icons/shield.svg" width="32" height="32" alt="" align="center"> Administrare, monitorizare și securitate IT

Colecție de scripturi PowerShell pentru administrarea, diagnosticarea, mentenanța și securizarea calculatoarelor și serverelor Windows. Scripturile pot fi rulate local sau de la distanță, prin [MeshCentral](https://meshcentral.com/).

## <img src="docs/icons/folder.svg" width="24" height="24" alt="" align="center"> Cuprins

| | Script | Ce realizează | La ce se utilizează | Documentație |
|:---:|---|---|---|:---:|
| <img src="docs/icons/monitor.svg" width="24" height="24" alt="" align="center"> | [`AutorunManager0.ps1`](AutorunManager0.ps1) | **Manager PC**: programe la pornire, aplicații instalate, extensii de browser, curățare, mentenanță, Windows Update | Optimizarea, depanarea și întreținerea calculatoarelor | [Deschide](docs/AutorunManager0.md) |
| <img src="docs/icons/key.svg" width="24" height="24" alt="" align="center"> | [`Manage-SavedCreds.ps1`](Manage-SavedCreds.ps1) | **Conexiuni de rețea salvate**: inventariază, verifică și elimină credențiale, unități mapate, sesiuni SMB, imprimante și comenzi rapide de rețea | Eliminarea conexiunilor învechite, a erorilor de autentificare și a blocărilor de cont | [Deschide](docs/Manage-SavedCreds.md) |

Pagina fiecărui script conține funcțiile, cerințele, pornirea în MeshCentral și măsurile de siguranță.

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
