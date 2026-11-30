<#
.SYNOPSIS
    Actualizeaza sau instaleaza automat ultima versiune AnyDesk din sursa oficiala.

.DESCRIPTION
    - Afiseaza versiunea curenta inainte de orice operatiune; daca AnyDesk lipseste, il instaleaza.
    - Determina ultima versiune pentru Windows din jurnalul oficial download.anydesk.com.
    - Verifica semnatura digitala (AnyDesk Software GmbH) si versiunea pachetului, inainte de orice modificare.
    - Are doua moduri: automat (implicit, fara intrebari) si cu confirmare (-Interactive).
    - Modul automat nu intrerupe AnyDesk: daca fereastra este deschisa sau o sesiune poate fi activa,
      actualizarea este omisa.
    - Clientii personalizati si instalarile MSI nu sunt modificate.
    - Nu pastreaza "AnyDesk Printer": daca apare in timpul instalarii, este eliminata. Imprimantele existente
      inainte de rulare, inclusiv o imprimanta AnyDesk mai veche, nu sunt modificate.

.PARAMETER Interactive
    Afiseaza versiunea curenta si solicita confirmarea inainte de instalare sau actualizare.
    Fara acest parametru, scriptul ruleaza automat, fara intrebari (pentru grupuri de calculatoare).
.PARAMETER CheckOnly
    Doar compara versiunile; nu descarca instalatorul si nu modifica nimic.
.PARAMETER OnlyIfInstalled
    Nu instaleaza AnyDesk pe calculatoarele pe care acesta lipseste.
.PARAMETER ForceUpdate
    Actualizeaza chiar daca AnyDesk este utilizat. ATENTIE: sesiunile active se intrerup.

.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Update-AnyDesk.ps1
.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Update-AnyDesk.ps1 -Interactive

.NOTES
    Cerinte   : Windows 10 / Server 2016 sau mai nou, Windows PowerShell 5.1, administrator sau SYSTEM.
    Cod iesire: 0 = actualizat / nu este necesar; 1 = eroare; 3 = omis, AnyDesk este utilizat;
                4 = client personalizat sau MSI, nemodificat; 10 = actualizare disponibila (-CheckOnly).
#>
[CmdletBinding()]
param(
    [switch]$Interactive,
    [switch]$CheckOnly,
    [switch]$OnlyIfInstalled,
    [switch]$ForceUpdate
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'   # bara de progres incetineste mult descarcarea
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]3072   # TLS 1.2
$Product = 'AnyDesk'
$Url = 'https://download.anydesk.com/AnyDesk.exe'

# ---------- functii comune ----------
function Write-Info($m) { Write-Host "[INFO] $m" -ForegroundColor Cyan }
function Write-Good($m) { Write-Host "[OK] $m" -ForegroundColor Green }
function Write-Warn($m) { Write-Host "[ATENTIE] $m" -ForegroundColor Yellow }
function Format-Ver([version]$v) { "$v" -replace '(\.0){1,2}$', '' }

# aduce versiunile la patru componente, ca 8.9 si 8.9.0.0 sa fie egale
function ConvertTo-Version([string]$Text) {
    $p = @("$Text" -split '\.' | Where-Object { $_ -match '^\d+$' } | ForEach-Object { [int]$_ })
    if ($p.Count -lt 2) { return $null }
    while ($p.Count -lt 4) { $p += 0 }
    New-Object Version $p[0], $p[1], $p[2], $p[3]
}

# numai un raspuns explicit D/DA confirma; lipsa consolei sau Enter inseamna anulare
function Confirm-Step([string]$Question) {
    $answer = ''
    try { $answer = Read-Host "$Question [D/N]" } catch { }
    [bool]("$answer".Trim() -match '^(d|da|y|yes)$')
}

# folder temporar in care doar SYSTEM si administratorii pot scrie
function New-RunDir {
    $acl = New-Object Security.AccessControl.DirectorySecurity
    $acl.SetAccessRuleProtection($true, $false)
    foreach ($sid in 'S-1-5-18', 'S-1-5-32-544') {
        $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule((New-Object Security.Principal.SecurityIdentifier $sid), 'FullControl', 'ContainerInherit,ObjectInherit', 'None', 'Allow')))
    }
    $d = Join-Path $env:ProgramData ('SoftUpdate_' + [guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($d, $acl)
    $d
}

function Invoke-Hidden([string]$File, [string]$Arguments) {
    $p = Start-Process -FilePath $File -ArgumentList $Arguments -WindowStyle Hidden -PassThru
    [void]$p.Handle   # necesar pentru citirea ulterioara a codului de iesire
    if (-not $p.WaitForExit(600000)) { throw "Procesul nu s-a incheiat in 10 minute: $File" }
    $p.ExitCode
}

function Test-Admin {
    (New-Object Security.Principal.WindowsPrincipal ([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# AnyDesk poate avea valori diferite in ProductVersion (9.8) si FileVersion (9.8.4): se alege cea mai mare
function Select-Version([string[]]$Texts) {
    @($Texts | Where-Object { $_ -match '[0-9]+([.][0-9]+){1,3}' } | ForEach-Object { if ($_ -match '[0-9]+([.][0-9]+){1,3}') { ConvertTo-Version $Matches[0] } } | Sort-Object -Descending)[0]
}

function Get-FileVer([string]$File) {
    if (-not (Test-Path -LiteralPath $File)) { return $null }
    $i = (Get-Item -LiteralPath $File).VersionInfo
    Select-Version @("$($i.ProductVersion)", "$($i.FileVersion)", "$($i.FileMajorPart).$($i.FileMinorPart).$($i.FileBuildPart).$($i.FilePrivatePart)")
}

# o versiune fara numar de compilare (9.8) se compara cu cea anuntata (9.8.4) doar dupa primele doua numere
function Test-AtLeast($Version, [version]$Minimum) {
    if (-not $Version) { return $false }
    if ($Version -ge $Minimum) { return $true }
    [bool]($Version.Build -eq 0 -and $Version.Revision -eq 0 -and $Version.Major -eq $Minimum.Major -and $Version.Minor -eq $Minimum.Minor)
}

# versiunea inregistrata la instalare, de exemplu "ad 9.8.4"
function Get-RegVersion {
    Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\AnyDesk', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\AnyDesk' -ErrorAction SilentlyContinue |
        ForEach-Object { "$($_.DisplayVersion)" }
}

function Get-StandardDirs {
    @(${env:ProgramFiles(x86)}, $env:ProgramW6432, $env:ProgramFiles | Where-Object { $_ } | Select-Object -Unique | ForEach-Object { Join-Path $_ 'AnyDesk' })
}

function Get-Installations {
    foreach ($d in @(Get-StandardDirs)) {
        $v = Get-FileVer (Join-Path $d 'AnyDesk.exe')
        if (-not $v) { continue }
        # registrul completeaza versiunea numai daca se refera la aceeasi versiune principala
        foreach ($x in @(Get-RegVersion)) { $rv = Select-Version @($x); if ($rv -and $rv -gt $v -and $rv.Major -eq $v.Major -and $rv.Minor -eq $v.Minor) { $v = $rv } }
        New-Object PSObject -Property @{ Dir = $d; Version = $v }
    }
}

# clienti personalizati (AnyDesk-xxxx, "ad_xxxx"), pachete MSI sau alte locatii decat cea standard
function Get-SpecialInstalls {
    $std = @(Get-StandardDirs)
    Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue |
        Where-Object { "$($_.DisplayName) $($_.Publisher) $($_.PSChildName)" -match 'AnyDesk|philandro' } |
        Where-Object {
            $loc = "$($_.InstallLocation)".Trim('"').TrimEnd('\')
            $_.PSChildName -ne 'AnyDesk' -or ($loc -and $std -notcontains $loc)
        } | ForEach-Object { "$($_.DisplayName) [$($_.PSChildName)]" }
    # AnyDeskElevatedService este un serviciu auxiliar, nu un client personalizat
    foreach ($s in @(Get-Service -Name 'AnyDesk*' -ErrorAction SilentlyContinue)) { if ($s.Name -match '^AnyDesk(-|_|MSI)') { "serviciul $($s.Name)" } }
}

# prima versiune marcata (Windows) din jurnalul oficial
function Select-Latest([string]$Text) {
    $v = @([regex]::Matches($Text, '(?m)^\s*\d{1,2}\.\d{1,2}\.\d{4}\s+-\s+(\d+(?:\.\d+){1,3})\s+\(Windows\)\s*$') | ForEach-Object { $_.Groups[1].Value } |
        Sort-Object { ConvertTo-Version $_ } -Descending)
    if ($v.Count) { $v[0] }
}

function Get-LatestText {
    $t = Select-Latest (Invoke-WebRequest -Uri 'https://download.anydesk.com/changelog.txt' -UseBasicParsing -TimeoutSec 60).Content
    if (-not $t) { throw 'Ultima versiune nu a putut fi determinata din sursa oficiala.' }
    $t
}

function Get-AnyDeskProcesses { @(Get-CimInstance Win32_Process -Filter "Name='AnyDesk.exe'" -ErrorAction SilentlyContinue) }

# serviciul si pictograma din zona de notificare sunt normale; orice alt proces poate insemna utilizare sau sesiune activa
function Test-Idle([string]$CommandLine) { [bool]($CommandLine -match '\s--(service|control)\s*$') }
function Get-InUse { @(Get-AnyDeskProcesses | Where-Object { -not (Test-Idle "$($_.CommandLine)") }) }

function Assert-Package([string]$File, [version]$Minimum) {
    $s = Get-AuthenticodeSignature -LiteralPath $File
    if ("$($s.Status)" -ne 'Valid') { throw "Semnatura digitala a pachetului nu este valida ($($s.Status))." }
    if ($s.SignerCertificate.Subject -notmatch '(^|, )O="?AnyDesk Software GmbH"?(,|$)') { throw "Pachetul este semnat de o entitate neasteptata: $($s.SignerCertificate.Subject)" }
    $v = Get-FileVer $File
    if (-not (Test-AtLeast $v $Minimum)) { throw "Pachetul descarcat contine o versiune mai veche decat cea anuntata ($(if ($v) { Format-Ver $v } else { 'necunoscuta' }))." }
}

# instalatorul poate continua in fundal dupa inchiderea procesului principal
function Wait-Installed([string]$File, [version]$Minimum) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    do {
        $v = Get-FileVer $File
        if (Test-AtLeast $v $Minimum) { return $v }
        Start-Sleep -Seconds 3
    } while ($sw.Elapsed.TotalSeconds -lt 120)
    $v
}

# ---------- imprimanta AnyDesk ----------
# instalatorul nu ofera un parametru documentat pentru a o exclude, de aceea se compara starea dinainte si de dupa
function Get-PrinterNames { @(Get-Printer -ErrorAction Stop | ForEach-Object { "$($_.Name)" }) }
function Get-DriverNames { @(Get-PrinterDriver -ErrorAction Stop | ForEach-Object { "$($_.Name)" }) }
function Invoke-RemovePrinter([string]$Name) { Get-Printer -ErrorAction Stop | Where-Object { $_.Name -eq $Name } | Remove-Printer -ErrorAction Stop }
function Invoke-RemoveDriver([string]$Name) { Remove-PrinterDriver -Name $Name -ErrorAction Stop }

# numai elementele AnyDesk care nu existau inainte; fara o lista initiala sigura nu se alege nimic
function Select-New($Before, $After, [string]$Pattern) {
    if ($null -eq $Before) { return }
    $After | Where-Object { $_ -match $Pattern -and @($Before.Names) -notcontains $_ }
}

function Get-Snapshot([scriptblock]$Reader) { try { @{ Names = @(& $Reader) } } catch { $null } }

function Remove-NewAnyDeskPrinter($Printers, $Drivers) {
    if ($null -eq $Printers) { Write-Warn 'Imprimantele nu au putut fi citite inainte de instalare; nu se elimina nimic.'; return }
    # imprimanta poate fi adaugata cu intarziere, de serviciul AnyDesk
    $found = $false
    $sw = [Diagnostics.Stopwatch]::StartNew()
    do {
        $new = @(try { Select-New $Printers (Get-PrinterNames) '^AnyDesk\b.*\bPrinter\b' } catch { })
        foreach ($n in $new) {
            $found = $true
            try { Invoke-RemovePrinter $n; Write-Good "Imprimanta adaugata la instalare a fost eliminata: $n" }
            catch { Write-Warn "Imprimanta '$n' nu a putut fi eliminata: $($_.Exception.Message)"; return }
        }
        if (-not $new.Count -and $found) { break }
        Start-Sleep -Seconds 3
    } while ($sw.Elapsed.TotalSeconds -lt 45)
    if (-not $found) { Write-Info 'Imprimanta AnyDesk nu a fost adaugata.'; return }
    foreach ($n in @(try { Select-New $Drivers (Get-DriverNames) '^AnyDesk\b' } catch { })) {
        try { Invoke-RemoveDriver $n; Write-Good "Driverul de imprimanta a fost eliminat: $n" } catch { Write-Info "Driverul '$n' a ramas instalat (in uz)." }
    }
}

function Invoke-Main {
    # 1. versiunea curenta, inaintea oricarei operatiuni
    $inst = @(Get-Installations)
    foreach ($i in $inst) { Write-Info "Versiune curenta: $(Format-Ver $i.Version) - $($i.Dir)" }
    if (-not $inst.Count) { Write-Info 'Versiune curenta: AnyDesk standard nu este instalat.' }
    $special = @(Get-SpecialInstalls)
    if ($special.Count) { Write-Warn "Client personalizat, MSI sau locatie nestandard, nemodificat: $($special -join '; ')"; return 4 }
    if (-not $inst.Count -and $OnlyIfInstalled) { Write-Good 'Nu este necesara nicio actiune.'; return 0 }

    # 2. ultima versiune
    $text = Get-LatestText
    $latest = ConvertTo-Version $text
    Write-Info "Ultima versiune pentru Windows: $text"
    $cur = $(if ($inst.Count) { @($inst | Sort-Object Version)[0] })
    if ($cur -and (Test-AtLeast $cur.Version $latest)) {
        Write-Good 'AnyDesk este deja actualizat.'
        if ($cur.Version -lt $latest) { Write-Warn "Versiunea completa nu poate fi citita (se vede $(Format-Ver $cur.Version)); comparatia s-a facut dupa primele doua numere." }
        return 0
    }
    if ($CheckOnly) { Write-Warn $(if ($cur) { 'Este disponibila o actualizare.' } else { 'AnyDesk poate fi instalat.' }); return 10 }

    if (-not (Test-Admin)) { throw 'Sunt necesare drepturi de administrator sau SYSTEM.' }
    $force = [bool]$ForceUpdate
    if ($Interactive) {
        $q = $(if ($cur) { "Actualizati AnyDesk de la $(Format-Ver $cur.Version) la ${text}?" } else { "Instalati AnyDesk ${text}?" })
        if (-not (Confirm-Step $q)) { Write-Info 'Operatiune anulata. Nu s-a modificat nimic.'; return 0 }
        if (@(Get-InUse).Count -and -not $force) { $force = Confirm-Step 'AnyDesk este utilizat. Continuati? (sesiunile active se intrerup)' }
    }
    if (@(Get-InUse).Count -and -not $force) { Write-Warn 'AnyDesk este utilizat; actualizarea a fost omisa.'; return 3 }

    $run = New-RunDir
    try {
        # 3. descarcarea si verificarea, inainte de orice modificare a sistemului
        $file = Join-Path $run 'AnyDesk.exe'
        Write-Info "Se descarca: $Url"
        Invoke-WebRequest -Uri $Url -OutFile $file -UseBasicParsing -TimeoutSec 600
        Assert-Package $file $latest
        Write-Good 'Pachet verificat: semnatura digitala (AnyDesk Software GmbH) si versiune.'

        # 4. instalarea
        if (@(Get-InUse).Count -and -not $force) { Write-Warn 'AnyDesk este utilizat; actualizarea a fost omisa.'; return 3 }
        $dir = $(if ($cur) { $cur.Dir } else { @(Get-StandardDirs)[0] })
        Write-Info "Se instaleaza AnyDesk $text..."
        $opt = "--install `"$dir`" --start-with-win --silent" + $(if (-not $cur) { ' --create-shortcuts' })
        $printers = Get-Snapshot { Get-PrinterNames }
        $drivers = Get-Snapshot { Get-DriverNames }
        $rc = Invoke-Hidden $file $opt
        $now = Wait-Installed (Join-Path $dir 'AnyDesk.exe') $latest
        if (-not (Test-AtLeast $now $latest)) { throw "Instalarea nu a fost confirmata (cod de iesire: $rc; versiune gasita: $(if ($now) { Format-Ver $now } else { 'niciuna' }))." }
        $svc = Get-Service -Name 'AnyDesk' -ErrorAction SilentlyContinue
        if (-not $svc -or "$($svc.Status)" -ne 'Running') { Write-Warn 'Serviciul AnyDesk nu ruleaza; verificati accesul la distanta.' }
        Remove-NewAnyDeskPrinter $printers $drivers
        Write-Good "AnyDesk $(Format-Ver $now) este instalat (versiune anuntata: $text)."
        return 0
    }
    finally { Remove-Item -LiteralPath $run -Recurse -Force -ErrorAction SilentlyContinue }
}

$code = 1
try { $code = [int]@(Invoke-Main)[-1] }
catch { Write-Host "[EROARE] $($_.Exception.Message)" -ForegroundColor Red }
exit $code
