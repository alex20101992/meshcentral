<#
.SYNOPSIS
    Actualizeaza sau instaleaza automat ultima versiune stabila Notepad++ din sursa oficiala.

.DESCRIPTION
    - Afiseaza versiunea curenta inainte de orice operatiune; daca Notepad++ lipseste, il instaleaza.
    - Determina ultima versiune stabila de pe notepad-plus-plus.org, cu pagina oficiala GitHub ca rezerva.
    - Detecteaza automat arhitectura: la actualizare o pastreaza pe cea instalata (x86, x64, ARM64),
      iar la instalare o alege pe cea a sistemului.
    - Verifica suma SHA-256 publicata de GitHub pentru instalator, inainte de orice modificare.
    - Are doua moduri: automat (implicit, fara intrebari) si cu confirmare (-Interactive).
    - Modul automat nu inchide Notepad++: daca programul ruleaza, actualizarea este omisa.

.PARAMETER Interactive
    Afiseaza versiunea curenta si solicita confirmarea inainte de instalare sau actualizare.
    Fara acest parametru, scriptul ruleaza automat, fara intrebari (pentru grupuri de calculatoare).
.PARAMETER CheckOnly
    Doar compara versiunile; nu descarca instalatorul si nu modifica nimic.
.PARAMETER OnlyIfInstalled
    Nu instaleaza Notepad++ pe calculatoarele pe care acesta lipseste.
.PARAMETER ForceClose
    Inchide fortat Notepad++ daca este in executie. ATENTIE: modificarile nesalvate se pot pierde.

.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Update-NotepadPlusPlus.ps1
.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Update-NotepadPlusPlus.ps1 -Interactive

.NOTES
    Cerinte   : Windows 10 / Server 2016 sau mai nou, Windows PowerShell 5.1, administrator sau SYSTEM.
    Cod iesire: 0 = actualizat / nu este necesar; 1 = eroare; 3 = omis, programul este in executie;
                10 = actualizare disponibila (-CheckOnly).
#>
[CmdletBinding()]
param(
    [switch]$Interactive,
    [switch]$CheckOnly,
    [switch]$OnlyIfInstalled,
    [switch]$ForceClose
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'   # bara de progres incetineste mult descarcarea
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]3072   # TLS 1.2

# ---------- date specifice produsului ----------
$Product = 'Notepad++'
$Folder = 'Notepad++'
$MainExe = 'notepad++.exe'
$Processes = @('notepad++')
$RegName = '^Notepad\+\+'
$Page = 'https://notepad-plus-plus.org/downloads/'
$PagePattern = 'Current Version (\d+(?:\.\d+){1,3})'
$Repo = 'https://github.com/notepad-plus-plus/notepad-plus-plus'

function Format-Ver([version]$v) { "$v" -replace '(\.0){1,2}$', '' }

# de exemplu: npp.8.9.9.1.Installer.exe (x86), npp.8.9.9.1.Installer.x64.exe, npp.8.9.9.1.Installer.x64.msi
function Get-PackageName([string]$Text, [string]$Arch, [bool]$Msi) {
    if ($Msi -and $Arch -ne 'x64') { throw "Nu exista un pachet MSI pentru $Arch. Actualizati manual." }
    "npp.$Text.Installer" + $(if ($Arch -ne 'x86') { ".$Arch" }) + $(if ($Msi) { '.msi' } else { '.exe' })
}

# ---------- functii comune ----------
function Write-Info($m) { Write-Host "[INFO] $m" -ForegroundColor Cyan }
function Write-Good($m) { Write-Host "[OK] $m" -ForegroundColor Green }
function Write-Warn($m) { Write-Host "[ATENTIE] $m" -ForegroundColor Yellow }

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

function Get-OSArch {
    $a = $(if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE })
    switch ($a) { 'ARM64' { 'arm64' } 'AMD64' { 'x64' } default { 'x86' } }
}

# arhitectura reala a unui executabil, din antetul PE
function Get-PEArch([string]$File) {
    $fs = New-Object IO.FileStream $File, 'Open', 'Read', 'ReadWrite, Delete'
    try {
        $br = New-Object IO.BinaryReader $fs
        [void]$fs.Seek(0x3C, 'Begin'); $o = $br.ReadInt32()
        [void]$fs.Seek($o + 4, 'Begin')
        switch ($br.ReadUInt16()) { 0x8664 { 'x64' } 0xAA64 { 'arm64' } default { 'x86' } }
    }
    finally { $fs.Dispose() }
}

function Get-StandardDirs {
    $pf = $(if ($env:ProgramW6432) { $env:ProgramW6432 } else { $env:ProgramFiles })
    @($pf, ${env:ProgramFiles(x86)} | Where-Object { $_ } | Select-Object -Unique | ForEach-Object { Join-Path $_ $Folder })
}

function Get-TargetDir([string]$Arch) {
    $d = @(Get-StandardDirs)
    if ($Arch -eq 'x86' -and $d.Count -gt 1) { $d[1] } else { $d[0] }
}

function Get-FileVer([string]$File) {
    if (-not (Test-Path -LiteralPath $File)) { return $null }
    $i = (Get-Item -LiteralPath $File).VersionInfo
    New-Object Version $i.FileMajorPart, $i.FileMinorPart, $i.FileBuildPart, $i.FilePrivatePart
}

function Get-RegEntries {
    @(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -match $RegName })
}

# folderele in care programul este instalat efectiv
function Get-Installations {
    $reg = @(Get-RegEntries)
    $dirs = @(Get-StandardDirs) + @($reg | ForEach-Object {
        if ($_.InstallLocation) { "$($_.InstallLocation)".Trim('"').TrimEnd('\') }
        elseif ("$($_.UninstallString)" -match '^"?([A-Za-z]:\\[^"]+)\\[^"\\]+\.exe') { $Matches[1] }
    })
    foreach ($d in @($dirs | Where-Object { $_ } | Sort-Object -Unique)) {
        $exe = Join-Path $d $MainExe
        $v = Get-FileVer $exe
        if (-not $v) { continue }
        $arch = Get-PEArch $exe
        # o instalare MSI se actualizeaza tot prin MSI
        $msi = @($reg | Where-Object { $_.PSChildName -match '^\{[0-9A-Fa-f-]{36}\}$' -and (Test-RegArch $_ $arch) }).Count -gt 0
        New-Object PSObject -Property @{ Dir = $d; Version = $v; Arch = $arch; Msi = $msi }
    }
}

# intrarile pentru programele x86 se afla sub WOW6432Node pe Windows 64-bit
function Test-RegArch($Entry, [string]$Arch) {
    $wow = "$($Entry.PSPath)" -match 'WOW6432Node'
    if ((Get-OSArch) -eq 'x86') { $true } else { $wow -eq ($Arch -eq 'x86') }
}

function Select-Latest([string]$Html) {
    $v = @([regex]::Matches($Html, $PagePattern) | ForEach-Object { $_.Groups[1].Value } |
        Sort-Object { ConvertTo-Version $_ } -Descending)
    if ($v.Count) { $v[0] }
}

# textul versiunii, exact cum apare in sursa oficiala
function Get-LatestText {
    try {
        $t = Select-Latest (Invoke-WebRequest -Uri $Page -UseBasicParsing -TimeoutSec 60).Content
        if ($t) { return $t }
        Write-Warn "Versiunea nu a fost gasita pe $Page."
    }
    catch { Write-Warn "Pagina $Page nu a putut fi citita: $($_.Exception.Message)" }
    $r = Invoke-WebRequest -Uri "$Repo/releases/latest" -UseBasicParsing -TimeoutSec 60
    if ("$($r.BaseResponse.ResponseUri)" -match '/releases/tag/v?([\d.]+)$') { return $Matches[1] }
    throw 'Ultima versiune nu a putut fi determinata din sursele oficiale.'
}

# suma SHA-256 afisata de GitHub pentru un fisier; nu foloseste API-ul, limitat la 60 de cereri pe ora
function Find-Sha256([string]$Html, [string]$FileName) {
    $m = [regex]::Match($Html, '/releases/download/[^"/]+/' + [regex]::Escape($FileName) + '"(.*?)(?=/releases/download/|\z)', 'Singleline')
    if ($m.Success -and $m.Groups[1].Value -match 'sha256:([0-9a-f]{64})') { $Matches[1] }
}

function Get-Sha256([string]$File) { (Get-FileHash -LiteralPath $File -Algorithm SHA256).Hash }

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

function Get-Running { @(Get-Process -Name $Processes -ErrorAction SilentlyContinue) }

function Test-Admin {
    (New-Object Security.Principal.WindowsPrincipal ([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Invoke-Main {
    # 1. versiunea curenta, inaintea oricarei operatiuni
    $inst = @(Get-Installations)
    foreach ($i in $inst) { Write-Info "Versiune curenta: $(Format-Ver $i.Version) ($($i.Arch)$(if ($i.Msi) { ', MSI' })) - $($i.Dir)" }
    if (-not $inst.Count) { Write-Info "Versiune curenta: $Product nu este instalat." }
    if (-not $inst.Count -and $OnlyIfInstalled) { Write-Good 'Nu este necesara nicio actiune.'; return 0 }

    # 2. ultima versiune
    $text = Get-LatestText
    $latest = ConvertTo-Version $text
    Write-Info "Ultima versiune stabila: $text"

    # 3. ce trebuie facut: fiecare instalare veche sau o instalare noua
    $std = @(Get-StandardDirs)
    $todo = @()
    foreach ($i in @($inst | Where-Object { $_.Version -lt $latest })) {
        if ($std -notcontains $i.Dir) { throw "$Product este instalat intr-o locatie nestandard ($($i.Dir)). Actualizati-l manual." }
        $todo += $i
    }
    if (-not $inst.Count) {
        $a = Get-OSArch
        $todo += New-Object PSObject -Property @{ Dir = (Get-TargetDir $a); Version = $null; Arch = $a; Msi = $false }
    }
    if (-not $todo.Count) { Write-Good "$Product este deja actualizat."; return 0 }
    foreach ($x in $todo) { Write-Info "Pachet necesar: $(Get-PackageName $text $x.Arch $x.Msi)" }
    if ($CheckOnly) { Write-Warn $(if ($inst.Count) { 'Este disponibila o actualizare.' } else { "$Product poate fi instalat." }); return 10 }

    if (-not (Test-Admin)) { throw 'Sunt necesare drepturi de administrator sau SYSTEM.' }
    $close = [bool]$ForceClose
    if ($Interactive) {
        $q = $(if ($inst.Count) { "Actualizati $Product de la $(Format-Ver $todo[0].Version) la ${text}?" } else { "Instalati $Product ${text}?" })
        if (-not (Confirm-Step $q)) { Write-Info 'Operatiune anulata. Nu s-a modificat nimic.'; return 0 }
        if (@(Get-Running).Count -and -not $close) { $close = Confirm-Step "$Product este in executie. Il inchideti fortat? (modificarile nesalvate se pot pierde)" }
    }
    if (@(Get-Running).Count -and -not $close) { Write-Warn "$Product este in executie; actualizarea a fost omisa."; return 3 }

    $run = New-RunDir
    try {
        # 4. descarcarea si verificarea tuturor pachetelor, inainte de orice modificare a sistemului
        $tag = "v$text"
        $html = (Invoke-WebRequest -Uri "$Repo/releases/expanded_assets/$tag" -UseBasicParsing -TimeoutSec 60).Content
        foreach ($x in $todo) {
            $name = Get-PackageName $text $x.Arch $x.Msi
            $sha = Find-Sha256 $html $name
            if (-not $sha) { throw "Suma SHA-256 oficiala nu a fost gasita pentru $name." }
            $file = Join-Path $run $name
            Write-Info "Se descarca: $Repo/releases/download/$tag/$name"
            Invoke-WebRequest -Uri "$Repo/releases/download/$tag/$name" -OutFile $file -UseBasicParsing -TimeoutSec 600
            if ((Get-Sha256 $file) -ne $sha) { throw "Suma SHA-256 nu corespunde pentru $name. Sistemul nu a fost modificat." }
            # semnatura digitala este obligatorie doar daca produsul o ofera; un fisier alterat este respins intotdeauna
            $sig = "$((Get-AuthenticodeSignature -LiteralPath $file).Status)"
            if ($sig -eq 'HashMismatch') { throw "Semnatura digitala este invalida pentru $name." }
            Write-Good "Pachet verificat (SHA-256): $name; semnatura digitala: $(switch ($sig) { 'Valid' { 'valida' } 'NotSigned' { 'absenta' } default { $sig } })"
            $x | Add-Member -NotePropertyName File -NotePropertyValue $file -Force
        }

        # 5. instalarea
        if (@(Get-Running).Count -and -not $close) { Write-Warn "$Product este in executie; actualizarea a fost omisa."; return 3 }
        foreach ($p in @(Get-Running)) { try { $p | Stop-Process -Force; Write-Warn "Proces inchis: $($p.ProcessName) ($($p.Id))" } catch { } }
        foreach ($x in $todo) {
            Write-Info "Se instaleaza $Product $text ($($x.Arch))..."
            if ($x.Msi) { $rc = Invoke-Hidden (Join-Path $env:windir 'System32\msiexec.exe') "/i `"$($x.File)`" /qn /norestart" }
            else { $rc = Invoke-Hidden $x.File '/S' }
            $now = Get-FileVer (Join-Path $x.Dir $MainExe)
            if (-not $now -or $now -lt $latest) {
                if (@(3010, 1641) -contains $rc) { Write-Warn 'Instalarea se finalizeaza dupa repornirea calculatorului.'; continue }
                throw "Instalarea nu a fost confirmata (cod de iesire: $rc; versiune gasita: $(if ($now) { Format-Ver $now } else { 'niciuna' }))."
            }
            Write-Good "$Product $(Format-Ver $now) ($($x.Arch)) este instalat."
        }
        return 0
    }
    finally { Remove-Item -LiteralPath $run -Recurse -Force -ErrorAction SilentlyContinue }
}

$code = 1
try { $code = [int]@(Invoke-Main)[-1] }
catch { Write-Host "[EROARE] $($_.Exception.Message)" -ForegroundColor Red }
exit $code
