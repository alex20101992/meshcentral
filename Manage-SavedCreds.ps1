<#
.SYNOPSIS
    Inventariaza, verifica si elimina conexiunile de retea salvate in Windows.

.DESCRIPTION
    Afiseaza elementele pe care sistemul le poate folosi pentru conectarea in retea: credentiale
    salvate, unitati mapate, sesiuni SMB, imprimante de retea, Acces rapid, locatii de retea si
    comenzi rapide de pe Desktop. Verifica fiecare element si permite eliminarea celor selectate.

    - Rulat ca SYSTEM (MeshCentral): citeste si modifica datele fiecarui utilizator conectat, printr-o
      sarcina programata temporara, rulata fara fereastra in sesiunea acestuia si stearsa la final.
    - Parolele NU sunt citite si NU sunt afisate.
    - Verificarea incearca o conectare la fiecare server. O parola gresita poate genera evenimentul 4625
      si poate contribui la blocarea contului. Utilizati -NoCheck pentru listare fara verificare.
    - Elementele legate de serverele din -Targets sunt marcate cu *.

    Selectie: 1,3,5-7 = elementele indicate | t = toate marcate cu * | e = toate cu probleme
              a = toate | Enter = iesire

.PARAMETER Targets
    Adrese IP sau nume de servere urmarite, separate prin virgula.
.PARAMETER OnlyTarget
    Afiseaza doar elementele legate de serverele din -Targets.
.PARAMETER NoCheck
    Listeaza fara incercari de conectare.
.PARAMETER ListOnly
    Afiseaza lista si se opreste, fara modificari.
.PARAMETER Select
    Selectie automata (de exemplu: e, t, 1,3). ATENTIE: elimina FARA confirmare.
.PARAMETER ForceSmbReset
    Reporneste serviciul Workstation, fara confirmare, daca unele sesiuni SMB nu se pot inchide.
.PARAMETER WorkDir
    Folderul jurnalului de executie.

.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Manage-SavedCreds.ps1 -ListOnly -NoCheck
.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Manage-SavedCreds.ps1 -Targets SERVER01,192.0.2.10
.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Manage-SavedCreds.ps1 -Select e

.NOTES
    Cerinte  : Windows 8.1 / Server 2012 R2 sau mai nou; Windows PowerShell 4.0 - 5.1.
    Drepturi : SYSTEM pentru toti utilizatorii conectati; altfel, doar utilizatorul curent.
    Jurnal   : <WorkDir>\credentiale_<PC>_<data>.log
#>
[CmdletBinding()]
param(
    [string[]]$Targets = @(),
    [switch]  $OnlyTarget,
    [switch]  $NoCheck,
    [switch]  $ListOnly,
    [string]  $Select,
    [switch]  $ForceSmbReset,
    [string]  $WorkDir = 'C:\Users\Public\Detectie_NTLM'
)
$ErrorActionPreference = 'Continue'
# prin "powershell -File", lista "a,b" ajunge ca un singur text
$Targets = @($Targets | ForEach-Object { "$_" -split '[,;\s]+' } | Where-Object { $_ })
if ($OnlyTarget -and -not $Targets.Count) { Write-Host '[EROARE] Parametrul -OnlyTarget necesita -Targets.' -ForegroundColor Red; exit 1 }

if (-not (Test-Path -LiteralPath $WorkDir)) { New-Item -ItemType Directory -Path $WorkDir -Force | Out-Null }
$Stamp   = Get-Date -Format 'yyyyMMdd_HHmmss'
$LogFile = Join-Path $WorkDir "credentiale_$($env:COMPUTERNAME)_$Stamp.log"
try { Start-Transcript -LiteralPath $LogFile -Append | Out-Null } catch {}

$CurId    = [Security.Principal.WindowsIdentity]::GetCurrent()
$IsSystem = ($CurId.User.Value -eq 'S-1-5-18')
$CheckArg = '1'; if ($NoCheck) { $CheckArg = '0' }

$parts = foreach ($n in $Targets) {
    if ($n -match '^\d{1,3}(\.\d{1,3}){3}$') { '(?<![\d.])' + [regex]::Escape($n) + '(?!\d)' }
    else { '(?<![\w-])' + [regex]::Escape($n) + '(?![\w-])' }
}
$Rx = @($parts) -join '|'

# Fisierele temporare (inclusiv codul rulat in sesiunile utilizatorilor) stau intr-un folder cu nume aleator,
# in care utilizatorii obisnuiti nu pot scrie; altfel, codul ar putea fi inlocuit inainte de executie.
function New-RunDir {
    $acl = New-Object Security.AccessControl.DirectorySecurity
    $acl.SetAccessRuleProtection($true, $false)
    foreach ($sid in @('S-1-5-18', 'S-1-5-32-544', $CurId.User.Value)) {
        $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule((New-Object Security.Principal.SecurityIdentifier $sid), 'FullControl', 'ContainerInherit,ObjectInherit', 'None', 'Allow')))
    }
    # utilizatorii: doar parcurgerea folderului; drepturile pe fisiere se acorda individual
    $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule((New-Object Security.Principal.SecurityIdentifier 'S-1-5-32-545'), 'ReadAndExecute', 'None', 'None', 'Allow')))
    $d = Join-Path $env:ProgramData ('SavedCreds_' + [guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($d, $acl)
    $d
}
try { $RunDir = New-RunDir }
catch {
    Write-Host "[EROARE] Folderul temporar securizat nu a putut fi creat: $($_.Exception.Message)" -ForegroundColor Red
    try { Stop-Transcript | Out-Null } catch {}
    exit 1
}

# =============================================================================================
#  Helper: ruleaza in contextul fiecarui utilizator (List / Delete), comunica prin fisiere JSON
# =============================================================================================
$Helper = @'
param([string]$Mode, [string]$OutFile, [string]$InFile, [string]$Check = '1', [string]$Sessions = '1')
$ErrorActionPreference = 'Continue'

if (-not ('NtlmCredTool' -as [type])) {
Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
public class NtlmCredItem {
    public string Target { get; set; }
    public uint Type { get; set; }
    public string User { get; set; }
    public uint Persist { get; set; }
    public DateTime LastWritten { get; set; }
}
public static class NtlmCredTool {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct CREDENTIAL {
        public uint Flags; public uint Type; public string TargetName; public string Comment;
        public System.Runtime.InteropServices.ComTypes.FILETIME LastWritten;
        public uint CredentialBlobSize; public IntPtr CredentialBlob; public uint Persist;
        public uint AttributeCount; public IntPtr Attributes; public string TargetAlias; public string UserName;
    }
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool CredEnumerate(string filter, uint flags, out uint count, out IntPtr creds);
    [DllImport("advapi32.dll")]
    static extern void CredFree(IntPtr buffer);
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool CredDelete(string target, uint type, uint flags);

    public static List<NtlmCredItem> List() {
        var res = new List<NtlmCredItem>();
        uint n; IntPtr p;
        if (!CredEnumerate(null, 1, out n, out p)) return res;
        try {
            for (int i = 0; i < n; i++) {
                IntPtr cp = Marshal.ReadIntPtr(p, i * IntPtr.Size);
                CREDENTIAL c = (CREDENTIAL)Marshal.PtrToStructure(cp, typeof(CREDENTIAL));
                long ft = ((long)c.LastWritten.dwHighDateTime << 32) | (uint)c.LastWritten.dwLowDateTime;
                res.Add(new NtlmCredItem { Target = c.TargetName, Type = c.Type, User = c.UserName,
                                           Persist = c.Persist, LastWritten = DateTime.FromFileTime(ft) });
            }
        } finally { CredFree(p); }
        return res;
    }
    public static int Delete(string target, uint type) {
        return CredDelete(target, type, 0) ? 0 : Marshal.GetLastWin32Error();
    }
}
"@
}

function Read-JsonArray([string]$Text) {
    if (-not $Text -or -not $Text.Trim()) { return @() }
    $x = ConvertFrom-Json $Text
    @($x | ForEach-Object { $_ })
}
function ConvertTo-JsonArray($Items) {
    $parts = @(foreach ($o in $Items) {
        if ($null -eq $o) { continue }
        $h = [ordered]@{}
        foreach ($pp in $o.PSObject.Properties) {
            $v = $pp.Value
            if ($null -eq $v -or $v -is [bool] -or $v -is [int]) { $h[$pp.Name] = $v } else { $h[$pp.Name] = [string]$v }
        }
        ConvertTo-Json -InputObject $h -Compress
    })
    '[' + ($parts -join ',') + ']'
}

$me       = "$env:USERDOMAIN\$env:USERNAME"
$isSys    = ([Security.Principal.WindowsIdentity]::GetCurrent().User.Value -eq 'S-1-5-18')
if ($isSys) { $me = 'SYSTEM' }
$res      = New-Object System.Collections.Generic.List[object]
$PortC    = @{}
$UncC     = @{}

function New-Entry([hashtable]$h) {
    $b = [ordered]@{ Owner = $me; Kind = ''; Target = ''; CredType = 0; User = ''; Info = ''; Status = ''
                     LocalPath = ''; RemotePath = ''; Server = ''; Share = ''; PrinterName = ''; FilePath = '' }
    foreach ($k in $h.Keys) { $b[$k] = $h[$k] }
    [pscustomobject]$b
}

function Get-ErrText([int]$code) {
    switch ($code) {
        2    { 'Cale inexistenta' }                 3    { 'Cale inexistenta' }
        5    { 'Acces refuzat' }                    53   { 'Server indisponibil in retea' }
        64   { 'Conexiune intrerupta' }             67   { 'Folder partajat inexistent' }
        86   { 'Parola incorecta' }                 1219 { 'Conflict: deja conectat cu alt utilizator' }
        1326 { 'Login sau parola incorecte' }         1327 { 'Restrictie de cont' }
        1330 { 'Parola expirata' }                  1331 { 'Cont dezactivat' }
        1223 { 'Login sau parola respinse' }
        1909 { 'Cont blocat' }                      1311 { 'Server de autentificare indisponibil' }
        2250 { 'Conexiunea nu apartine acestei sesiuni' } 1203 { 'Retea sau server indisponibil' }
        default { "Eroare $code" }
    }
}

function Invoke-Net([string[]]$NetArgs) {
    $lines = @(& net.exe @NetArgs 2>&1 | ForEach-Object { "$_".Trim() } |
               Where-Object { $_ -and $_ -notmatch 'RemoteException' })
    $code = $LASTEXITCODE
    $txt  = $lines -join ' '
    if ($code -ne 0 -and $txt -match 'HELPMSG\s+(\d+)') { $txt = "$(Get-ErrText ([int]$Matches[1])) ($($Matches[1]))" }
    @{ Code = $code; Text = $txt }
}

function Test-Port([string]$H, [int]$P) {
    $k = "$H|$P"
    if ($PortC.ContainsKey($k)) { return $PortC[$k] }
    $ok = $false
    try {
        $c = New-Object Net.Sockets.TcpClient
        $ar = $c.BeginConnect($H, $P, $null, $null)
        if ($ar.AsyncWaitHandle.WaitOne(1500) -and $c.Connected) { $ok = $true }
        $c.Close()
    } catch {}
    $PortC[$k] = $ok
    $ok
}

function Get-HostState([string]$H, [int]$Port = 445) {
    try { [void][Net.Dns]::GetHostAddresses($H) } catch { return 'Nume de server nerezolvat' }
    if (-not (Test-Port $H $Port)) { return "Server inaccesibil (port $Port)" }
    return ''
}

function Test-Unc([string]$Path) {
    if ($Check -ne '1') { return '' }
    if ("$Path" -notmatch '^\\\\([^\\]+)\\([^\\]+)') { return '' }
    $srv = $Matches[1]
    $root = "\\$($Matches[1])\$($Matches[2])"
    if ($UncC.ContainsKey($root)) { return $UncC[$root] }
    $st = Get-HostState $srv
    if (-not $st) {
        try {
            $e = [IO.Directory]::EnumerateFileSystemEntries($root).GetEnumerator()
            [void]$e.MoveNext()
            $st = 'OK'
        } catch {
            $ex = $_.Exception
            while ($ex.InnerException) { $ex = $ex.InnerException }
            if ($ex -is [UnauthorizedAccessException]) { $st = 'Acces refuzat (cont/drepturi)' }
            elseif ($ex -is [IO.DirectoryNotFoundException]) { $st = 'Folder partajat inexistent' }
            else { $st = Get-ErrText ($ex.HResult -band 0xFFFF) }
        }
    }
    $UncC[$root] = $st
    $st
}

function Test-Cred($c) {
    if ($Check -ne '1') { return '' }
    $t = "$($c.Target)"
    if ($t -match '^TERMSRV/(.+)$') {
        $st = Get-HostState $Matches[1] 3389
        if ($st) { return $st } else { return 'Server RDP accesibil (neverificat)' }
    }
    if ($c.Type -ne 2 -or $t -notmatch '^[A-Za-z0-9._-]+$') { return '' }
    $st = Get-HostState $t
    if ($st) { return $st }
    $ipc = "\\$t\IPC`$"
    $had = @(net use 2>$null) -match [regex]::Escape($ipc)
    $out = cmd /c "net use $ipc <nul 2>&1"
    if ($LASTEXITCODE -eq 0) {
        if (-not $had) { $null = net use $ipc /delete /y 2>&1 }
        return 'OK (autentificare reusita)'
    }
    # numele/adresa serverului se scoate din mesaj, ca cifrele sale sa nu fie luate drept cod de eroare
    $txt = ($out | Out-String) -replace [regex]::Escape($t), ''
    if ($txt -match '(\d{1,5})') { return (Get-ErrText ([int]$Matches[1])) }
    return 'Eroare la verificare'
}

function Get-PersistName([int]$p) { switch ($p) { 1 { 'sesiune' } 2 { 'local' } 3 { 'roaming' } default { '' } } }

if ($Mode -eq 'List') {
    # 1. Credential Manager
    foreach ($c in [NtlmCredTool]::List()) {
        $res.Add((New-Entry @{ Kind = 'Credential'; Target = "$($c.Target)"; CredType = [int]$c.Type; User = "$($c.User)"
            Info = "$(Get-PersistName ([int]$c.Persist)) $($c.LastWritten.ToString('yyyy-MM-dd'))"; Status = (Test-Cred $c) }))
    }

    # 2. Unitati mapate (sesiune + persistente din registru, cu utilizatorul salvat)
    $reg = @{}
    if (Test-Path 'HKCU:\Network') {
        Get-ChildItem 'HKCU:\Network' -ErrorAction SilentlyContinue | ForEach-Object {
            $reg[$_.PSChildName.ToUpper()] = Get-ItemProperty -LiteralPath $_.PSPath
        }
    }
    $seen = @{}
    foreach ($m in @(Get-SmbMapping -ErrorAction SilentlyContinue)) {
        $l = "$($m.LocalPath)"; $letter = $l.TrimEnd(':').ToUpper(); $u = ''
        if ($letter -and $reg.ContainsKey($letter)) { $u = "$($reg[$letter].UserName)"; $seen[$letter] = $true }
        $res.Add((New-Entry @{ Kind = 'SmbMapping'; Target = "$($m.RemotePath)"; User = $u; Info = "$l $($m.Status)"
            Status = (Test-Unc "$($m.RemotePath)"); LocalPath = $l; RemotePath = "$($m.RemotePath)" }))
    }
    foreach ($letter in @($reg.Keys)) {
        if ($seen.ContainsKey($letter)) { continue }
        $p = $reg[$letter]
        $res.Add((New-Entry @{ Kind = 'DriveRegistry'; Target = "$($p.RemotePath)"; User = "$($p.UserName)"; Info = "${letter}: nereconectat"
            Status = (Test-Unc "$($p.RemotePath)"); LocalPath = "${letter}:"; RemotePath = "$($p.RemotePath)" }))
    }

    # 3. Sesiuni SMB deschise
    if ($Sessions -eq '1') {
        foreach ($s in @(Get-SmbConnection -ErrorAction SilentlyContinue)) {
            $own = "$($s.UserName)"; if (-not $own) { $own = $me }
            $res.Add((New-Entry @{ Owner = $own; Kind = 'SmbSession'; Target = "\\$($s.ServerName)\$($s.ShareName)"; User = "$($s.Credential)"
                Info = "fisiere deschise: $($s.NumOpens)"; Status = 'Conectat'; Server = "$($s.ServerName)"; Share = "$($s.ShareName)" }))
        }
    }

    # 4. Imprimante de retea (conexiuni \\server\imprimanta)
    foreach ($p in @(Get-Printer -ErrorAction SilentlyContinue | Where-Object { "$($_.Type)" -eq 'Connection' -or $_.Name -like '\\*' })) {
        $srv = "$($p.ComputerName)"
        if (-not $srv -and $p.Name -match '^\\\\([^\\]+)') { $srv = $Matches[1] }
        $st = ''
        if ($Check -eq '1' -and $srv) {
            $st = Get-HostState $srv
            if (-not $st) { $st = "Server accesibil; stare: $($p.PrinterStatus)" }
        }
        $res.Add((New-Entry @{ Kind = 'Printer'; Target = "$($p.Name)"; Info = "port $($p.PortName)"; Status = $st
            PrinterName = "$($p.Name)"; Server = $srv }))
    }

    if (-not $isSys) {
        $wsh = New-Object -ComObject WScript.Shell

        # 5. Acces rapid (Quick Access) - foldere de retea fixate / frecvente
        try {
            $sh = New-Object -ComObject Shell.Application
            $qa = $sh.Namespace('shell:::{679f85cb-0220-4080-b29b-5540cc05aab6}')
            if ($qa) {
                foreach ($i in $qa.Items()) {
                    $pth = "$($i.Path)"
                    if ($pth -like '\\*') {
                        $res.Add((New-Entry @{ Kind = 'QuickAccess'; Target = $pth; Info = "$($i.Name)"; Status = (Test-Unc $pth); FilePath = $pth }))
                    }
                }
            }
        } catch {}

        # 6. Locatii de retea (Acest PC)
        $nsDir = Join-Path $env:APPDATA 'Microsoft\Windows\Network Shortcuts'
        foreach ($d in @(Get-ChildItem -LiteralPath $nsDir -Force -ErrorAction SilentlyContinue)) {
            $tgt = ''
            $lnk = Join-Path $d.FullName 'target.lnk'
            try {
                if (Test-Path -LiteralPath $lnk) { $tgt = $wsh.CreateShortcut($lnk).TargetPath }
                elseif ($d.Extension -eq '.lnk') { $tgt = $wsh.CreateShortcut($d.FullName).TargetPath }
            } catch {}
            if (-not $tgt) { $tgt = $d.Name }
            $res.Add((New-Entry @{ Kind = 'NetShortcut'; Target = $tgt; Info = $d.Name; Status = (Test-Unc $tgt); FilePath = $d.FullName }))
        }

        # 7. Comenzi rapide de pe Desktop catre retea
        $desk = [Environment]::GetFolderPath('Desktop')
        foreach ($f in @(Get-ChildItem -LiteralPath $desk -Force -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -in '.lnk', '.url' })) {
            $tgt = ''
            if ($f.Extension -eq '.lnk') { try { $tgt = $wsh.CreateShortcut($f.FullName).TargetPath } catch {} }
            else {
                $u = Select-String -LiteralPath $f.FullName -Pattern '^URL=(.+)$' -ErrorAction SilentlyContinue | Select-Object -First 1
                if ($u) { $tgt = ($u.Matches[0].Groups[1].Value -replace '^file:(//)?', '') -replace '/', '\' }
            }
            if ($tgt -like '\\*') {
                $res.Add((New-Entry @{ Kind = 'Shortcut'; Target = $tgt; Info = $f.Name; Status = (Test-Unc $tgt); FilePath = $f.FullName }))
            }
        }
    }
}
elseif ($Mode -eq 'Delete') {
    $in = Read-JsonArray (Get-Content -LiteralPath $InFile -Raw -Encoding UTF8)
    foreach ($it in $in) {
        $ok = $false; $msg = ''
        try {
            switch ($it.Kind) {
                'Credential' {
                    $err = [NtlmCredTool]::Delete([string]$it.Target, [uint32]$it.CredType)
                    $ok = ($err -eq 0); if (-not $ok) { $msg = "eroare Win32 $err" }
                }
                { $_ -in 'SmbMapping', 'DriveRegistry' } {
                    $tgt = $it.LocalPath; if (-not $tgt) { $tgt = $it.RemotePath }
                    try {
                        if ($it.LocalPath) { Remove-SmbMapping -LocalPath $it.LocalPath -Force -UpdateProfile -ErrorAction Stop }
                        else { Remove-SmbMapping -RemotePath $it.RemotePath -Force -UpdateProfile -ErrorAction Stop }
                    } catch { $null = net use $tgt /delete /y 2>&1 }
                    if ($it.LocalPath) {
                        $rk = 'HKCU:\Network\' + $it.LocalPath.TrimEnd(':')
                        if (Test-Path -LiteralPath $rk) { Remove-Item -LiteralPath $rk -Recurse -Force -ErrorAction SilentlyContinue }
                        $ok = -not (Test-Path -LiteralPath $rk)
                        if ($ok -and (Get-SmbMapping -LocalPath $it.LocalPath -ErrorAction SilentlyContinue)) { $ok = $false; $msg = 'maparea exista in continuare' }
                    } else { $ok = $true }
                }
                'SmbSession' {
                    $r = Invoke-Net @('use', "\\$($it.Server)\$($it.Share)", '/delete', '/y')
                    $ok = ($r.Code -eq 0); if (-not $ok) { $msg = $r.Text }
                }
                'Printer' {
                    try { Remove-Printer -Name $it.PrinterName -ErrorAction Stop; $ok = $true }
                    catch {
                        $msg = $_.Exception.Message
                        Start-Process rundll32.exe -ArgumentList "printui.dll,PrintUIEntry /dn /q /n `"$($it.PrinterName)`"" -WindowStyle Hidden -Wait
                        Start-Sleep -Seconds 2
                        $ok = -not (Get-Printer -Name $it.PrinterName -ErrorAction SilentlyContinue)
                    }
                }
                'QuickAccess' {
                    $sh = New-Object -ComObject Shell.Application
                    $qa = $sh.Namespace('shell:::{679f85cb-0220-4080-b29b-5540cc05aab6}')
                    foreach ($i in $qa.Items()) {
                        if ("$($i.Path)" -eq $it.FilePath) { $i.InvokeVerb('unpinfromhome'); $i.InvokeVerb('removefromhome') }
                    }
                    Start-Sleep -Seconds 1
                    $ok = $true
                    foreach ($i in $sh.Namespace('shell:::{679f85cb-0220-4080-b29b-5540cc05aab6}').Items()) {
                        if ("$($i.Path)" -eq $it.FilePath) { $ok = $false; $msg = 'elementul apare in continuare in Acces rapid' }
                    }
                }
                { $_ -in 'NetShortcut', 'Shortcut' } {
                    Remove-Item -LiteralPath $it.FilePath -Recurse -Force -ErrorAction Stop
                    $ok = -not (Test-Path -LiteralPath $it.FilePath)
                }
            }
        } catch { $ok = $false; $msg = $_.Exception.Message }
        $res.Add([pscustomobject]@{ Owner = $me; Kind = $it.Kind; Target = $it.Target; Ok = $ok; Msg = $msg })
    }
}
ConvertTo-JsonArray $res | Set-Content -LiteralPath $OutFile -Encoding UTF8
'@

$HelperFile = Join-Path $RunDir "credman_helper_$Stamp.ps1"
Set-Content -LiteralPath $HelperFile -Value $Helper -Encoding UTF8
$script:Seq = 0

function Read-JsonArray([string]$Text) {
    if (-not $Text -or -not $Text.Trim()) { return @() }
    $x = ConvertFrom-Json $Text
    @($x | ForEach-Object { $_ })
}

function ConvertTo-JsonArray($Items) {
    $parts = @(foreach ($o in $Items) {
        if ($null -eq $o) { continue }
        $h = [ordered]@{}
        foreach ($pp in $o.PSObject.Properties) {
            $v = $pp.Value
            if ($null -eq $v -or $v -is [bool] -or $v -is [int]) { $h[$pp.Name] = $v } else { $h[$pp.Name] = [string]$v }
        }
        ConvertTo-Json -InputObject $h -Compress
    })
    '[' + ($parts -join ',') + ']'
}

function Invoke-Helper {
    param([string]$Mode, [string]$RunAs, [string]$InFile = '', [string]$Sessions = '1', [switch]$Elevated)
    $script:Seq++
    $out = Join-Path $RunDir "cm_out_$($Stamp)_$($script:Seq).json"
    [IO.File]::WriteAllText($out, '')
    if (-not $RunAs) {
        & ([scriptblock]::Create($Helper)) -Mode $Mode -OutFile $out -InFile $InFile -Check $CheckArg -Sessions $Sessions
    } else {
        icacls $out /grant "${RunAs}:(M)" | Out-Null
        icacls $HelperFile /grant "${RunAs}:(R)" | Out-Null
        if ($InFile) { icacls $InFile /grant "${RunAs}:(R)" | Out-Null }
        $tn  = "CredManNtlm_$($Stamp)_$($script:Seq)"
        # PowerShell este pornit prin wscript.exe (fara consola) cu fereastra ascunsa (0):
        # utilizatorul nu vede nicio fereastra, nici macar pentru o fractiune de secunda.
        $psCmd = "powershell.exe -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$HelperFile`" -Mode $Mode -OutFile `"$out`" -Check $CheckArg -Sessions $Sessions"
        if ($InFile) { $psCmd += " -InFile `"$InFile`"" }
        $vbsFile = Join-Path $RunDir "cm_run_$($Stamp)_$($script:Seq).vbs"
        $vbs = 'CreateObject("WScript.Shell").Run "' + ($psCmd -replace '"', '""') + '", 0, True'
        Set-Content -LiteralPath $vbsFile -Value $vbs -Encoding ASCII
        icacls $vbsFile /grant "${RunAs}:(R)" | Out-Null
        try {
            $act = New-ScheduledTaskAction -Execute "$env:windir\System32\wscript.exe" -Argument "//B //Nologo `"$vbsFile`""
            $lvl = 'Limited'; if ($Elevated) { $lvl = 'Highest' }
            $pr  = New-ScheduledTaskPrincipal -UserId $RunAs -LogonType Interactive -RunLevel $lvl
            # implicit, sarcinile nu pornesc pe baterie
            $set = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
            Register-ScheduledTask -TaskName $tn -Action $act -Principal $pr -Settings $set -Force -ErrorAction Stop | Out-Null
            Start-ScheduledTask -TaskName $tn
            $t0 = Get-Date
            $deadline = $t0.AddSeconds(300)
            $lastMsg = $t0
            do {
                Start-Sleep -Seconds 2
                $len = (Get-Item -LiteralPath $out).Length
                $st  = "$((Get-ScheduledTask -TaskName $tn -ErrorAction SilentlyContinue).State)"
                if (((Get-Date) - $lastMsg).TotalSeconds -ge 15) {
                    $lastMsg = Get-Date
                    Write-Host ("    Verificare in curs ({0:N0} s)" -f ((Get-Date) - $t0).TotalSeconds) -ForegroundColor DarkGray
                }
            } while ((Get-Date) -lt $deadline -and ($len -eq 0 -or $st -eq 'Running'))
            if ($len -eq 0) { Write-Host "  [ATENTIE] Sesiunea $RunAs nu a raspuns in timpul alocat." -ForegroundColor Red }
        } catch {
            Write-Host "  [EROARE] Rularea a esuat in sesiunea $RunAs : $($_.Exception.Message)" -ForegroundColor Red
        } finally {
            Unregister-ScheduledTask -TaskName $tn -Confirm:$false -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $vbsFile -Force -ErrorAction SilentlyContinue
        }
    }
    $txt = Get-Content -LiteralPath $out -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $out -Force -ErrorAction SilentlyContinue
    Read-JsonArray $txt
}

function Get-TypeName($it) {
    switch ($it.Kind) {
        'SmbMapping'    { 'Unitate mapata' }
        'DriveRegistry' { 'Unitate salvata' }
        'SmbSession'    { 'Sesiune SMB' }
        'Printer'       { 'Imprimanta' }
        'QuickAccess'   { 'Acces rapid' }
        'NetShortcut'   { 'Locatie de retea' }
        'Shortcut'      { 'Comanda rapida' }
        'Credential' {
            switch ([int]$it.CredType) {
                0 { 'Credential' } 1 { 'Cred. generic' } 2 { 'Cred. Windows' } 3 { 'Cred. certificat' } 4 { 'Cred. Windows' } 5 { 'Cred. certificat' } 6 { 'Cred. Windows ext' }
                default { "Cred. tip $($it.CredType)" }
            }
        }
        default { "$($it.Kind)" }
    }
}

function Test-Problem($it) {
    $s = "$($it.Status)"
    if (-not $s) { return $false }
    return ($s -notmatch '^(OK|Conectat|Server accesibil|Server RDP accesibil)')
}

function Get-Contexts {
    $ctx = @(@{ Name = $CurId.Name; RunAs = $null; Sessions = '1' })
    if ($IsSystem) {
        $users = @(Get-CimInstance Win32_Process -Filter "Name='explorer.exe'" -ErrorAction SilentlyContinue | ForEach-Object {
            $o = Invoke-CimMethod -InputObject $_ -MethodName GetOwner -ErrorAction SilentlyContinue
            if ($o -and $o.User) { "$($o.Domain)\$($o.User)" }
        } | Select-Object -Unique)
        foreach ($u in $users) { $ctx += @{ Name = $u; RunAs = $u; Sessions = '0' } }
        if (-not $users.Count) { Write-Host '  Nu exista utilizatori conectati; se afiseaza doar elementele SYSTEM.' -ForegroundColor DarkYellow }
    }
    $ctx
}

function Get-AllItems {
    $all = New-Object System.Collections.Generic.List[object]
    $ctxs = @(Get-Contexts)
    $userMap = @{}
    foreach ($c in $ctxs) { if ($c.RunAs) { $userMap[$c.RunAs.ToLower()] = $c.RunAs } }
    foreach ($c in $ctxs) {
        Write-Host "  Citire si verificare: $($c.Name) ..." -ForegroundColor DarkGray
        foreach ($it in (Invoke-Helper -Mode 'List' -RunAs $c.RunAs -Sessions $c.Sessions)) {
            $mark = ''
            if ($Rx -and "$($it.Target) $($it.User) $($it.RemotePath) $($it.Server)" -match $Rx) { $mark = '*' }
            $runAs = $c.RunAs
            # sesiunile SMB se inchid in sesiunea de logon a utilizatorului care le detine
            if ($it.Kind -eq 'SmbSession' -and $userMap.ContainsKey("$($it.Owner)".ToLower())) { $runAs = $userMap["$($it.Owner)".ToLower()] }
            $it | Add-Member -NotePropertyName RunAs   -NotePropertyValue $runAs -Force
            $it | Add-Member -NotePropertyName Tinta   -NotePropertyValue $mark -Force
            $it | Add-Member -NotePropertyName Problem -NotePropertyValue (Test-Problem $it) -Force
            if ($OnlyTarget -and -not $mark) { continue }
            $all.Add($it)
        }
    }
    $i = 0
    foreach ($it in $all) { $i++; $it | Add-Member -NotePropertyName Nr -NotePropertyValue $i -Force }
    , $all
}

function Cut([string]$s, [int]$n) { if ($s.Length -gt $n) { $s.Substring(0, $n - 2) + '..' } else { $s } }

function Show-Items($items) {
    $fmt = '{0,3} {1,1} {2,-22} {3,-17} {4,-42} {5,-26} {6,-34} {7}'
    Write-Host ''
    Write-Host ($fmt -f 'Nr', '*', 'Proprietar', 'Tip', 'Destinatie', 'Utilizator salvat', 'Stare', 'Info') -ForegroundColor Cyan
    Write-Host ('-' * 175) -ForegroundColor Cyan
    foreach ($it in $items) {
        $line = $fmt -f $it.Nr, $it.Tinta, (Cut "$($it.Owner)" 22), (Get-TypeName $it), (Cut "$($it.Target)" 42),
                        (Cut "$($it.User)" 26), (Cut "$($it.Status)" 34), "$($it.Info)"
        if ($it.Problem)   { Write-Host $line -ForegroundColor Red }
        elseif ($it.Tinta) { Write-Host $line -ForegroundColor Yellow }
        else               { Write-Host $line }
    }
    Write-Host ''
    $nt = @($items | Where-Object { $_.Tinta }).Count
    $np = @($items | Where-Object { $_.Problem }).Count
    Write-Host "  Total: $($items.Count)   cu probleme (rosu): $np   legate de servere urmarite (*): $nt"
    if ($NoCheck) { Write-Host '  (verificarea a fost dezactivata cu -NoCheck)' -ForegroundColor DarkGray }
}

function ConvertFrom-Selection([string]$s, $items) {
    $s = "$s".Trim().ToLower()
    $max = $items.Count
    if ($s -in @('a', 'all', 'toate')) { return @(1..$max) }
    if ($s -in @('t', 'tinta')) { return @($items | Where-Object { $_.Tinta } | ForEach-Object { [int]$_.Nr }) }
    if ($s -in @('e', 'erori', 'probleme')) { return @($items | Where-Object { $_.Problem } | ForEach-Object { [int]$_.Nr }) }
    $res = @()
    foreach ($p in ($s -split '[,; ]+')) {
        if ($p -match '^(\d+)-(\d+)$') { if ([int]$Matches[1] -le $max) { $res += [int]$Matches[1]..[math]::Min([int]$Matches[2], $max) } }
        elseif ($p -match '^\d+$') { $res += [int]$p }
    }
    @($res | Where-Object { $_ -ge 1 -and $_ -le $max } | Sort-Object -Unique)
}

function Remove-Selected($sel, [switch]$Elevated) {
    $failed = New-Object System.Collections.Generic.List[object]
    foreach ($g in ($sel | Group-Object { if ($_.RunAs) { $_.RunAs } else { '' } })) {
        $runAs = $null; if ($g.Name) { $runAs = $g.Name }
        $inFile = Join-Path $RunDir "cm_in_$($Stamp)_$([guid]::NewGuid().ToString('N')).json"
        $payload = @($g.Group | ForEach-Object {
            [pscustomobject]@{ Kind = $_.Kind; Target = $_.Target; CredType = [int]$_.CredType; LocalPath = $_.LocalPath
                RemotePath = $_.RemotePath; Server = $_.Server; Share = $_.Share; PrinterName = $_.PrinterName; FilePath = $_.FilePath }
        })
        ConvertTo-JsonArray $payload | Set-Content -LiteralPath $inFile -Encoding UTF8
        foreach ($r in (Invoke-Helper -Mode 'Delete' -RunAs $runAs -InFile $inFile -Elevated:$Elevated)) {
            if ($r.Kind -eq 'SmbSession') {
                # verificare reala (ca administrator/SYSTEM se vad conexiunile tuturor sesiunilor)
                $orig = @($g.Group | Where-Object { $_.Kind -eq 'SmbSession' -and $_.Target -eq $r.Target })[0]
                if ($orig) {
                    $open = @(Test-SmbOpen $orig).Count -gt 0
                    if (-not $open -and -not $r.Ok) { $r.Ok = $true; $r.Msg = 'inchisa' }
                    elseif ($open -and $r.Ok) { $r.Ok = $false; $r.Msg = 'sesiunea este deschisa in continuare' }
                }
            }
            if ($r.Ok) { Write-Host "  [OK]     $($r.Owner)  $(Get-TypeName $r)  $($r.Target)  $($r.Msg)" -ForegroundColor Green }
            else {
                Write-Host "  [EROARE] $($r.Owner)  $(Get-TypeName $r)  $($r.Target)  $($r.Msg)" -ForegroundColor Red
                if ($r.Kind -eq 'SmbSession') { $g.Group | Where-Object { $_.Kind -eq 'SmbSession' -and $_.Target -eq $r.Target } | ForEach-Object { $failed.Add($_) } }
            }
        }
        Remove-Item -LiteralPath $inFile -Force -ErrorAction SilentlyContinue
    }
    $failed
}

function Test-SmbOpen($it) {
    @(Get-SmbConnection -ServerName $it.Server -ErrorAction SilentlyContinue | Where-Object {
        $_.ShareName -eq $it.Share -and ($it.Owner -eq 'SYSTEM' -or "$($_.UserName)" -eq "$($it.Owner)")
    })
}

function Invoke-SmbReset($failed) {
    Write-Host ''
    Write-Host "  $(@($failed).Count) sesiuni SMB nu au putut fi inchise normal (apartin altei sesiuni de logon / altui proces)." -ForegroundColor Yellow
    Write-Host '  Solutie: repornirea serviciului Workstation (LanmanWorkstation) inchide TOATE conexiunile SMB ale calculatorului.' -ForegroundColor Yellow
    Write-Host '  ATENTIE: fisierele deschise de pe foldere partajate trebuie salvate; unitatile mapate se reconecteaza la urmatorul acces.' -ForegroundColor Yellow
    $do = [bool]$ForceSmbReset
    if (-not $do -and $interactive) {
        $a = Read-Host '  Reporniti serviciul Workstation acum? (d/n)'
        $do = ("$a".Trim().ToLower() -in @('d', 'da', 'y', 'yes'))
    }
    if (-not $do) {
        Write-Host '  Serviciul nu a fost repornit. Sesiunile neutilizate se inchid automat dupa cateva minute.' -ForegroundColor DarkYellow
        return
    }
    $svc  = Get-Service LanmanWorkstation
    $deps = @($svc.DependentServices | Where-Object { $_.Status -eq 'Running' } | ForEach-Object { $_.Name })
    Write-Host "  Repornire LanmanWorkstation (dependente active: $($deps -join ', '))..." -ForegroundColor DarkGray
    try { Restart-Service -Name LanmanWorkstation -Force -ErrorAction Stop }
    catch { Write-Host "  [EROARE] Repornire: $($_.Exception.Message)" -ForegroundColor Red }
    foreach ($d in $deps) {
        if ((Get-Service -Name $d -ErrorAction SilentlyContinue).Status -ne 'Running') { Start-Service -Name $d -ErrorAction SilentlyContinue }
    }
    Start-Sleep -Seconds 3
    foreach ($f in $failed) {
        if (@(Test-SmbOpen $f).Count) { Write-Host "  [EROARE] Sesiune deschisa in continuare: $($f.Target) (probabil redeschisa de un program)" -ForegroundColor Red }
        else { Write-Host "  [OK]     Sesiune inchisa: $($f.Target)" -ForegroundColor Green }
    }
}

# =============================================================================================
#  MAIN
# =============================================================================================
try {
    Write-Host "=== Conexiuni de retea salvate pe $($env:COMPUTERNAME)   (rulat ca $($CurId.Name))   $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')" -ForegroundColor Cyan
    Write-Host '    Credentiale, unitati mapate, sesiuni SMB, imprimante, Acces rapid, locatii de retea, comenzi rapide.' -ForegroundColor DarkGray
    Write-Host '    Parolele nu sunt citite si nu sunt afisate.' -ForegroundColor DarkGray
    $interactive = (-not $ListOnly -and -not $Select)

    do {
        $items = Get-AllItems
        if (-not $items.Count) { Write-Host '  Nu a fost identificat niciun element.' -ForegroundColor Green; break }
        Show-Items $items
        if ($ListOnly) { break }

        if ($interactive) {
            Write-Host '  Elemente de eliminat: 1,3,5-7 | e = toate cu probleme | t = toate marcate cu * | a = toate | Enter = iesire' -ForegroundColor White
            $ans = Read-Host '  Selectie'
            if (-not "$ans".Trim()) { break }
        } else { $ans = $Select }

        $nums = ConvertFrom-Selection $ans $items
        if (-not $nums.Count) { Write-Host '  Selectie invalida.' -ForegroundColor Red; if ($interactive) { continue } else { break } }
        $sel = @($items | Where-Object { $nums -contains [int]$_.Nr })

        Write-Host ''
        Write-Host '  Vor fi eliminate:' -ForegroundColor Yellow
        foreach ($it in $sel) {
            Write-Host ("   {0,3}  {1}  {2}  {3}  {4}  [{5}]" -f $it.Nr, $it.Owner, (Get-TypeName $it), $it.Target, $it.User, $it.Status) -ForegroundColor Yellow
        }
        if ($interactive) {
            $c = Read-Host '  Confirmati? (d/n)'
            if ("$c".Trim().ToLower() -notin @('d', 'da', 'y', 'yes')) { Write-Host '  Operatiune anulata.'; continue }
        }
        $failed = @(Remove-Selected $sel)
        if ($failed.Count -and $IsSystem) {
            $retry = @($failed | Where-Object { $_.RunAs })
            if ($retry.Count) {
                Write-Host '  Reincercare cu drepturi ridicate in sesiunea utilizatorului...' -ForegroundColor DarkGray
                $failed = @(@($failed | Where-Object { -not $_.RunAs }) + @(Remove-Selected $retry -Elevated))
            }
        }
        if ($failed.Count) { Invoke-SmbReset $failed }
        if (-not $interactive) {
            Write-Host ''; Write-Host '  Lista dupa stergere:' -ForegroundColor Cyan
            Show-Items (Get-AllItems)
            break
        }
        Write-Host ''; Write-Host '  Lista actualizata:' -ForegroundColor Cyan
    } while ($true)
}
finally {
    Remove-Item -LiteralPath $RunDir -Recurse -Force -ErrorAction SilentlyContinue
    try { Stop-Transcript | Out-Null } catch {}
    Write-Host "  Log: $LogFile" -ForegroundColor Green
}
