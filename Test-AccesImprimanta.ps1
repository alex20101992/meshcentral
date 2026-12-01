<#
.SYNOPSIS
    Verifica daca utilizatorul conectat are acces la un calculator sau server de imprimare.

.DESCRIPTION
    Se ruleaza pe calculatorul utilizatorului, ca SYSTEM sau administrator. Pentru fiecare tinta verifica:
      - rezolvarea numelui si porturile TCP 445 si 135, fara autentificare
      - in sesiunea utilizatorului, fara fereastra: Credential Manager (fara parole), lista resurselor partajate,
        accesul la print$ si accesul la imprimante prin serviciul de imprimare
      - conexiunile SMB active catre tinta si contul folosit
    Nu modifica imprimante, conturi sau credentiale. Sarcina programata si fisierele temporare sunt sterse la final.
    Testul se autentifica la tinta cu datele utilizatorului: daca sunt gresite, pe tinta apar evenimente 4625.
    La prima eroare de autentificare, celelalte teste pentru aceeasi tinta sunt omise.

.PARAMETER Target
    Adresele IP sau numele verificate, separate prin virgula (cel mult 10). Daca lipsesc, sunt solicitate.
.PARAMETER User
    Utilizatorul testat (DOMENIU\nume sau nume), cand sunt conectati mai multi.
.PARAMETER TimeoutSeconds
    Durata maxima a testului in sesiunea utilizatorului (30 - 600, implicit 180).

.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Test-AccesImprimanta.ps1
.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Test-AccesImprimanta.ps1 -Target 192.0.2.10,SERVER01

.NOTES
    Cerinte   : Windows 10 1809 / Server 2019 sau mai nou, Windows PowerShell 5.1, SYSTEM sau administrator.
    Cod iesire: 0 = acces complet; 1 = eroare; 2 = conditii neindeplinite; 3 = probleme de acces.
#>
[CmdletBinding()]
param(
    [string[]]$Target = @(),
    [string]$User = '',
    [ValidateRange(30, 600)]
    [int]$TimeoutSeconds = 180
)

$ErrorActionPreference = 'Stop'
$ProgressPreference    = 'SilentlyContinue'

function Test-Admin {
    (New-Object Security.Principal.WindowsPrincipal ([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Test-IPv4([string]$Text) {
    $ip = $null
    [bool]($Text -match '^\d{1,3}(\.\d{1,3}){3}$' -and [Net.IPAddress]::TryParse($Text, [ref]$ip))
}

function Split-Targets([string[]]$Text) {
    @($Text | ForEach-Object { "$_" -split '[,;\s]+' } | ForEach-Object { $_.Trim().TrimStart('\') } | Where-Object { $_ } | Select-Object -Unique)
}

# numele ajunge in linii de comanda: sunt permise doar litere, cifre, punct, liniuta si _
function Test-TargetName([string]$Text) {
    if ($Text -match '^[\d.]+\z') { return (Test-IPv4 $Text) }
    $Text.Length -le 253 -and $Text -match '^[A-Za-z0-9][A-Za-z0-9._-]*\z'
}

function Resolve-IPv4([string]$Name) {
    try { "$(@([Net.Dns]::GetHostAddresses($Name) | Where-Object { $_.AddressFamily -eq 'InterNetwork' })[0].IPAddressToString)" } catch { '' }
}

function Test-Port([string]$Ip, [int]$Port) {
    $c = New-Object Net.Sockets.TcpClient
    try { $c.ConnectAsync($Ip, $Port).Wait(2000) -and $c.Connected } catch { $false } finally { $c.Close() }
}

# utilizatorii cu desktop activ, inclusiv prin RDP
function Get-DesktopUsers {
    $list = foreach ($p in @(Get-CimInstance Win32_Process -Filter "Name='explorer.exe'")) {
        try {
            $o = Invoke-CimMethod -InputObject $p -MethodName GetOwner
            $s = Invoke-CimMethod -InputObject $p -MethodName GetOwnerSid
            if ($o.User -and $s.Sid) { [pscustomobject]@{ Name = "$($o.Domain)\$($o.User)"; Short = "$($o.User)"; Sid = "$($s.Sid)" } }
        }
        catch { }
    }
    @($list | Sort-Object Sid -Unique)
}

function Select-DesktopUser($List, [string]$Wanted) {
    if ($Wanted) { $List = @($List | Where-Object { $_.Name -eq $Wanted -or $_.Short -eq $Wanted }) }
    if ($List.Count -le 1) { return $List }
    Write-Host 'Sunt conectati mai multi utilizatori:'
    for ($i = 0; $i -lt $List.Count; $i++) { Write-Host ('  {0}. {1}' -f ($i + 1), $List[$i].Name) }
    $ans = ''
    try { $ans = "$(Read-Host 'Numarul utilizatorului testat')".Trim() } catch { }
    if ($ans -match '^\d{1,3}$' -and [int]$ans -ge 1 -and [int]$ans -le $List.Count) { $List[[int]$ans - 1] }
}

# folder accesibil doar SYSTEM si administratorilor; utilizatorii il pot doar parcurge
function New-RunDir([string]$Path) {
    $acl = New-Object Security.AccessControl.DirectorySecurity
    $acl.SetAccessRuleProtection($true, $false)
    foreach ($sid in 'S-1-5-18', 'S-1-5-32-544') {
        $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule((New-Object Security.Principal.SecurityIdentifier $sid), 'FullControl', 'ContainerInherit,ObjectInherit', 'None', 'Allow')))
    }
    $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule((New-Object Security.Principal.SecurityIdentifier 'S-1-5-32-545'), 'ReadAndExecute', 'None', 'None', 'Allow')))
    [void][IO.Directory]::CreateDirectory($Path, $acl)
}

function Grant-File([string]$Path, [string]$Sid, [string]$Rights) {
    & icacls.exe $Path /grant "*${Sid}:($Rights)" /Q | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Permisiunile nu au putut fi acordate: $Path" }
}

# fisierul poate fi scris de utilizator: se citeste limitat si fara caractere de control
function Read-UserLog([string]$Path) {
    $fs = [IO.File]::Open($Path, 'Open', 'Read', 'ReadWrite')
    try {
        $buf = New-Object byte[] 262144
        $n = $fs.Read($buf, 0, $buf.Length)
        $t = [Text.Encoding]::UTF8.GetString($buf, 0, $n)
    }
    finally { $fs.Close() }
    @($t -split "`r?`n" | ForEach-Object { $_ -replace '[\x00-\x1f\x7f-\x9f]', ' ' })
}

# rezumat pe tinta: OK = toate testele reusite, PARTIAL = o parte, ESUAT = niciunul
function Get-Summary([string[]]$Lines, [string[]]$Names) {
    foreach ($n in $Names) {
        $ok = 0; $bad = 0; $in = $false
        foreach ($l in $Lines) {
            if ($l -match '^=== (\S+) ===$') { $in = ($Matches[1] -eq $n); continue }
            if (-not $in) { continue }
            if ($l -like '`[OK`]*') { $ok++ } elseif ($l -like '`[EROARE`]*') { $bad++ }
        }
        $state = if ($ok -eq 3 -and $bad -eq 0) { 'OK' } elseif ($ok -gt 0) { 'PARTIAL' } else { 'ESUAT' }
        [pscustomobject]@{ Target = $n; State = $state }
    }
}

# testul executat in sesiunea utilizatorului
$UserScript = @'
param([string]$Targets, [string]$Log)
$ErrorActionPreference = 'SilentlyContinue'
$ProgressPreference = 'SilentlyContinue'
$utf = New-Object Text.UTF8Encoding $false
function A([string]$t = '') { [IO.File]::AppendAllText($Log, $t + "`r`n", $utf) }
$text = @{
    2 = 'Resursa nu a fost gasita'; 3 = 'Calea nu a fost gasita'; 5 = 'Acces refuzat: cont acceptat, dar fara drepturi'
    53 = 'Calea de retea nu a fost gasita: nume, port sau firewall'; 64 = 'Conexiunea de retea a fost intrerupta'
    67 = 'Resursa partajata nu exista'; 86 = 'Parola incorecta'; 1219 = 'Exista deja o conexiune cu alt cont catre acelasi server'
    1272 = 'Accesul de tip Guest este blocat de politica'; 1311 = 'Niciun server de autentificare disponibil'
    1326 = 'Utilizator necunoscut sau parola gresita'; 1327 = 'Restrictie de cont, de exemplu parola necompletata'
    1328 = 'Conectare in afara orelor permise'; 1330 = 'Parola a expirat'; 1331 = 'Cont dezactivat'; 1385 = 'Tipul de conectare nu este permis contului'
    1396 = 'Numele contului tinta este incorect'; 1722 = 'Serviciul RPC nu este disponibil'; 1792 = 'Serviciul de autentificare nu este pornit'
    1907 = 'Parola trebuie schimbata'; 1909 = 'Cont blocat'
}
$stop = 86, 1311, 1326, 1327, 1328, 1330, 1331, 1385, 1396, 1907, 1909
function Code-Text([long]$c, [string]$alt) { if ($text[[int]$c]) { "cod $c - $($text[[int]$c])" } else { "cod $c - $alt" } }

A ('Testat ca: ' + [Security.Principal.WindowsIdentity]::GetCurrent().Name)
$list = @($Targets -split ',')
$rx = @($list | ForEach-Object { '(?<![\w.-])' + [regex]::Escape($_) + '(?![\w-]|\.\d)' }) -join '|'
A ''
A '--- Credential Manager, intrari pentru tinta ---'
$hits = @(((cmdkey.exe /list 2>&1 | Out-String) -split '(?:\r?\n[ \t]*){2,}') | Where-Object { $_ -match $rx })
if ($hits.Count) { foreach ($b in $hits) { foreach ($l in ($b -split '\r?\n')) { if ($l.Trim()) { A ('  ' + $l.Trim()) } } } } else { A '  (nicio intrare)' }

foreach ($h in $list) {
    A ''
    A "=== $h ==="
    # 1. resursele partajate; codul este primul numar din mesaj, indiferent de limba Windows
    $out = (& cmd.exe /d /c "net.exe view \\$h 2>&1" | Out-String)
    $code = 0
    if ($LASTEXITCODE -eq 0) {
        A '[OK] Lista resurselor partajate'
        foreach ($l in @($out -split '\r?\n' | Where-Object { $_.Trim() } | Select-Object -First 15)) { A ('       ' + $l) }
    }
    else {
        if ($out.Replace($h, '') -match '(?<!\d)(\d{1,5})(?!\d)') { $code = [int]$Matches[1] }
        A ('[EROARE] Lista resurselor partajate: ' + (Code-Text $code ($out.Trim() -split '\r?\n')[0]))
    }
    if ($stop -contains $code) { A '[OMIS] Celelalte teste, pentru a evita blocarea contului.'; continue }

    # 2. print$
    $share = "\\$h\print" + '$'
    try { $null = [IO.Directory]::GetFileSystemEntries($share); A "[OK] Acces la $share" }
    catch {
        $x = $_.Exception.GetBaseException()
        $code = $x.HResult -band 0xFFFF
        A ("[EROARE] Acces la ${share}: " + (Code-Text $code $x.Message))
    }
    if ($stop -contains $code) { A '[OMIS] Testul imprimantelor, pentru a evita blocarea contului.'; continue }

    # 3. serviciul de imprimare
    try {
        $p = @(Get-Printer -ComputerName $h -ErrorAction Stop)
        A "[OK] Serviciul de imprimare: $($p.Count) imprimante"
        foreach ($n in $p) { A ('       ' + $n.Name) }
    }
    catch { A ('[EROARE] Serviciul de imprimare: ' + ($_.Exception.Message.Trim() -replace '\s+', ' ')) }
}
A 'SFARSIT_TEST'
'@

function Invoke-AsUser($Who, [string[]]$Names) {
    $run = Join-Path $env:ProgramData ('TestAcces_' + [guid]::NewGuid().ToString('N'))
    $tn  = 'TestAcces_' + [guid]::NewGuid().ToString('N')
    $registered = $false
    try {
        # scriptul rulat in sesiunea utilizatorului nu poate fi inlocuit de acesta
        New-RunDir $run
        $ps = Join-Path $run 'test.ps1'; $log = Join-Path $run 'rezultat.txt'
        [IO.File]::WriteAllText($ps, $UserScript, (New-Object Text.UTF8Encoding $true))
        [IO.File]::WriteAllText($log, '')
        Grant-File $ps $Who.Sid 'R'
        Grant-File $log $Who.Sid 'R,W'

        $arg = '--headless "{0}\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "{1}" -Targets "{2}" -Log "{3}"' -f $env:windir, $ps, ($Names -join ','), $log
        $act = New-ScheduledTaskAction -Execute "$env:windir\System32\conhost.exe" -Argument $arg
        $pri = New-ScheduledTaskPrincipal -UserId $Who.Name -LogonType Interactive -RunLevel Limited
        $set = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Seconds ($TimeoutSeconds + 30))
        Register-ScheduledTask -TaskName $tn -Action $act -Principal $pri -Settings $set | Out-Null
        $registered = $true
        Start-ScheduledTask -TaskName $tn

        $sw = [Diagnostics.Stopwatch]::StartNew()
        $lines = @()
        while ($sw.Elapsed.TotalSeconds -lt $TimeoutSeconds) {
            Start-Sleep -Seconds 2
            $lines = @(Read-UserLog $log)
            if ($lines -contains 'SFARSIT_TEST') { break }
            # sarcina nu a pornit
            if ($sw.Elapsed.TotalSeconds -gt 30 -and -not ($lines -join '') -and "$((Get-ScheduledTask -TaskName $tn).State)" -ne 'Running') { break }
        }
        $lines
    }
    finally {
        if ($registered) {
            try { Stop-ScheduledTask -TaskName $tn } catch { }
            try { Unregister-ScheduledTask -TaskName $tn -Confirm:$false } catch { Write-Host "[ATENTIE] Sarcina $tn nu a putut fi stearsa." -ForegroundColor Yellow }
        }
        # folder propriu, cu nume aleatoriu
        Remove-Item -LiteralPath $run -Recurse -Force -ErrorAction SilentlyContinue
    }
}

$code = 1
try {
    if (-not (Test-Admin)) { Write-Host '[EROARE] Sunt necesare drepturi de administrator sau SYSTEM.' -ForegroundColor Red; exit 2 }
    if ([Environment]::OSVersion.Version.Build -lt 17763) { Write-Host '[EROARE] Este necesar Windows 10 1809 / Server 2019 sau mai nou.' -ForegroundColor Red; exit 2 }

    $names = @(Split-Targets $Target)
    if (-not $names.Count) {
        $ans = ''
        try { $ans = "$(Read-Host 'Adresa IP sau numele calculatorului cu imprimanta (mai multe: separate prin virgula)')" } catch { }
        $names = @(Split-Targets $ans)
    }
    if (-not $names.Count) { Write-Host '[EROARE] Tinta nu a fost indicata.' -ForegroundColor Red; exit 2 }
    if ($names.Count -gt 10) { Write-Host '[EROARE] Sunt permise cel mult 10 tinte.' -ForegroundColor Red; exit 2 }
    foreach ($n in $names) { if (-not (Test-TargetName $n)) { Write-Host "[EROARE] Tinta nu este valida: $n" -ForegroundColor Red; exit 2 } }

    Write-Host "Test acces imprimanta: $env:COMPUTERNAME, $(Get-Date -Format 'dd.MM.yyyy HH:mm:ss')" -ForegroundColor Cyan
    Write-Host ''
    Write-Host '--- Nume si porturi, fara autentificare ---'
    $reach = @()
    foreach ($n in $names) {
        $ip = if (Test-IPv4 $n) { $n } else { Resolve-IPv4 $n }
        if (-not $ip) { Write-Host "[EROARE] ${n}: numele nu se rezolva"; continue }
        $open = @{}
        foreach ($port in 445, 135) {
            $open[$port] = [bool](Test-Port $ip $port)
            Write-Host ('{0} {1} ({2}), port {3}: {4}' -f $(if ($open[$port]) { '[OK]' } else { '[EROARE]' }), $n, $ip, $port, $(if ($open[$port]) { 'deschis' } else { 'inchis sau filtrat' }))
        }
        if ($open[445] -or $open[135]) { $reach += $n }
    }
    Write-Host ''

    $lines = @()
    if ($reach.Count) {
        $found = @(Get-DesktopUsers)
        $who = @(Select-DesktopUser $found $User)[0]
        if (-not $who) { Write-Host '[EROARE] Utilizatorul nu este conectat sau nu a fost selectat. Testul de acces nu a fost efectuat.' -ForegroundColor Red; exit 2 }
        Write-Host "Test in sesiunea utilizatorului $($who.Name), fara fereastra. Asteptati..." -ForegroundColor Cyan
        $lines = @(Invoke-AsUser $who $reach)
        $lines | Where-Object { $_ -ne 'SFARSIT_TEST' } | ForEach-Object { Write-Host $_ }
        if ($lines -notcontains 'SFARSIT_TEST') { throw 'testul nu s-a incheiat in sesiunea utilizatorului; rezultatele sunt incomplete.' }

        Write-Host '--- Conexiuni SMB active catre tinta ---'
        $smb = @(Get-SmbConnection -ErrorAction SilentlyContinue | Where-Object { $names -contains $_.ServerName })
        if ($smb.Count) { Write-Host (($smb | Format-Table ServerName, ShareName, UserName, Credential, Dialect -AutoSize | Out-String -Width 200).TrimEnd()) } else { Write-Host '  (niciuna)' }
        Write-Host ''
    }

    Write-Host '--- Concluzii ---'
    $sum = @(Get-Summary $lines $names)
    foreach ($s in $sum) {
        $t = switch ($s.State) { 'OK' { 'acces complet' } 'PARTIAL' { 'acces partial; consultati erorile de mai sus' } default { if ($reach -contains $s.Target) { 'fara acces' } else { 'tinta nu raspunde' } } }
        Write-Host ('[{0}] {1}: {2}' -f $s.State, $s.Target, $t) -ForegroundColor $(if ($s.State -eq 'OK') { 'Green' } else { 'Yellow' })
    }
    $code = if (@($sum | Where-Object { $_.State -ne 'OK' }).Count) { 3 } else { 0 }
}
catch { Write-Host "[EROARE] $($_.Exception.Message)" -ForegroundColor Red; $code = 1 }
exit $code
