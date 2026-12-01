<#
.SYNOPSIS
    Investigheaza ce utilizator, program sau configurare genereaza autentificari esuate catre un server.

.DESCRIPTION
    Se ruleaza pe calculatorul SURSA, ca SYSTEM sau administrator. Colecteaza elementele care refera tinta:
      - unitati mapate, imprimante, istoric Explorer/RDP si autorun, pentru toate profilurile
      - sarcini programate, servicii, procese si porturi de imprimanta
      - comenzi rapide, liste recente si fisiere de configurare (doar caile fisierelor)
      - jurnalele SMBClient si evenimentele Security 4648 din ultimele 24 de ore
      - net use, Credential Manager (fara parole) si imprimantele utilizatorilor conectati
      - in timp real: procesul care deschide conexiuni catre tinta
    Nu modifica permanent sistemul. Auditul conexiunilor (5156) se activeaza temporar, numai daca era oprit,
    si se readuce la final la starea initiala.

.PARAMETER TargetIP
    Adresa IP a serverului tinta. Daca lipsesc si IP-ul, si numele, scriptul le solicita.
.PARAMETER TargetName
    Numele serverului tinta.
.PARAMETER SourceName
    Numele calculatorului sursa din alerta (optional), pentru verificarea corespondentei.
.PARAMETER SentUser
    Contul trimis catre tinta, conform alertei (optional).
.PARAMETER MonitorSeconds
    Durata monitorizarii in timp real (10 - 3600, implicit 120).
.PARAMETER OutDir
    Folderul raportului. Implicit: %ProgramFiles%\ScripturiIT\Rapoarte, accesibil doar administratorilor.
.PARAMETER NoDeepSearch
    Nu cauta in fisierele de configurare.
.PARAMETER NoAudit
    Nu activeaza auditul temporar al conexiunilor.

.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Investigare-LogonEsuat.ps1
.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Investigare-LogonEsuat.ps1 -TargetIP 192.0.2.10 -TargetName SERVER01

.NOTES
    Cerinte   : Windows 10 / Server 2016 sau mai nou, Windows PowerShell 5.1, SYSTEM sau administrator.
    Cod iesire: 0 = raport creat; 1 = eroare; 2 = conditii neindeplinite.
#>
[CmdletBinding()]
param(
    [string]$TargetIP   = '',
    [string]$TargetName = '',
    [string]$SourceName = '',
    [string]$SentUser   = '',
    [ValidateRange(10, 3600)]
    [int]$MonitorSeconds = 120,
    [string]$OutDir = '',
    [switch]$NoDeepSearch,
    [switch]$NoAudit
)

$ErrorActionPreference = 'SilentlyContinue'
$ProgressPreference    = 'SilentlyContinue'

function Test-Admin {
    (New-Object Security.Principal.WindowsPrincipal ([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Test-IPv4([string]$Text) {
    $ip = $null
    [bool]($Text -match '^\d{1,3}(\.\d{1,3}){3}$' -and [Net.IPAddress]::TryParse($Text, [ref]$ip))
}

# potrivire exacta: 192.0.2.1 nu trebuie sa se potriveasca cu 192.0.2.10, nici PC1 cu PC10
function New-TargetRegex([string[]]$Names) {
    @($Names | Where-Object { $_ } | ForEach-Object {
        if (Test-IPv4 $_) { '(?<![\d.])' + [regex]::Escape($_) + '(?!\d|\.\d)' }
        else { '(?<![\w-])' + [regex]::Escape($_) + '(?![\w-])' }
    }) -join '|'
}

function Resolve-IPv4([string]$Name) {
    try { @([Net.Dns]::GetHostAddresses($Name) | Where-Object { $_.AddressFamily -eq 'InterNetwork' })[0].IPAddressToString } catch { '' }
}

# folder accesibil doar SYSTEM si administratorilor; utilizatorii pot doar parcurge, daca este cerut
function New-SecureDir([string]$Path, [switch]$UsersTraverse) {
    $acl = New-Object Security.AccessControl.DirectorySecurity
    $acl.SetAccessRuleProtection($true, $false)
    foreach ($sid in 'S-1-5-18', 'S-1-5-32-544') {
        $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule((New-Object Security.Principal.SecurityIdentifier $sid), 'FullControl', 'ContainerInherit,ObjectInherit', 'None', 'Allow')))
    }
    if ($UsersTraverse) { $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule((New-Object Security.Principal.SecurityIdentifier 'S-1-5-32-545'), 'ReadAndExecute', 'None', 'None', 'Allow'))) }
    [void][IO.Directory]::CreateDirectory($Path, $acl)
    if (-not (Test-Path -LiteralPath $Path)) { throw "Folderul nu a putut fi creat: $Path" }
}

# valoarea auditului (0 - 3) pentru o subcategorie, din copia auditpol; -1 = necunoscuta
function Get-AuditValue([string[]]$Csv, [string]$Guid) {
    foreach ($l in $Csv) {
        if ($l -like "*$Guid*") { $v = ($l -split ',')[-1].Trim().Trim('"'); if ($v -match '^[0-3]$') { return [int]$v } }
    }
    -1
}

if (-not (Test-Admin)) { Write-Host '[EROARE] Sunt necesare drepturi de administrator sau SYSTEM.' -ForegroundColor Red; exit 2 }
if (-not $TargetIP -and -not $TargetName) {
    $ans = ''
    try { $ans = "$(Read-Host 'Adresa IP sau numele serverului tinta')".Trim() } catch { }
    if (Test-IPv4 $ans) {
        $TargetIP = $ans
        try { $TargetName = "$(Read-Host 'Numele serverului tinta (optional, Enter = omite)')".Trim() } catch { }
    }
    else { $TargetName = $ans }
}
if ($TargetIP -and -not (Test-IPv4 $TargetIP)) { Write-Host '[EROARE] Adresa IP a tintei nu este valida.' -ForegroundColor Red; exit 2 }
if ($TargetName -and $TargetName -notmatch '^[A-Za-z0-9._-]+$') { Write-Host '[EROARE] Numele tintei nu este valid.' -ForegroundColor Red; exit 2 }
if (-not $TargetIP -and -not $TargetName) { Write-Host '[EROARE] Tinta nu a fost indicata.' -ForegroundColor Red; exit 2 }
if (-not $TargetIP) { $TargetIP = "$(Resolve-IPv4 $TargetName)" }

$stamp  = Get-Date -Format 'yyyyMMdd_HHmmss'
$RunDir = Join-Path $env:ProgramData ('Investigare_' + [guid]::NewGuid().ToString('N'))
try {
    if (-not $OutDir) { $OutDir = Join-Path $env:ProgramFiles 'ScripturiIT\Rapoarte' }
    if (-not (Test-Path -LiteralPath $OutDir)) { New-SecureDir $OutDir }
    # fisierele temporare rulate in sesiunea utilizatorilor nu pot fi modificate de acestia
    New-SecureDir $RunDir -UsersTraverse
}
catch { Write-Host "[EROARE] $($_.Exception.Message)" -ForegroundColor Red; exit 1 }

$Report   = Join-Path $OutDir ('Raport_{0}_{1}.txt' -f $env:COMPUTERNAME, $stamp)
$rx       = New-TargetRegex @($TargetIP, $TargetName)
$Findings = New-Object System.Collections.Generic.List[string]
Write-Host "Investigare in curs: $(@($TargetIP, $TargetName | Where-Object { $_ }) -join ' / '). Durata estimata: cateva minute." -ForegroundColor Cyan

function W  { param([string]$t = '') Add-Content -LiteralPath $Report -Value $t -Encoding UTF8 }
function WO { param($o) if ($o) { W (($o | Format-Table -AutoSize -Wrap | Out-String -Width 400).TrimEnd()) } else { W '  (nimic)' } }
function H  { param([string]$t) W ''; W ('=' * 95); W ('  ' + $t); W ('=' * 95) }
function F  { param([string]$t) [void]$Findings.Add($t); W ('  >>> GASIT: ' + $t) }

# =====================================================================================
H '1. INFORMATII GENERALE'
$os = Get-CimInstance Win32_OperatingSystem
W ('Data raport   : {0}' -f (Get-Date))
W ('Calculator    : {0}' -f $env:COMPUTERNAME)
W ('OS            : {0} {1}' -f $os.Caption, $os.Version)
W ('Rulat ca      : {0}' -f [Security.Principal.WindowsIdentity]::GetCurrent().Name)
W ('IP local      : {0}' -f ((Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' }).IPAddress -join ', '))
W ('Tinta         : {0} ({1})' -f $TargetIP, $TargetName)

if ($SourceName -and $env:COMPUTERNAME -ne $SourceName) {
    F ("ATENTIE: acest PC se numeste {0}, dar in alerta sursa este {1}. Verificati daca IP-ul sursa nu apartine altui dispozitiv (DHCP/ARP)." -f $env:COMPUTERNAME, $SourceName)
}
W ''
W 'Sesiuni utilizatori (quser):'
W ((& quser.exe 2>&1 | Out-String).TrimEnd())
W ''
W 'Conturi locale:'
WO (Get-LocalUser | Select-Object Name, Enabled, LastLogon, PasswordLastSet)
if ($SentUser -and (Get-LocalUser -Name $SentUser)) {
    F ("Pe acest PC exista contul local '{0}' - contul trimis catre tinta. Conexiunea poate proveni din sesiunea lui." -f $SentUser)
}

$Interactive = @()
foreach ($p in Get-CimInstance Win32_Process -Filter "Name='explorer.exe'") {
    $o = Invoke-CimMethod -InputObject $p -MethodName GetOwner
    if ($o.User) { $Interactive += [pscustomobject]@{ User = "$($o.Domain)\$($o.User)"; SessionId = $p.SessionId } }
}
$Interactive = @($Interactive | Sort-Object User -Unique)
W ''
W 'Utilizatori cu desktop activ (explorer.exe):'
WO $Interactive

# =====================================================================================
H '2. REGISTRY UTILIZATORI (unitati mapate, imprimante, istoric Explorer, autorun, RDP)'
$null = New-PSDrive -Name HKU -PSProvider Registry -Root HKEY_USERS -Scope Script
$Profiles = @(Get-CimInstance Win32_UserProfile | Where-Object { -not $_.Special -and $_.LocalPath -like '*\Users\*' })

foreach ($prof in $Profiles) {
    $sid  = $prof.SID
    $name = $prof.LocalPath
    try { $name = (New-Object Security.Principal.SecurityIdentifier($sid)).Translate([Security.Principal.NTAccount]).Value } catch {}

    $loadedHere = $false
    if (Test-Path "HKU:\$sid") {
        $root = "HKU:\$sid"
    } else {
        $hive = Join-Path $prof.LocalPath 'NTUSER.DAT'
        if (-not (Test-Path $hive)) { continue }
        & reg.exe load "HKU\INV_$sid" "$hive" 2>&1 | Out-Null
        $root = "HKU:\INV_$sid"
        $loadedHere = $true
        if (-not (Test-Path $root)) { W "  [$name] hive-ul NTUSER.DAT nu a putut fi incarcat"; continue }
    }

    W ''
    W ('--- Profil: {0}  ({1})  sesiune activa: {2}' -f $name, $prof.LocalPath, (-not $loadedHere))

    # Unitati mapate persistente
    foreach ($k in Get-ChildItem "$root\Network") {
        $p = Get-ItemProperty $k.PSPath
        $line = 'Unitate mapata {0}: -> {1}  (user salvat: "{2}")' -f $k.PSChildName.ToUpper(), $p.RemotePath, $p.UserName
        if ($p.RemotePath -match $rx) { F "[$name] $line" } else { W "  $line" }
    }
    # Imprimante de retea
    foreach ($k in Get-ChildItem "$root\Printers\Connections") {
        $pn = $k.PSChildName -replace ',', '\'
        if ($pn -match $rx) { F "[$name] Imprimanta de retea conectata: $pn" } else { W "  Imprimanta retea: $pn" }
    }
    # Resurse deschise in Explorer
    foreach ($k in Get-ChildItem "$root\Software\Microsoft\Windows\CurrentVersion\Explorer\MountPoints2") {
        if ($k.PSChildName -match $rx) { F ('[{0}] Resursa accesata din Explorer (MountPoints2): {1}' -f $name, ($k.PSChildName -replace '#', '\')) }
    }
    # Istoric "Map Network Drive"
    $mru = Get-ItemProperty "$root\Software\Microsoft\Windows\CurrentVersion\Explorer\Map Network Drive MRU"
    if ($mru) { foreach ($pp in $mru.PSObject.Properties) { if ($pp.Name -notlike 'PS*' -and "$($pp.Value)" -match $rx) { F "[$name] Istoric 'Map Network Drive': $($pp.Value)" } } }
    # Autorun utilizator
    foreach ($rk in 'Run', 'RunOnce') {
        $r = Get-ItemProperty "$root\Software\Microsoft\Windows\CurrentVersion\$rk"
        if ($r) { foreach ($pp in $r.PSObject.Properties) { if ($pp.Name -notlike 'PS*' -and "$($pp.Value)" -match $rx) { F "[$name] Autorun ${rk}: $($pp.Name) = $($pp.Value)" } } }
    }
    # Istoric RDP
    foreach ($k in Get-ChildItem "$root\Software\Microsoft\Terminal Server Client\Servers") {
        if ($k.PSChildName -match $rx) { F ('[{0}] Istoric RDP catre {1} (user: {2})' -f $name, $k.PSChildName, (Get-ItemProperty $k.PSPath).UsernameHint) }
    }
    $def = Get-ItemProperty "$root\Software\Microsoft\Terminal Server Client\Default"
    if ($def) { foreach ($pp in $def.PSObject.Properties) { if ($pp.Name -notlike 'PS*' -and "$($pp.Value)" -match $rx) { F "[$name] RDP MRU: $($pp.Value)" } } }

    if ($loadedHere) {
        $k = $p = $r = $mru = $def = $null
        foreach ($try in 1..3) {
            [gc]::Collect(); [gc]::WaitForPendingFinalizers(); Start-Sleep -Milliseconds 300
            & reg.exe unload "HKU\INV_$sid" 2>&1 | Out-Null
            if ($LASTEXITCODE -eq 0) { break }
        }
        if ($LASTEXITCODE -ne 0) { W "  [$name] profilul din registru nu a putut fi descarcat; se elibereaza la repornire" }
    }
}

# =====================================================================================
H '3. CONFIGURATIE SISTEM (SMB, imprimante, sarcini programate, servicii, procese, autorun)'
W 'net use (context SYSTEM/admin):'
W ((& net.exe use 2>&1 | Out-String).TrimEnd())
W ''
W 'Conexiuni SMB active (Get-SmbConnection):'
WO (Get-SmbConnection | Select-Object ServerName, ShareName, UserName, Credential, Dialect, NumOpens)
foreach ($c in Get-SmbConnection) { if ($c.ServerName -match $rx) { F "Conexiune SMB activa: \\$($c.ServerName)\$($c.ShareName) ca $($c.UserName) / $($c.Credential)" } }

foreach ($x in Get-PrinterPort) {
    if ("$($x.Name) $($x.PrinterHostAddress) $($x.HostName)" -match $rx) { F "Port imprimanta catre tinta: $($x.Name) ($($x.PrinterHostAddress))" }
}
foreach ($x in Get-Printer) {
    if ("$($x.Name) $($x.PortName) $($x.ComputerName) $($x.ShareName)" -match $rx) { F "Imprimanta instalata: $($x.Name)  port=$($x.PortName)  tip=$($x.Type)" }
}
foreach ($t in Get-ScheduledTask) {
    foreach ($a in $t.Actions) {
        $s = "$($a.Execute) $($a.Arguments) $($a.WorkingDirectory)"
        if ($s -match $rx) { F ('Sarcina programata: {0}{1} [{2}] -> {3}  (ruleaza ca: {4})' -f $t.TaskPath, $t.TaskName, $t.State, $s.Trim(), $t.Principal.UserId) }
    }
}
foreach ($s in Get-CimInstance Win32_Service) {
    if ("$($s.PathName)" -match $rx) { F "Serviciu: $($s.Name) [$($s.State)] -> $($s.PathName)" }
}
foreach ($p in Get-CimInstance Win32_Process) {
    if ("$($p.CommandLine)" -match $rx) { F "Proces activ cu tinta in linia de comanda: $($p.Name) PID=$($p.ProcessId) -> $($p.CommandLine)" }
}
foreach ($rk in 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce') {
    $r = Get-ItemProperty $rk
    if ($r) { foreach ($pp in $r.PSObject.Properties) { if ($pp.Name -notlike 'PS*' -and "$($pp.Value)" -match $rx) { F "Autorun HKLM: $($pp.Name) = $($pp.Value)" } } }
}
$hosts = Get-Content "$env:windir\System32\drivers\etc\hosts" | Where-Object { $_ -match $rx -and $_ -notmatch '^\s*#' }
foreach ($line in $hosts) { F "Intrare in fisierul hosts: $line" }

# =====================================================================================
H '4. COMENZI RAPIDE, ACCES RAPID / LISTE RECENTE, FISIERE DE CONFIGURARE'
$wsh = New-Object -ComObject WScript.Shell
$lnkDirs = @('C:\Users\Public\Desktop', "$env:ProgramData\Microsoft\Windows\Start Menu")
foreach ($prof in $Profiles) {
    $lp = $prof.LocalPath
    $lnkDirs += "$lp\Desktop", "$lp\OneDrive\Desktop", "$lp\Links",
                "$lp\AppData\Roaming\Microsoft\Windows\Start Menu",
                "$lp\AppData\Roaming\Microsoft\Windows\Recent",
                "$lp\AppData\Roaming\Microsoft\Windows\Network Shortcuts"
}
foreach ($f in Get-ChildItem -Path $lnkDirs -Filter *.lnk -Recurse -File) {
    try {
        $sc = $wsh.CreateShortcut($f.FullName)
        $s = "$($sc.TargetPath) $($sc.Arguments) $($sc.WorkingDirectory)"
        if ($s -match $rx) { F "Comanda rapida: $($f.FullName) -> $($s.Trim())" }
    } catch {}
}
foreach ($prof in $Profiles) {
    foreach ($d in 'AutomaticDestinations', 'CustomDestinations') {
        foreach ($f in Get-ChildItem "$($prof.LocalPath)\AppData\Roaming\Microsoft\Windows\Recent\$d" -File) {
            try {
                $txt = [Text.Encoding]::Unicode.GetString([IO.File]::ReadAllBytes($f.FullName))
                if ($txt -match $rx) { F ('Acces rapid / Jump list ({0}): {1} - resurse de pe tinta in lista recenta a unui program (f01b4d95cf55d32a = Acces rapid Explorer)' -f $prof.LocalPath, $f.Name) }
            } catch {}
        }
    }
}

if (-not $NoDeepSearch) {
    W ''
    W 'Cautare in fisiere de configurare (ini, cfg, config, xml, json, v8i, udl, dsn, bat, cmd, ps1, vbs, rdp)...'
    $inc = '*.ini', '*.cfg', '*.conf', '*.config', '*.xml', '*.json', '*.v8i', '*.udl', '*.dsn', '*.bat', '*.cmd', '*.ps1', '*.vbs', '*.rdp'
    $excl = '\\(Windows Defender|Packages|Temp|INetCache|Mozilla|Google\\Chrome|Microsoft\\Edge|ScripturiIT)\\'
    $targets = @(@{ P = $env:ProgramData; D = 6 }, @{ P = $env:SystemDrive + '\'; D = 1 })
    if (${env:ProgramFiles(x86)}) { $targets += @{ P = ${env:ProgramFiles(x86)}; D = 3 } }
    $targets += @{ P = $env:ProgramFiles; D = 3 }
    foreach ($prof in $Profiles) {
        foreach ($sub in 'AppData\Roaming', 'Desktop', 'Documents') { $targets += @{ P = (Join-Path $prof.LocalPath $sub); D = 6 } }
    }
    $deadline = (Get-Date).AddMinutes(4)
    foreach ($t in $targets) {
        if ((Get-Date) -gt $deadline) { W '  (limita de timp pentru cautare atinsa)'; break }
        Get-ChildItem -Path $t.P -Include $inc -Recurse -Depth $t.D -File |
            Where-Object { (Get-Date) -lt $deadline -and $_.Length -lt 2MB -and $_.FullName -notmatch $excl } |
            ForEach-Object {
                if (Select-String -LiteralPath $_.FullName -Pattern $rx -Quiet) { F "Fisier care contine tinta: $($_.FullName)" }
            }
    }
}

# =====================================================================================
H '5. JURNALE EVENIMENTE (ultimele 24h)'
$since = (Get-Date).AddHours(-24)
foreach ($log in 'Microsoft-Windows-SMBClient/Security', 'Microsoft-Windows-SMBClient/Connectivity', 'Microsoft-Windows-SMBClient/Operational') {
    $ev = @(Get-WinEvent -FilterHashtable @{ LogName = $log; StartTime = $since } -MaxEvents 5000 | Where-Object { $_.Message -match $rx })
    W ''
    W ('[{0}] evenimente care mentioneaza tinta: {1}' -f $log, $ev.Count)
    if ($ev.Count) {
        F ("Jurnal {0}: {1} evenimente catre tinta in 24h (prima: {2}, ultima: {3})" -f $log, $ev.Count, $ev[-1].TimeCreated, $ev[0].TimeCreated)
        WO ($ev | Group-Object Id | Select-Object @{ n = 'EventID'; e = { $_.Name } }, Count)
        foreach ($e in ($ev | Select-Object -First 3)) {
            W ('  --- {0}  ID {1}' -f $e.TimeCreated, $e.Id)
            W ((($e.Message -split "`n") | Select-Object -First 25) -join "`n")
        }
    }
}
$ev = @(Get-WinEvent -FilterHashtable @{ LogName = 'Security'; Id = 4648; StartTime = $since } -MaxEvents 3000 | Where-Object { $_.Message -match $rx })
W ''
W ('[Security 4648 - logon cu credentiale explicite catre tinta]: {0}' -f $ev.Count)
if ($ev.Count) {
    $rows = foreach ($e in $ev) {
        $x = [xml]$e.ToXml(); $d = @{}
        foreach ($n in $x.Event.EventData.Data) { $d[$n.Name] = $n.'#text' }
        [pscustomobject]@{ Proces = $d['ProcessName']; Subiect = "$($d['SubjectDomainName'])\$($d['SubjectUserName'])"; CatreUser = "$($d['TargetDomainName'])\$($d['TargetUserName'])"; Server = $d['TargetServerName'] }
    }
    $g = $rows | Group-Object Proces, Subiect, CatreUser, Server | Select-Object Count, Name
    WO $g
    foreach ($r in $g) { F "4648: $($r.Name) (de $($r.Count) ori)" }
}

# =====================================================================================
H '6. CONTEXTUL UTILIZATORILOR CONECTATI (net use, Credential Manager, imprimante)'
$UserScript = @'
param([string]$Out)
$ErrorActionPreference = 'SilentlyContinue'
$r = New-Object System.Text.StringBuilder
function A([string]$t) { [void]$r.AppendLine($t) }
A ('Utilizator: ' + [Security.Principal.WindowsIdentity]::GetCurrent().Name)
A ''; A '--- net use ---';                A ((net use 2>&1 | Out-String))
A '--- Get-SmbMapping ---';               A ((Get-SmbMapping | Format-Table LocalPath, RemotePath, Status -AutoSize | Out-String -Width 300))
A '--- Unitati de retea (PSDrive) ---';   A ((Get-PSDrive -PSProvider FileSystem | Where-Object { $_.DisplayRoot } | Format-Table Name, DisplayRoot -AutoSize | Out-String -Width 300))
A '--- Credential Manager (cmdkey /list) ---'; A ((cmdkey /list 2>&1 | Out-String))
A '--- Imprimante ---';                   A ((Get-Printer | Format-Table Name, Type, ComputerName, PortName -AutoSize | Out-String -Width 300))
[IO.File]::WriteAllText($Out, $r.ToString(), [Text.Encoding]::UTF8)
'@
$userPs = Join-Path $RunDir 'user_part.ps1'
Set-Content -LiteralPath $userPs -Value $UserScript -Encoding UTF8

if (-not $Interactive.Count) { W '  Niciun utilizator nu are sesiune activa - partea de context utilizator a fost sarita.' }
foreach ($s in $Interactive) {
    $safe = ($s.User -replace '[\\/:*?"<>| ]', '_')
    $uOut = Join-Path $RunDir "user_$safe.txt"
    $vbs  = Join-Path $RunDir "run_$safe.vbs"
    $cmd  = 'powershell.exe -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $userPs + '" -Out "' + $uOut + '"'
    # fara fereastra in sesiunea utilizatorului
    Set-Content -LiteralPath $vbs -Value ('CreateObject("WScript.Shell").Run "' + ($cmd -replace '"', '""') + '", 0, True') -Encoding ASCII
    [IO.File]::WriteAllText($uOut, '')
    & icacls.exe $userPs /grant "$($s.User):(R)" /Q | Out-Null
    & icacls.exe $vbs /grant "$($s.User):(R)" /Q | Out-Null
    & icacls.exe $uOut /grant "$($s.User):(M)" /Q | Out-Null
    $tn  = "Inv_UserCtx_${safe}_$stamp"
    $act = New-ScheduledTaskAction -Execute "$env:windir\System32\wscript.exe" -Argument ('//B //Nologo "' + $vbs + '"')
    $pri = New-ScheduledTaskPrincipal -UserId $s.User -LogonType Interactive -RunLevel Limited
    $set = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 2)
    Register-ScheduledTask -TaskName $tn -Action $act -Principal $pri -Settings $set -Force | Out-Null
    Start-ScheduledTask -TaskName $tn
    $t0 = Get-Date
    do { Start-Sleep -Seconds 2; $len = (Get-Item -LiteralPath $uOut).Length; $st = "$((Get-ScheduledTask -TaskName $tn).State)" } while (($len -eq 0 -or $st -eq 'Running') -and ((Get-Date) - $t0).TotalSeconds -lt 120)
    Start-Sleep -Seconds 1
    Unregister-ScheduledTask -TaskName $tn -Confirm:$false
    W ''
    W "##### $($s.User) #####"
    if ($len -gt 0) {
        $c = Get-Content -LiteralPath $uOut -Raw -Encoding UTF8
        W $c
        foreach ($ln in ($c -split "`r?`n")) { if ($ln -match $rx) { F "[$($s.User)] $($ln.Trim())" } }
    } else {
        W '  (nu s-a putut colecta - sarcina nu a rulat in sesiunea utilizatorului)'
    }
}

# =====================================================================================
H ('7. MONITORIZARE IN TIMP REAL ({0} sec) - ce proces se conecteaza la {1}' -f $MonitorSeconds, $TargetIP)
$auditGuid = '{0CCE9226-69AE-11D9-BED3-505054503030}'   # Filtering Platform Connection, independent de limba Windows
$auditOn = $false
if ($NoAudit -or -not $TargetIP) { W 'Auditul conexiunilor nu a fost activat.' }
else {
    $auditCsv = Join-Path $RunDir 'audit.csv'
    & auditpol.exe /backup /file:"$auditCsv" | Out-Null
    $auditVal = Get-AuditValue @(Get-Content -LiteralPath $auditCsv) $auditGuid
    # se modifica doar aceasta optiune si doar daca era oprita; o stare necunoscuta ramane neatinsa
    if ($auditVal -eq 0 -or $auditVal -eq 2) {
        $auditOn = $true
        & auditpol.exe /set /subcategory:"$auditGuid" /success:enable | Out-Null
        if ($LASTEXITCODE -ne 0) { W 'Auditul conexiunilor nu a putut fi activat.' }
    }
    elseif ($auditVal -lt 0) { W 'Starea auditului nu a putut fi citita; auditul nu a fost modificat.' }
}
$monStart = Get-Date
$seen = @{}
try {
    $end = $monStart.AddSeconds($MonitorSeconds)
    while ((Get-Date) -lt $end) {
        if (-not $TargetIP) { break }
        foreach ($c in Get-NetTCPConnection -RemoteAddress $TargetIP) {
            $k = '{0}|{1}' -f $c.OwningProcess, $c.RemotePort
            if ($seen.ContainsKey($k)) { $seen[$k].Vazut++ }
            else { $seen[$k] = [pscustomobject]@{ PrimaData = (Get-Date).ToString('HH:mm:ss.fff'); PID = [int]$c.OwningProcess; PortTinta = [int]$c.RemotePort; Stare = "$($c.State)"; Vazut = 1 } }
        }
        Start-Sleep -Milliseconds 250
    }
} finally {
    if ($auditOn) {
        & auditpol.exe /set /subcategory:"$auditGuid" /success:disable | Out-Null
        if ($LASTEXITCODE -ne 0) { F "ATENTIE: auditul conexiunilor nu a putut fi oprit. Rulati: auditpol /set /subcategory:`"$auditGuid`" /success:disable" }
    }
}
if (-not $TargetIP) { W 'Adresa IP a tintei nu a putut fi determinata; monitorizarea a fost omisa.' }

W 'Conexiuni TCP observate (Get-NetTCPConnection):'
WO ($seen.Values | Sort-Object PID, PortTinta)

$xp = "*[System[(EventID=5156)]] and *[EventData[Data[@Name='DestAddress']='$TargetIP']]"
$wfpRows = @(foreach ($e in (Get-WinEvent -LogName Security -FilterXPath $xp -MaxEvents 5000 | Where-Object { $_.TimeCreated -ge $monStart })) {
    $x = [xml]$e.ToXml(); $d = @{}
    foreach ($n in $x.Event.EventData.Data) { $d[$n.Name] = $n.'#text' }
    [pscustomobject]@{ PID = [int]$d['ProcessID']; Aplicatie = $d['Application']; PortTinta = [int]$d['DestPort'] }
})
W ''
W ('Conexiuni inregistrate de audit WFP (5156): {0}' -f $wfpRows.Count)
WO ($wfpRows | Group-Object PID, Aplicatie, PortTinta | Select-Object Count, @{ n = 'PID, Aplicatie, Port'; e = { $_.Name } } | Sort-Object Count -Descending)

$total = $seen.Count + $wfpRows.Count
if (-not $TargetIP) { }
elseif ($total -eq 0) {
    F ("In {0} sec nu s-a observat NICIO conexiune catre {1}. Fie incercarile s-au oprit, fie apar doar la anumite actiuni/ore, fie sursa din alerta nu este acest calculator." -f $MonitorSeconds, $TargetIP)
} else {
    $rate = [math]::Round($wfpRows.Count / [math]::Max($MonitorSeconds, 1) * 60, 1)
    if ($wfpRows.Count) { W ("Frecventa: ~{0} conexiuni/minut" -f $rate) }
}

$pids = @(@($seen.Values | ForEach-Object { $_.PID }) + @($wfpRows | ForEach-Object { $_.PID }) | Sort-Object -Unique)
W ''
W 'Detalii procese:'
foreach ($id in $pids) {
    if ($id -eq 4) {
        F 'PID 4 = System (redirectorul SMB din kernel). Conexiunea SMB este facuta in numele unui utilizator: cauza este o unitate mapata / imprimanta / scurtatura / program care deschide \\tinta (vezi sectiunile 2, 4, 6).'
        continue
    }
    $p = Get-CimInstance Win32_Process -Filter "ProcessId=$id"
    if ($p) {
        $o   = Invoke-CimMethod -InputObject $p -MethodName GetOwner
        $par = Get-CimInstance Win32_Process -Filter "ProcessId=$($p.ParentProcessId)"
        W ('  PID {0}: {1}' -f $id, $p.Name)
        W ('     Cale         : {0}' -f $p.ExecutablePath)
        W ('     Linie comanda: {0}' -f $p.CommandLine)
        W ('     Utilizator   : {0}\{1}   Sesiune: {2}   Pornit: {3}' -f $o.Domain, $o.User, $p.SessionId, $p.CreationDate)
        W ('     Parinte      : {0} (PID {1})' -f $par.Name, $p.ParentProcessId)
        F ('PROCESUL care se conecteaza la tinta: {0} (PID {1}, utilizator {2}\{3}) -> {4}' -f $p.Name, $id, $o.Domain, $o.User, $p.ExecutablePath)
    } else {
        W "  PID $id - procesul s-a inchis deja"
    }
}

$allPorts = @(@($seen.Values | ForEach-Object { $_.PortTinta }) + @($wfpRows | ForEach-Object { $_.PortTinta }) | Sort-Object -Unique)
foreach ($pt in $allPorts) {
    switch ($pt) {
        445     { F 'Port 445 = SMB (partajare de fisiere / imprimanta partajata)' }
        139     { F 'Port 139 = NetBIOS/SMB vechi' }
        135     { F 'Port 135 = RPC (WMI, management la distanta, unele programe de inventar/imprimare)' }
        3389    { F 'Port 3389 = RDP (Remote Desktop cu NLA - genereaza LogonType 3 la esec)' }
        5985    { F 'Port 5985 = WinRM / PowerShell Remoting' }
        default { F "Port $pt - verificati ce serviciu asculta pe tinta pe acest port" }
    }
}

# =====================================================================================
H '8. CONCLUZII'
if ($Findings.Count) {
    $i = 0
    foreach ($f in $Findings) { $i++; W ('  {0,2}. {1}' -f $i, $f) }
} else {
    W '  Nu s-a gasit nicio referinta directa la tinta.'
}
W ''
W 'CUM SE ELIMINA (in functie de ce s-a gasit mai sus):'
W '  * Unitate mapata nefolosita     : net use X: /delete   (ca utilizatorul respectiv)'
W '  * Imprimanta de pe tinta        : stergeti imprimanta din Setari > Imprimante sau scriptul Administrare imprimante'
W '  * Resursa e necesara            : salvati credentiale valide ale tintei, ca utilizatorul logat:'
W ("                                   cmdkey /add:{0} /user:{0}\<cont_valid> /pass   (parola se solicita separat)" -f $(if ($TargetName) { $TargetName } else { $TargetIP }))
W '  * Credentiale gresite salvate   : scriptul Conexiuni de retea salvate sau cmdkey /delete:<tinta>'
W '  * Task / serviciu / program     : corectati configurarea (calea \\tinta\...) sau dezactivati-l'
W '  * Acces rapid (Explorer)        : scoateti folderul de pe tinta din Acces rapid'
W ''
W ("Raport salvat: {0}" -f $Report)

Remove-Item -LiteralPath $RunDir -Recurse -Force
Write-Output (Get-Content -LiteralPath $Report -Raw -Encoding UTF8)
exit 0
