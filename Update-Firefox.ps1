<#
.SYNOPSIS
    Actualizeaza sau instaleaza automat ultima versiune Mozilla Firefox din sursa oficiala.

.DESCRIPTION
    - Afiseaza versiunea curenta inainte de orice operatiune; daca Firefox lipseste, il instaleaza.
    - Pastreaza canalul (Release sau ESR), arhitectura si limba instalarii existente.
    - La instalare, alege automat arhitectura si limba sistemului (altfel, engleza).
    - Verifica suma SHA-256 publicata de Mozilla si semnatura digitala, inainte de orice modificare.
    - Are doua moduri: automat (implicit, fara intrebari) si cu confirmare (-Interactive).
    - Modul automat nu inchide Firefox: daca browserul ruleaza, actualizarea este omisa.

.PARAMETER Interactive
    Afiseaza versiunea curenta si solicita confirmarea inainte de instalare sau actualizare.
    Fara acest parametru, scriptul ruleaza automat, fara intrebari (pentru grupuri de calculatoare).
.PARAMETER CheckOnly
    Doar compara versiunile; nu descarca instalatorul si nu modifica nimic.
.PARAMETER OnlyIfInstalled
    Nu instaleaza Firefox pe calculatoarele pe care acesta lipseste.
.PARAMETER Language
    Limba pentru o instalare noua (de exemplu: ro, ru, en-US). Implicit, limba sistemului.
.PARAMETER ForceClose
    Inchide fortat Firefox daca este in executie. ATENTIE: datele nesalvate se pot pierde.

.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Update-Firefox.ps1
.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Update-Firefox.ps1 -Interactive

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
    [ValidatePattern('^([A-Za-z]{2,3}(-[A-Za-z]{2,4})?)?$')]
    [string]$Language = '',
    [switch]$ForceClose
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'   # bara de progres incetineste mult descarcarea
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]3072   # TLS 1.2
$Product = 'Firefox'
$Processes = @('firefox')
$Releases = 'https://releases.mozilla.org/pub/firefox/releases'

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

function Get-StandardDirs {
    $pf = $(if ($env:ProgramW6432) { $env:ProgramW6432 } else { $env:ProgramFiles })
    @($pf, ${env:ProgramFiles(x86)} | Where-Object { $_ } | Select-Object -Unique | ForEach-Object { Join-Path $_ 'Mozilla Firefox' })
}

function Get-TargetDir([string]$Arch) {
    $d = @(Get-StandardDirs)
    if ($Arch -eq 'x86' -and $d.Count -gt 1) { $d[1] } else { $d[0] }
}

# numerele din FileVersion contin si numarul de compilare; textul ProductVersion este versiunea publicata
function Get-FileVer([string]$File) {
    if (Test-Path -LiteralPath $File) { ConvertTo-Version ("$((Get-Item -LiteralPath $File).VersionInfo.ProductVersion)" -replace '[^\d.].*$', '') }
}

function Get-Channel([string]$Dir) {
    $f = Join-Path $Dir 'defaults\pref\channel-prefs.js'
    if ((Test-Path -LiteralPath $f) -and [IO.File]::ReadAllText($f) -match '"app\.update\.channel"\s*,\s*"([^"]+)"') { $Matches[1] } else { 'release' }
}

function Get-Installations {
    $reg = @(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -match '^Mozilla Firefox' -and $_.InstallLocation })
    $dirs = @(Get-StandardDirs) + @($reg | ForEach-Object { "$($_.InstallLocation)".Trim('"').TrimEnd('\') })
    foreach ($d in @($dirs | Where-Object { $_ } | Sort-Object -Unique)) {
        $exe = Join-Path $d 'firefox.exe'
        $v = Get-FileVer $exe
        if (-not $v) { continue }
        $l = ''
        foreach ($r in $reg) {
            if ("$($r.InstallLocation)".Trim('"').TrimEnd('\') -eq $d -and $r.DisplayName -match '\(\S+ ([A-Za-z]{2,3}(?:-[A-Za-z]{2,4})?)\)') { $l = $Matches[1] }
        }
        New-Object PSObject -Property @{ Dir = $d; Version = $v; Arch = (Get-PEArch $exe); Channel = (Get-Channel $d); Lang = $l }
    }
}

function Get-Versions { Invoke-RestMethod -Uri 'https://product-details.mozilla.org/1.0/firefox_versions.json' -UseBasicParsing -TimeoutSec 60 }
function Get-SumsText([string]$Text) { (Invoke-WebRequest -Uri "$Releases/$Text/SHA256SUMS" -UseBasicParsing -TimeoutSec 60).Content }

# canalul release/esr -> textul versiunii, de exemplu 161.0 sau 153.8.0esr
function Get-ChannelText($Versions, [string]$Channel) {
    $t = switch ($Channel) { 'release' { "$($Versions.LATEST_FIREFOX_VERSION)" } 'esr' { "$($Versions.FIREFOX_ESR)" } default { '' } }
    if ($t -match '^\d+(\.\d+)+(esr)?$') { $t }
}

# pachetul pentru arhitectura si prima limba disponibila
function Find-Package([string]$Sums, [string]$Text, [string]$Arch, [string[]]$Langs) {
    $plat = @{ x64 = 'win64'; x86 = 'win32'; arm64 = 'win64-aarch64' }[$Arch]
    foreach ($l in @($Langs | Where-Object { $_ })) {
        $path = "$plat/$l/Firefox Setup $Text.exe"
        $m = [regex]::Match($Sums, '(?mi)^([0-9a-f]{64})\s+' + [regex]::Escape($path) + '\s*$')
        if ($m.Success) { return New-Object PSObject -Property @{ Path = $path; Sha = $m.Groups[1].Value; Lang = $l } }
    }
}

function Get-SystemLangs {
    $c = [Globalization.CultureInfo]::InstalledUICulture
    @($c.Name, $c.TwoLetterISOLanguageName)
}

function Assert-Signature([string]$File) {
    $s = Get-AuthenticodeSignature -LiteralPath $File
    if ("$($s.Status)" -ne 'Valid') { throw "Semnatura digitala a instalatorului nu este valida ($($s.Status))." }
    if ($s.SignerCertificate.Subject -notmatch '(^|, )O=Mozilla Corporation(,|$)') { throw "Instalatorul este semnat de o entitate neasteptata: $($s.SignerCertificate.Subject)" }
}

function Invoke-Main {
    # 1. versiunea curenta, inaintea oricarei operatiuni
    $inst = @(Get-Installations)
    foreach ($i in $inst) { Write-Info "Versiune curenta: $(Format-Ver $i.Version) ($($i.Arch), $($i.Channel), limba $(if ($i.Lang) { $i.Lang } else { 'nedeterminata' })) - $($i.Dir)" }
    if (-not $inst.Count) { Write-Info 'Versiune curenta: Firefox nu este instalat.' }
    if (-not $inst.Count -and $OnlyIfInstalled) { Write-Good 'Nu este necesara nicio actiune.'; return 0 }

    # 2. ultima versiune pentru canalul fiecarei instalari
    $vers = Get-Versions
    if (-not $inst.Count) {
        $a = Get-OSArch
        $inst = @(New-Object PSObject -Property @{ Dir = (Get-TargetDir $a); Version = $null; Arch = $a; Channel = 'release'; Lang = '' })
    }
    $std = @(Get-StandardDirs); $todo = @()
    foreach ($i in $inst) {
        $text = Get-ChannelText $vers $i.Channel
        if (-not $text) {
            if (@('release', 'esr') -contains $i.Channel) { throw 'Ultima versiune nu a putut fi determinata din sursa oficiala.' }
            Write-Warn "Canalul '$($i.Channel)' nu este gestionat: $($i.Dir)"; continue
        }
        Write-Info "Ultima versiune ($($i.Channel)): $text"
        if ($i.Version -and $i.Version -ge (ConvertTo-Version ($text -replace 'esr$', ''))) { continue }
        if ($std -notcontains $i.Dir) { throw "Firefox este instalat intr-o locatie nestandard ($($i.Dir)). Actualizati-l manual." }
        if ($i.Version -and -not $i.Lang) { throw 'Limba instalarii existente nu a putut fi determinata; actualizarea ar putea-o schimba.' }
        $langs = $(if ($i.Version) { @($i.Lang) } elseif ($Language) { @($Language, 'en-US') } else { @(Get-SystemLangs) + 'en-US' })
        $pkg = Find-Package (Get-SumsText $text) $text $i.Arch $langs
        if (-not $pkg) { throw "Nu exista un pachet oficial pentru $($i.Arch), limba $($langs[0])." }
        Write-Info "Pachet necesar: $($pkg.Path)"
        $i | Add-Member -NotePropertyName Text -NotePropertyValue $text -Force
        $i | Add-Member -NotePropertyName Pkg -NotePropertyValue $pkg -Force
        $todo += $i
    }
    if (-not $todo.Count) { Write-Good 'Nu este necesara nicio actualizare.'; return 0 }
    $new = -not $todo[0].Version
    if ($CheckOnly) { Write-Warn $(if ($new) { 'Firefox poate fi instalat.' } else { 'Este disponibila o actualizare.' }); return 10 }

    if (-not (Test-Admin)) { throw 'Sunt necesare drepturi de administrator sau SYSTEM.' }
    $close = [bool]$ForceClose
    if ($Interactive) {
        $q = $(if ($new) { "Instalati Firefox $($todo[0].Text)?" } else { "Actualizati Firefox de la $(Format-Ver $todo[0].Version) la $($todo[0].Text)?" })
        if (-not (Confirm-Step $q)) { Write-Info 'Operatiune anulata. Nu s-a modificat nimic.'; return 0 }
        if (@(Get-Running).Count -and -not $close) { $close = Confirm-Step 'Firefox este in executie. Il inchideti fortat? (datele nesalvate se pot pierde)' }
    }
    if (@(Get-Running).Count -and -not $close) { Write-Warn 'Firefox este in executie; actualizarea a fost omisa.'; return 3 }

    $run = New-RunDir
    try {
        # 3. descarcarea si verificarea tuturor pachetelor, inainte de orice modificare a sistemului
        $n = 0
        foreach ($x in $todo) {
            $n++; $file = Join-Path $run "firefox-setup-$n.exe"
            $url = "$Releases/$($x.Text)/$([Uri]::EscapeUriString($x.Pkg.Path))"
            Write-Info "Se descarca: $url"
            Invoke-WebRequest -Uri $url -OutFile $file -UseBasicParsing -TimeoutSec 900
            if ((Get-Sha256 $file) -ne $x.Pkg.Sha) { throw 'Suma SHA-256 nu corespunde. Sistemul nu a fost modificat.' }
            Assert-Signature $file
            Write-Good 'Pachet verificat: SHA-256 si semnatura digitala (Mozilla Corporation).'
            $x | Add-Member -NotePropertyName File -NotePropertyValue $file -Force
        }

        # 4. instalarea; la actualizare nu se recreeaza comenzile rapide
        if (@(Get-Running).Count -and -not $close) { Write-Warn 'Firefox este in executie; actualizarea a fost omisa.'; return 3 }
        foreach ($p in @(Get-Running)) { try { $p | Stop-Process -Force; Write-Warn "Proces inchis: $($p.ProcessName) ($($p.Id))" } catch { } }
        foreach ($x in $todo) {
            Write-Info "Se instaleaza Firefox $($x.Text) ($($x.Arch), $($x.Pkg.Lang))..."
            $opt = '/S /TaskbarShortcut=false' + $(if ($x.Version) { ' /DesktopShortcut=false' }) + " /InstallDirectoryPath=`"$($x.Dir)`""
            $rc = Invoke-Hidden $x.File $opt
            $now = Get-FileVer (Join-Path $x.Dir 'firefox.exe')
            if (-not $now -or $now -lt (ConvertTo-Version ($x.Text -replace 'esr$', ''))) { throw "Instalarea nu a fost confirmata (cod de iesire: $rc; versiune gasita: $(if ($now) { Format-Ver $now } else { 'niciuna' }))." }
            Write-Good "Firefox $($x.Text) ($($x.Arch)) este instalat."
        }
        return 0
    }
    finally { Remove-Item -LiteralPath $run -Recurse -Force -ErrorAction SilentlyContinue }
}

$code = 1
try { $code = [int]@(Invoke-Main)[-1] }
catch { Write-Host "[EROARE] $($_.Exception.Message)" -ForegroundColor Red }
exit $code
