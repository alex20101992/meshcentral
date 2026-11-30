<#
.SYNOPSIS
    Actualizeaza sau instaleaza silentios ultima versiune stabila Google Chrome.

.DESCRIPTION
    - Afiseaza versiunea curenta inainte de orice operatiune; daca Chrome lipseste, il instaleaza.
    - Determina ultima versiune stabila prin API-ul oficial Google, ignorand versiunile aflate
      in difuzare limitata (implicit, sub 10% din calculatoare).
    - Aplica, in ordine: actualizarea deja descarcata, actualizatorul nativ Google, pachetul MSI oficial.
    - Verifica semnatura digitala (Google LLC) a fisierelor executate.
    - Nu afiseaza ferestre si nu inchide Chrome. Daca browserul este deschis, versiunea noua
      se activeaza la urmatoarea pornire a acestuia.
    - Are doua moduri: automat (implicit, fara intrebari) si cu confirmare (-Interactive).

.PARAMETER Interactive
    Afiseaza versiunea curenta si solicita confirmarea inainte de instalare sau actualizare.
    Fara acest parametru, scriptul ruleaza automat, fara intrebari (pentru grupuri de calculatoare).
.PARAMETER CheckOnly
    Doar afiseaza si compara versiunile, fara modificari.
.PARAMETER OnlyIfInstalled
    Nu instaleaza Chrome pe calculatoarele pe care acesta lipseste.
.PARAMETER CloseChrome
    Inchide fortat Chrome inainte de actualizare. ATENTIE: vizibil pentru utilizator.

.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Update-GoogleChrome.ps1
.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Update-GoogleChrome.ps1 -Interactive

.NOTES
    Cerinte   : Windows 10 / Server 2016 sau mai nou, Windows PowerShell 5.1, SYSTEM sau administrator.
    Invizibil : rulati ca SYSTEM (sesiunea 0); rularea ca utilizator conectat poate afisa consola.
    Jurnal    : %windir%\Logs\ScripturiIT\chrome_update.log
    Cod iesire: 0 = actualizat / nu este necesar; 1 = eroare; 10 = actualizare disponibila (-CheckOnly).
#>
[CmdletBinding()]
param(
    [switch]$Interactive,
    [switch]$CheckOnly,
    [switch]$OnlyIfInstalled,
    [switch]$CloseChrome
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]3072   # TLS 1.2

$Guid = '{8A69D345-D564-463C-AFF1-A69D9E530F96}'
$MinFraction = 0.1
$LogDir = Join-Path $env:windir 'Logs\ScripturiIT'
$LogFile = $null

function Write-Log([string]$Level, [string]$Text) {
    $line = "[$Level] $Text"
    $color = switch ($Level) { 'OK' { 'Green' } 'ATENTIE' { 'Yellow' } 'EROARE' { 'Red' } default { 'Cyan' } }
    Write-Host $line -ForegroundColor $color
    if ($script:LogFile) { try { Add-Content -LiteralPath $script:LogFile -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $line" } catch { } }
}

# arhitectura reala a unui executabil (Chrome pe 64 de biti se poate afla si in Program Files (x86))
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

function Get-OSArch {
    $a = $(if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE })
    switch ($a) { 'ARM64' { 'arm64' } 'AMD64' { 'x64' } default { 'x86' } }
}

function Get-FileVer([string]$File) {
    if (-not (Test-Path -LiteralPath $File)) { return $null }
    $v = $null
    if ([version]::TryParse("$((Get-Item -LiteralPath $File).VersionInfo.ProductVersion)", [ref]$v)) { $v }
}

# instalarea la nivel de calculator: versiunea activa si, daca exista, cea care asteapta repornirea browserului
function Get-ChromeInfo {
    $pf = $(if ($env:ProgramW6432) { $env:ProgramW6432 } else { $env:ProgramFiles })
    foreach ($r in @($pf, ${env:ProgramFiles(x86)} | Where-Object { $_ } | Select-Object -Unique)) {
        $dir = Join-Path $r 'Google\Chrome\Application'
        $exe = Join-Path $dir 'chrome.exe'
        $v = Get-FileVer $exe
        if ($v) { return [pscustomobject]@{ Exe = $exe; Dir = $dir; Version = $v; Pending = (Get-FileVer (Join-Path $dir 'new_chrome.exe')); Arch = (Get-PEArch $exe) } }
    }
}

function Get-UserInstalls {
    foreach ($p in @(Get-ChildItem 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList' -ErrorAction SilentlyContinue)) {
        $d = "$($p.GetValue('ProfileImagePath'))"
        if ($p.PSChildName -notmatch '^S-1-5-21-' -or -not $d) { continue }
        $v = Get-FileVer (Join-Path $d 'AppData\Local\Google\Chrome\Application\chrome.exe')
        if ($v) { [pscustomobject]@{ User = (Split-Path $d -Leaf); Version = $v } }
    }
}

# cea mai noua versiune difuzata suficient de larg; cele cu difuzare 0% sunt retrase sau in pregatire
function Select-Latest($Releases, [double]$Min) {
    $Releases | Where-Object { [double]$_.fraction -ge $Min } | ForEach-Object { [version]$_.version } | Sort-Object -Descending | Select-Object -First 1
}

function Get-LatestVersion([string]$Arch) {
    $plat = @{ x64 = 'win64'; x86 = 'win'; arm64 = 'win_arm64' }[$Arch]
    $u = "https://versionhistory.googleapis.com/v1/chrome/platforms/$plat/channels/stable/versions/all/releases?filter=endtime=none"
    Select-Latest @((Invoke-RestMethod -Uri $u -UseBasicParsing -TimeoutSec 30).releases) $MinFraction
}

function Assert-Google([string]$File) {
    $s = Get-AuthenticodeSignature -LiteralPath $File
    if ("$($s.Status)" -ne 'Valid') { throw "Semnatura digitala nu este valida ($($s.Status)): $File" }
    if ($s.SignerCertificate.Subject -notmatch '(^|, )O=Google LLC(,|$)') { throw "Fisier semnat de o entitate neasteptata: $($s.SignerCertificate.Subject)" }
}

function New-RunDir {
    $acl = New-Object Security.AccessControl.DirectorySecurity
    $acl.SetAccessRuleProtection($true, $false)
    foreach ($sid in 'S-1-5-18', 'S-1-5-32-544') {
        $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule((New-Object Security.Principal.SecurityIdentifier $sid), 'FullControl', 'ContainerInherit,ObjectInherit', 'None', 'Allow')))
    }
    $d = Join-Path $env:ProgramData ('ChromeUpdate_' + [guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($d, $acl)
    $d
}

function Invoke-Hidden([string]$File, [string]$Arguments, [int]$Minutes) {
    $p = Start-Process -FilePath $File -ArgumentList $Arguments -WindowStyle Hidden -PassThru
    [void]$p.Handle   # necesar pentru citirea ulterioara a codului de iesire
    if (-not $p.WaitForExit($Minutes * 60000)) { throw "Procesul nu s-a incheiat in $Minutes minute: $File" }
    $p.ExitCode
}

# $true daca versiunea activa sau cea in asteptare este suficient de noua
function Test-Current($Info, $Latest) {
    [bool]($Info -and $Latest -and ($Info.Version -ge $Latest -or ($Info.Pending -and $Info.Pending -ge $Latest)))
}

function Write-Final($Info) {
    if ($Info.Pending -and $Info.Pending -gt $Info.Version) { Write-Log 'OK' "Chrome $($Info.Pending) este instalat si se activeaza la urmatoarea pornire a browserului (versiune activa: $($Info.Version))." }
    else { Write-Log 'OK' "Chrome $($Info.Version) este instalat." }
}

# actualizare deja descarcata: se activeaza doar daca Chrome este inchis
function Invoke-PendingUpdate($Info) {
    if (-not $Info -or -not $Info.Pending -or @(Get-Process -Name chrome -ErrorAction SilentlyContinue).Count) { return }
    Write-Log 'INFO' "Se activeaza actualizarea deja descarcata: $($Info.Pending)"
    try {
        $setup = Join-Path $Info.Dir "$($Info.Pending)\Installer\setup.exe"
        if (-not (Test-Path -LiteralPath $setup)) { return }
        Assert-Google $setup
        [void](Invoke-Hidden $setup '--rename-chrome-exe --system-level' 3)
    }
    catch { Write-Log 'ATENTIE' $_.Exception.Message }
}

function Invoke-NativeUpdater {
    try {
        $u = [Activator]::CreateInstance([Type]::GetTypeFromCLSID('8A1D4361-2C08-4700-A351-3EAA9CBFF5E4'))
        $b = $u.createAppBundleWeb()
        $b.initialize()
        $b.createInstalledApp($Guid)
        $b.checkForUpdate()
        $started = $false; $s = 0
        $sw = [Diagnostics.Stopwatch]::StartNew()
        while ($sw.Elapsed.TotalSeconds -lt 300) {
            Start-Sleep -Milliseconds 500
            $s = [int]$b.appWeb(0).currentState.stateValue
            if ($s -eq 4 -and -not $started) { $b.install(); $started = $true }
            if ($s -eq 14 -or $s -ge 16) { break }
        }
        $txt = switch ($s) { 14 { 'actualizare instalata' } 16 { 'nu exista o actualizare oferita' } 17 { 'eroare' } default { "stare $s" } }
        Write-Log 'INFO' "Actualizator Google: $txt"
    }
    catch { Write-Log 'INFO' "Actualizatorul Google nu este disponibil: $($_.Exception.Message)" }
}

function Install-Msi([string]$Arch) {
    $name = @{ x64 = 'googlechromestandaloneenterprise64.msi'; x86 = 'googlechromestandaloneenterprise.msi'; arm64 = 'googlechromestandaloneenterprise_arm64.msi' }[$Arch]
    $run = New-RunDir
    try {
        $msi = Join-Path $run $name
        Write-Log 'INFO' "Se descarca: https://dl.google.com/chrome/install/$name"
        Invoke-WebRequest -Uri "https://dl.google.com/chrome/install/$name" -OutFile $msi -UseBasicParsing -TimeoutSec 900
        Assert-Google $msi
        Write-Log 'OK' ('Pachet descarcat si verificat (Google LLC): {0:N0} MB' -f ((Get-Item -LiteralPath $msi).Length / 1MB))
        $rc = Invoke-Hidden (Join-Path $env:windir 'System32\msiexec.exe') "/i `"$msi`" /qn /norestart" 20
        if (@(0, 3010, 1641) -notcontains $rc) { throw "Instalarea MSI a esuat (cod $rc)." }
    }
    finally { Remove-Item -LiteralPath $run -Recurse -Force -ErrorAction SilentlyContinue }
}

# numai un raspuns explicit D/DA confirma; lipsa consolei sau Enter inseamna anulare
function Confirm-Step([string]$Question) {
    $answer = ''
    try { $answer = Read-Host "$Question [D/N]" } catch { }
    [bool]("$answer".Trim() -match '^(d|da|y|yes)$')
}

function Invoke-Main {
    # 1. versiunea curenta, inaintea oricarei operatiuni
    $info = Get-ChromeInfo
    $arch = $(if ($info) { $info.Arch } else { Get-OSArch })
    if ($info) {
        Write-Log 'INFO' "Versiune curenta: $($info.Version) ($arch)"
        if ($info.Pending) { Write-Log 'INFO' "Versiune in asteptarea repornirii browserului: $($info.Pending)" }
    }
    else { Write-Log 'INFO' 'Versiune curenta: Chrome nu este instalat la nivel de calculator.' }
    foreach ($u in @(Get-UserInstalls)) { Write-Log 'INFO' "Instalare separata, doar pentru utilizatorul $($u.User): $($u.Version)" }
    if (-not $info -and $OnlyIfInstalled) { Write-Log 'OK' 'Nu este necesara nicio actiune.'; return 0 }

    # 2. ultima versiune
    $latest = $null
    try { $latest = Get-LatestVersion $arch } catch { Write-Log 'ATENTIE' "Versiunea oficiala nu a putut fi citita: $($_.Exception.Message)" }
    if ($latest) { Write-Log 'INFO' "Ultima versiune stabila: $latest" }
    $close = $CloseChrome -and -not $CheckOnly
    if ($latest -and (Test-Current $info $latest) -and -not ($info.Pending -and $close)) {
        if ($info.Version -lt $latest -and -not $CheckOnly -and $IsAdmin -and -not $Interactive) { Invoke-PendingUpdate $info; $info = Get-ChromeInfo }
        Write-Final $info
        return 0
    }
    if ($CheckOnly) {
        if (-not $latest) { return 1 }
        Write-Log 'ATENTIE' $(if ($info) { 'Este disponibila o actualizare.' } else { 'Chrome poate fi instalat.' })
        return 10
    }

    if (-not $IsAdmin) { throw 'Sunt necesare drepturi de administrator sau SYSTEM.' }
    if ($Interactive) {
        $to = $(if ($latest) { "versiunea $latest" } else { 'ultima versiune oferita de Google' })
        $q = $(if ($info) { "Actualizati Chrome de la $($info.Version) la ${to}?" } else { "Instalati Chrome, ${to}?" })
        if (-not (Confirm-Step $q)) { Write-Log 'INFO' 'Operatiune anulata. Nu s-a modificat nimic.'; return 0 }
    }
    if ($close) {
        $p = @(Get-Process -Name chrome -ErrorAction SilentlyContinue)
        if ($p.Count) {
            Write-Log 'ATENTIE' "Se inchid $($p.Count) procese Chrome."
            $p | Stop-Process -Force -ErrorAction SilentlyContinue
            $p | Wait-Process -Timeout 15 -ErrorAction SilentlyContinue
        }
    }

    # 3. actualizare deja descarcata, actualizator nativ, pachet MSI
    $before = $(if ($info) { $info.Version })
    if ($info) {
        Write-Log 'INFO' 'Se actualizeaza Chrome...'
        Invoke-PendingUpdate $info
        $info = Get-ChromeInfo
        if (-not (Test-Current $info $latest)) { Invoke-NativeUpdater; $info = Get-ChromeInfo }
    }
    else { Write-Log 'INFO' 'Se instaleaza Chrome...' }
    if (-not (Test-Current $info $latest)) { Install-Msi $arch; $info = Get-ChromeInfo }

    # 4. verificarea rezultatului
    if (-not $info) { throw 'Instalarea nu a fost confirmata.' }
    Write-Final $info
    if ($latest -and -not (Test-Current $info $latest)) { Write-Log 'ATENTIE' "Pachetul oficial contine o versiune anterioara celei anuntate ($latest); reincercati mai tarziu." }
    if ($before) { Write-Log 'INFO' "Versiune inainte de actualizare: $before" }
    return 0
}

$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$IsAdmin = (New-Object Security.Principal.WindowsPrincipal $id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if ($IsAdmin -and -not $CheckOnly) {
    try { [void](New-Item -ItemType Directory -Path $LogDir -Force); $LogFile = Join-Path $LogDir 'chrome_update.log' } catch { }
}
if ((Get-Process -Id $PID).SessionId -ne 0) { Write-Log 'ATENTIE' 'Scriptul ruleaza in sesiunea unui utilizator; consola poate fi vizibila. Pentru rulare invizibila, folositi contul SYSTEM.' }

$code = 1
try { $code = [int]@(Invoke-Main)[-1] }
catch { Write-Log 'EROARE' $_.Exception.Message }
exit $code
