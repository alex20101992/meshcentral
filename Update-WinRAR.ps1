<#
.SYNOPSIS
    Actualizeaza sau instaleaza automat ultima versiune stabila WinRAR de pe site-ul oficial.

.DESCRIPTION
    - Determina ultima versiune stabila de pe www.win-rar.com, cu www.rarlab.com ca rezerva.
      Versiunile beta sunt ignorate.
    - Compara cu versiunea instalata si se opreste daca WinRAR este deja actualizat.
    - Descarca instalatorul si verifica semnatura digitala (win.rar GmbH) inainte de orice modificare.
    - Instaleaza silentios, peste versiunea existenta, pastrand licenta (rarreg.key).
    - Pe Windows 64-bit, elimina WinRAR pe 32 de biti numai dupa verificarea instalatorului.
    - Verifica versiunea instalata la final.
    - Are doua moduri: automat (implicit, fara intrebari) si cu confirmare (-Interactive).
    - Modul automat nu inchide WinRAR: daca programul ruleaza, actualizarea este omisa.

.PARAMETER Interactive
    Afiseaza versiunea curenta si solicita confirmarea inainte de instalare sau actualizare.
    Fara acest parametru, scriptul ruleaza automat, fara intrebari (pentru grupuri de calculatoare).
.PARAMETER Language
    Codul limbii din numele instalatorului: ru (implicit), ro, en si altele. Daca ultima versiune
    nu este disponibila in limba ceruta, se utilizeaza varianta in engleza.
.PARAMETER CheckOnly
    Doar compara versiunile; nu descarca instalatorul si nu modifica nimic.
.PARAMETER OnlyIfInstalled
    Nu instaleaza WinRAR pe calculatoarele pe care acesta lipseste.
.PARAMETER ForceClose
    Inchide fortat WinRAR daca este in executie. ATENTIE: o arhivare in curs se poate pierde.

.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Update-WinRAR.ps1
.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Update-WinRAR.ps1 -Interactive
.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Update-WinRAR.ps1 -Language ro -OnlyIfInstalled

.NOTES
    Cerinte   : Windows pe 64 de biti, Windows PowerShell 3.0 - 5.1, administrator sau SYSTEM.
    Cod iesire: 0 = actualizat / nu este necesar; 1 = eroare; 2 = arhitectura fara versiune disponibila;
                3 = omis, WinRAR in executie; 10 = actualizare disponibila (-CheckOnly).
#>
[CmdletBinding()]
param(
    [ValidatePattern('^[A-Za-z]{1,10}$')]
    [string]$Language = 'ru',
    [switch]$Interactive,
    [switch]$CheckOnly,
    [switch]$OnlyIfInstalled,
    [switch]$ForceClose
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'   # bara de progres incetineste mult descarcarea
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]3072   # TLS 1.2

$Sources = @('https://www.win-rar.com/download.html', 'https://www.rarlab.com/download.htm')
$UninstallKeys = @(
    'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
)

function Write-Info($m) { Write-Host "[INFO] $m" -ForegroundColor Cyan }
function Write-Good($m) { Write-Host "[OK] $m" -ForegroundColor Green }
function Write-Warn($m) { Write-Host "[ATENTIE] $m" -ForegroundColor Yellow }

# 7.1.0 din proprietatile fisierului inseamna 7.01; 723 din numele instalatorului inseamna 7.23
function Format-Ver([version]$v) { '{0}.{1:00}' -f $v.Major, $v.Minor }

function Get-Architectures {
    $a = $(if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE })
    switch ($a) {
        'ARM64' { @('arm64', 'x64') }
        'AMD64' { @('x64') }
        default { @('x32') }
    }
}

# folderul Program Files nativ, si din PowerShell pe 32 de biti
function Get-NativeProgramFiles { if ($env:ProgramW6432) { $env:ProgramW6432 } else { $env:ProgramFiles } }

function Get-InstalledVersion([string]$Dir) {
    $exe = Join-Path $Dir 'WinRAR.exe'
    if (-not (Test-Path -LiteralPath $exe)) { return $null }
    $i = (Get-Item -LiteralPath $exe).VersionInfo
    New-Object Version $i.FileMajorPart, $i.FileMinorPart
}

# folderele in care WinRAR este instalat efectiv (registru + locatiile standard)
function Get-Installations {
    $dirs = @(Get-ItemProperty $UninstallKeys -ErrorAction SilentlyContinue |
        Where-Object { $_.PSChildName -eq 'WinRAR archiver' -or $_.DisplayName -match '^WinRAR \d' } |
        ForEach-Object { "$($_.InstallLocation)".Trim('"').TrimEnd('\') })
    $dirs += @((Get-NativeProgramFiles), ${env:ProgramFiles(x86)} | Where-Object { $_ } | ForEach-Object { Join-Path $_ 'WinRAR' })
    foreach ($d in @($dirs | Where-Object { $_ } | Sort-Object -Unique)) {
        $v = Get-InstalledVersion $d
        if ($v) { New-Object PSObject -Property @{ Dir = $d; Version = $v } }
    }
}

# extrage instalatorii stabili dintr-o pagina oficiala; versiunile beta (de ex. 730b2ru) nu se potrivesc
function Find-Installers([string]$Html, [string]$PageUrl) {
    $seen = @{}
    foreach ($m in [regex]::Matches($Html, '(?i)href\s*=\s*"([^"]*/winrar-(x64|x32|arm64)-(\d{3,4})([a-z]*)\.exe)"')) {
        $uri = New-Object Uri ((New-Object Uri $PageUrl), $m.Groups[1].Value)
        if ($uri.Scheme -ne 'https' -or @('www.win-rar.com', 'www.rarlab.com') -notcontains $uri.Host) { continue }
        if ($seen.ContainsKey($uri.AbsoluteUri)) { continue }
        $seen[$uri.AbsoluteUri] = $true
        $n = [int]$m.Groups[3].Value
        $l = $m.Groups[4].Value.ToLower(); if (-not $l) { $l = 'en' }
        New-Object PSObject -Property @{
            Url = $uri.AbsoluteUri; Arch = $m.Groups[2].Value.ToLower(); Lang = $l
            Version = (New-Object Version ([int][math]::Floor($n / 100)), ($n % 100))
        }
    }
}

# prima arhitectura disponibila, versiunea cea mai noua; limba ceruta are prioritate in cadrul versiunii
function Select-Installer($Items, [string[]]$Archs, [string]$Lang) {
    foreach ($a in $Archs) {
        $c = @($Items | Where-Object { $_.Arch -eq $a })
        if (-not $c.Count) { continue }
        $max = @($c | Sort-Object Version -Descending)[0].Version
        $c = @($c | Where-Object { $_.Version -eq $max })
        foreach ($l in @($Lang.ToLower(), 'en')) {
            $r = @($c | Where-Object { $_.Lang -eq $l })
            if ($r.Count) { return $r[0] }
        }
    }
}

# folder temporar in care doar SYSTEM si administratorii pot scrie
function New-RunDir {
    $acl = New-Object Security.AccessControl.DirectorySecurity
    $acl.SetAccessRuleProtection($true, $false)
    foreach ($sid in 'S-1-5-18', 'S-1-5-32-544') {
        $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule((New-Object Security.Principal.SecurityIdentifier $sid), 'FullControl', 'ContainerInherit,ObjectInherit', 'None', 'Allow')))
    }
    $d = Join-Path $env:ProgramData ('WinRARUpdate_' + [guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($d, $acl)
    $d
}

function Assert-Signature([string]$File) {
    $s = Get-AuthenticodeSignature -LiteralPath $File
    if ("$($s.Status)" -ne 'Valid') { throw "Semnatura digitala a instalatorului nu este valida ($($s.Status))." }
    if ($s.SignerCertificate.Subject -notmatch '(^|, )O=win\.rar GmbH(,|$)') { throw "Instalatorul este semnat de o entitate neasteptata: $($s.SignerCertificate.Subject)" }
}

function Invoke-Silent([string]$File) {
    $p = Start-Process -FilePath $File -ArgumentList '/S' -WindowStyle Hidden -PassThru
    [void]$p.Handle   # necesar pentru citirea ulterioara a codului de iesire
    if (-not $p.WaitForExit(300000)) {
        try { $p.Kill() } catch { }
        throw "Procesul nu s-a incheiat in 5 minute: $File"
    }
    $p.ExitCode
}

function Get-RarProcesses { @(Get-Process -Name WinRAR, Rar, UnRAR -ErrorAction SilentlyContinue) }

# numai un raspuns explicit D/DA confirma; lipsa consolei sau Enter inseamna anulare
function Confirm-Step([string]$Question) {
    $answer = ''
    try { $answer = Read-Host "$Question [D/N]" } catch { }
    [bool]("$answer".Trim() -match '^(d|da|y|yes)$')
}

function Invoke-Main {
    $archs = @(Get-Architectures)

    # 1. ultima versiune stabila; se trece la sursa urmatoare daca una nu raspunde sau nu contine instalatorul
    $cand = @()
    foreach ($src in $Sources) {
        try {
            $html = (Invoke-WebRequest -Uri $src -UseBasicParsing -TimeoutSec 60).Content
            $f = Select-Installer @(Find-Installers $html $src) $archs $Language
            if ($f) { $cand += $f }
        }
        catch { Write-Warn "Sursa $src nu a putut fi citita: $($_.Exception.Message)" }
    }
    if (-not $cand.Count) {
        if ($archs -contains 'x32') { Write-Warn 'Site-ul oficial nu ofera o versiune stabila pentru Windows pe 32 de biti.'; return 2 }
        throw 'Ultima versiune nu a putut fi determinata de pe site-urile oficiale.'
    }
    $latest = @($cand | Sort-Object Version -Descending)[0].Version
    $cand = @($cand | Where-Object { $_.Version -eq $latest })
    # la versiuni egale, limba ceruta are prioritate fata de ordinea surselor
    $cand = @(@($cand | Where-Object { $_.Lang -eq $Language.ToLower() }) + @($cand | Where-Object { $_.Lang -ne $Language.ToLower() }))
    Write-Info "Ultima versiune stabila: $(Format-Ver $latest) ($($cand[0].Arch), limba $($cand[0].Lang))"
    if ($cand[0].Lang -ne $Language.ToLower()) { Write-Warn "Versiunea nu este disponibila in limba '$Language'; se utilizeaza engleza." }

    # 2. versiunea instalata
    $target = Join-Path (Get-NativeProgramFiles) 'WinRAR'
    $inst = @(Get-Installations)
    foreach ($i in $inst) { Write-Info "Versiune instalata: $(Format-Ver $i.Version) - $($i.Dir)" }
    if (-not $inst.Count) { Write-Info 'WinRAR nu este instalat.' }
    $x86 = $(if (${env:ProgramFiles(x86)}) { Join-Path ${env:ProgramFiles(x86)} 'WinRAR' })
    # doar o instalare nativa in locatia standard face actualizarea inutila
    $native = @($inst | Where-Object { $_.Dir -ne $x86 })
    $old32 = @($inst | Where-Object { $x86 -and $_.Dir -eq $x86 })
    $other = @($native | Where-Object { $_.Dir -ne $target })
    if ($other.Count) { throw "WinRAR este instalat intr-o locatie nestandard ($($other[0].Dir)). Actualizati-l manual." }
    if (-not $inst.Count -and $OnlyIfInstalled) { Write-Good 'Nu este necesara nicio actiune.'; return 0 }
    if ($native.Count -and $native[0].Version -ge $latest -and -not $old32.Count) { Write-Good 'WinRAR este deja actualizat.'; return 0 }
    if ($CheckOnly) { Write-Warn "Este disponibila o actualizare: $($cand[0].Url)"; return 10 }

    $id = New-Object Security.Principal.WindowsPrincipal ([Security.Principal.WindowsIdentity]::GetCurrent())
    if (-not $id.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Sunt necesare drepturi de administrator sau SYSTEM.' }
    $close = [bool]$ForceClose
    if ($Interactive) {
        $q = $(if ($inst.Count) { "Actualizati WinRAR de la $(Format-Ver $inst[0].Version) la $(Format-Ver $latest)?" } else { "Instalati WinRAR $(Format-Ver $latest)?" })
        if (-not (Confirm-Step $q)) { Write-Info 'Operatiune anulata. Nu s-a modificat nimic.'; return 0 }
        if (@(Get-RarProcesses).Count -and -not $close) { $close = Confirm-Step 'WinRAR este in executie. Il inchideti fortat? (o arhivare in curs se poate pierde)' }
    }
    if (@(Get-RarProcesses).Count -and -not $close) { Write-Warn 'WinRAR este in executie; actualizarea a fost omisa.'; return 3 }

    $run = New-RunDir
    try {
        # 3. descarcare si verificare, inainte de orice modificare a sistemului
        $setup = Join-Path $run 'winrar-setup.exe'
        $ok = $false
        foreach ($c in $cand) {
            try {
                Write-Info "Se descarca: $($c.Url)"
                Invoke-WebRequest -Uri $c.Url -OutFile $setup -UseBasicParsing -TimeoutSec 300
                Assert-Signature $setup
                $ok = $true; break
            }
            catch { Write-Warn $_.Exception.Message; Remove-Item -LiteralPath $setup -Force -ErrorAction SilentlyContinue }
        }
        if (-not $ok) { throw 'Instalatorul nu a putut fi descarcat sau verificat. Sistemul nu a fost modificat.' }
        Write-Good 'Semnatura digitala a fost verificata (win.rar GmbH).'

        # 4. copia licentei si inchiderea proceselor
        $key = @(@($target) + @($old32 | ForEach-Object { $_.Dir }) | ForEach-Object { Join-Path $_ 'rarreg.key' } | Where-Object { Test-Path -LiteralPath $_ })
        $keyBk = Join-Path $run 'rarreg.key'
        if ($key.Count) { Copy-Item -LiteralPath $key[0] -Destination $keyBk -Force }
        if (@(Get-RarProcesses).Count -and -not $close) { Write-Warn 'WinRAR este in executie; actualizarea a fost omisa.'; return 3 }
        foreach ($p in Get-RarProcesses) { try { $p | Stop-Process -Force; Write-Warn "Proces inchis: $($p.ProcessName) ($($p.Id))" } catch { } }

        # 5. eliminarea versiunii pe 32 de biti, apoi instalarea
        foreach ($o in $old32) {
            $un = Join-Path $o.Dir 'uninstall.exe'
            if (Test-Path -LiteralPath $un) { Write-Info "Se dezinstaleaza versiunea pe 32 de biti: $($o.Dir)"; [void](Invoke-Silent $un) }
        }
        Write-Info 'Se instaleaza WinRAR...'
        $rc = Invoke-Silent $setup
        if ((Test-Path -LiteralPath $keyBk) -and -not (Test-Path -LiteralPath (Join-Path $target 'rarreg.key'))) {
            if (Test-Path -LiteralPath $target) { Copy-Item -LiteralPath $keyBk -Destination $target; Write-Info 'Licenta a fost restaurata.' }
        }

        # 6. verificarea rezultatului
        $now = Get-InstalledVersion $target
        if (-not $now -or $now -lt $latest) { throw "Instalarea nu a fost confirmata (cod de iesire: $rc; versiune gasita: $(if ($now) { Format-Ver $now } else { 'niciuna' }))." }
        Write-Good "WinRAR $(Format-Ver $now) este instalat."
        return 0
    }
    finally { Remove-Item -LiteralPath $run -Recurse -Force -ErrorAction SilentlyContinue }
}

$code = 1
try { $code = [int]@(Invoke-Main)[-1] }
catch { Write-Host "[EROARE] $($_.Exception.Message)" -ForegroundColor Red }
exit $code
