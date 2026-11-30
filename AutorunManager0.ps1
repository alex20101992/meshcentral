<#
.SYNOPSIS
    Manager PC - consola interactiva de administrare si mentenanta pentru Windows.

.DESCRIPTION
    Reuneste intr-un singur meniu operatiunile uzuale de administrare:
      1. Programe la pornire (autorun): listare si dezactivare reversibila
      2. Aplicatii instalate: dezinstalare standard, silentioasa sau fortata
      3. Restaurarea elementelor de pornire dezactivate
      4. Extensii de browser: listare, eliminare, blocare prin politica
      5. Curatarea fisierelor temporare si a memoriilor cache
      6. Mentenanta: diagnosticare, reparare, retea, imprimare, repornire
      7. Windows Update: cautare, instalare, istoric, dezinstalare, resetare

.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\AutorunManager0.ps1

.NOTES
    Cerinte  : Windows 7 / Server 2008 R2 sau mai nou; Windows PowerShell (nu PowerShell 7).
    Drepturi : Administrator sau SYSTEM (de exemplu, prin terminalul MeshCentral).
    Rulare   : necesita o consola interactiva.
    Backup   : %ProgramData%\AutorunManager
    Textele sunt scrise intentionat fara diacritice, pentru afisare corecta in orice consola.
#>

# ================= CONFIGURARE SI FUNCTII COMUNE =================
$ErrorActionPreference = 'Stop'
$BkDir = "$env:ProgramData\AutorunManager"
$BkFile = "$BkDir\autorun-backup.xml"
$BkItems = "$BkDir\StartupItems"
$HKLM = 'Registry::HKEY_LOCAL_MACHINE'
$CV = 'SOFTWARE\Microsoft\Windows\CurrentVersion'
$Me = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
$IsSys = $Me -eq 'S-1-5-18'
$Hives = New-Object System.Collections.ArrayList
$Sh = New-Object -ComObject WScript.Shell
$ExitMsg = @{ 0 = '[OK] Dezinstalare finalizata.'; 3010 = '[OK] Dezinstalare finalizata; este necesara repornirea.'; 1605 = '[ATENTIE] Produsul nu mai este instalat.'; 1602 = '[ATENTIE] Operatiune anulata de utilizator.'; 1618 = '[ATENTIE] O alta instalare este in curs.'; 1641 = '[OK] Dezinstalare finalizata; sistemul reporneste.' }

function New-Obj($h) { New-Object PSObject -Property $h }
function Cut($s, $n) { $s = "$s" -replace '\s+', ' '; if ($s.Length -gt $n) { $s.Substring(0, $n - 2) + '..' } else { $s } }
function Ask($m) { (Read-Host "$m [D/N]") -match '^(d|da|y|yes)$' }
function Get-Sel($t, $max) {
    $r = @(foreach ($p in "$t" -split '[,;\s]+') {
        if ($p -match '^(\d+)-(\d+)$') { [int]$Matches[1]..[math]::Min([int]$Matches[2], [math]::Max([int]$Matches[1], $max)) } elseif ($p -match '^\d+$') { [int]$p }
    })
    @($r | Where-Object { $_ -ge 1 -and $_ -le $max } | Sort-Object -Unique)
}
function Get-Bk { if (Test-Path $BkFile) { try { Import-Clixml $BkFile } catch {
    # fisierul ilizibil se pastreaza sub alt nume, ca sa nu fie suprascris la urmatoarea salvare
    $c = "$BkFile.corupt_$(Get-Date -Format 'yyyyMMddHHmmss')"; Move-Item -LiteralPath $BkFile -Destination $c -Force
    Write-Host "[ATENTIE] Copia de siguranta nu a putut fi citita si a fost pastrata in: $c" -ForegroundColor Yellow
} } }
function Save-Bk($a) {
    $a = @($a | Where-Object { $_ })
    if ($a.Count) { New-Item $BkDir -ItemType Directory -Force | Out-Null; $a | Export-Clixml $BkFile }
    else { Remove-Item $BkFile -Force -ErrorAction SilentlyContinue }
}
function Add-Bk($tip, $nume, $src, $val, $kind) { Save-Bk (@(Get-Bk) + (New-Obj @{ Id = [guid]::NewGuid().ToString(); Tip = $tip; Nume = $nume; Sursa = $src; Valoare = $val; Kind = $kind })) }

# --- utilitare pentru cai (folosite la eliminarea fortata) ---
function Expand-Str($s) { [Environment]::ExpandEnvironmentVariables(("$s" -replace '"', '').Trim()) }
function Test-In($p, $d) {
    $p = (Expand-Str $p).TrimEnd('\'); $d = "$d".TrimEnd('\')
    [bool]($p -and $d -and ($p -eq $d -or $p.StartsWith("$d\", [StringComparison]::OrdinalIgnoreCase)))
}
function Test-Has($s, $d) { [bool]($d -and (Expand-Str $s).IndexOf("$d\", [StringComparison]::OrdinalIgnoreCase) -ge 0) }
function Split-Cmd($c) {
    if ("$c" -match '^\s*"([^"]+)"\s*(.*)$' -or "$c" -match '^\s*(.+?\.(?:exe|cmd|bat))(?:\s+(.*))?$') { return @($Matches[1], "$($Matches[2])".Trim()) }
    @("$c", '')
}
function Get-Prot {
    if (!$script:Prot) {
        $u = @(Get-ChildItem "$HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList" -ErrorAction SilentlyContinue | ForEach-Object { Expand-Str $_.GetValue('ProfileImagePath') }) + @("$env:SystemDrive\Users", $env:PUBLIC)
        $script:Prot = @(@($env:windir, $env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramW6432, $env:ProgramData, $env:CommonProgramFiles, ${env:CommonProgramFiles(x86)}, $env:CommonProgramW6432) + $u +
            @(foreach ($p in $u) { foreach ($s in 'AppData', 'AppData\Local', 'AppData\Roaming', 'AppData\LocalLow', 'AppData\Local\Programs', 'AppData\Local\Temp', 'Desktop', 'Documents', 'Downloads') { "$p\$s" } }) |
            Where-Object { $_ } | ForEach-Object { "$_".TrimEnd('\') })
    }
    $script:Prot
}
# folder sigur de sters: nu e radacina, nu e folder de sistem/profil si nu e in Windows, Common Files, Package Cache etc.
function Test-SafeDir($d) {
    if ((Expand-Str $d) -notmatch '^[A-Za-z]:\\') { return $false }   # caile relative ar fi raportate la folderul curent
    try { $d = [IO.Path]::GetFullPath((Expand-Str $d)).TrimEnd('\') } catch { return $false }
    if ($d -notmatch '^[A-Za-z]:\\[^\\]+') { return $false }
    foreach ($p in Get-Prot) { if ($d -eq $p -or $p.StartsWith("$d\", [StringComparison]::OrdinalIgnoreCase)) { return $false } }
    foreach ($p in @($env:windir, $env:CommonProgramFiles, ${env:CommonProgramFiles(x86)}, $env:CommonProgramW6432, "$env:ProgramData\Microsoft", "$env:ProgramData\Package Cache", "$env:ProgramFiles\WindowsApps", "$env:ProgramW6432\WindowsApps", "$env:SystemDrive\`$Recycle.Bin")) {
        if ($p -and (Test-In $d $p)) { return $false }
    }
    $true
}
# folderul aplicatiei: InstallLocation -> folderul dezinstalatorului -> folderul iconitei
function Get-AppDir($loc, $un, $ico) {
    $c = @("$loc")
    try { $c += Split-Path (Expand-Str (Split-Cmd $un)[0]) -Parent } catch { }
    try { $c += Split-Path (Expand-Str ("$ico" -replace ',\s*-?\d+\s*$', '')) -Parent } catch { }
    foreach ($p in $c) { $p = (Expand-Str $p).TrimEnd('\'); if ($p -and (Test-Path -LiteralPath $p -PathType Container) -and (Test-SafeDir $p)) { return [IO.Path]::GetFullPath($p).TrimEnd('\') } }
}

# ================= 1 + 3. AUTORUN SI RESTAURARE =================
function Get-Profiles {
    foreach ($p in Get-ChildItem "$HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList" -ErrorAction SilentlyContinue) {
        $sid = $p.PSChildName; $dir = $p.GetValue('ProfileImagePath')
        if ($sid -notmatch '^S-1-5-21-' -or !$dir -or !(Test-Path -LiteralPath $dir)) { continue }
        $root = "Registry::HKEY_USERS\$sid"
        if (!(Test-Path $root) -and (Test-Path -LiteralPath "$dir\NTUSER.DAT")) {
            cmd /c "reg load `"HKU\$sid`" `"$dir\NTUSER.DAT`" >nul 2>&1"
            if (Test-Path $root) { [void]$Hives.Add($sid) }
        }
        if (Test-Path $root) { New-Obj @{ Nume = (Split-Path $dir -Leaf) + $(if ($sid -eq $Me) { ' (curent)' }); Root = $root; Dir = $dir } }
    }
}
function Dismount-Hives {
    if (!$Hives.Count) { return }
    [gc]::Collect(); [gc]::WaitForPendingFinalizers()
    foreach ($s in $Hives) { cmd /c "reg unload `"HKU\$s`" >nul 2>&1" }
    $Hives.Clear()
}

function Add-Reg($L, $k, $who, $tip) {
    $key = Get-Item -LiteralPath $k -ErrorAction SilentlyContinue
    if (!$key) { return }
    foreach ($n in $key.GetValueNames()) {
        if ($n) { [void]$L.Add((New-Obj @{ On = $true; Tip = $tip; Unde = $who; Nume = $n; Cmd = $key.GetValue($n); Src = $k; Task = $null })) }
    }
}
function Add-Fold($L, $dir, $who) {
    Get-ChildItem -LiteralPath $dir -Force -ErrorAction SilentlyContinue | Where-Object { !$_.PSIsContainer -and $_.Extension -match '^\.(lnk|url|exe|bat|cmd|vbs|ps1|js)$' } | ForEach-Object {
        $t = $_.FullName
        if ($_.Extension -eq '.lnk') { try { $s = $Sh.CreateShortcut($t); if ($s.TargetPath) { $t = "$($s.TargetPath) $($s.Arguments)".Trim() } } catch { } }
        [void]$L.Add((New-Obj @{ On = $true; Tip = 'Startup'; Unde = $who; Nume = $_.Name; Cmd = $t; Src = $_.FullName; Task = $null }))
    }
}
function Add-Root($L, $r, $who) {
    Add-Reg $L "$r\$CV\Run" $who 'Run'
    Add-Reg $L "$r\$CV\RunOnce" $who 'RunOnce'
    Add-Reg $L "$r\$CV\Policies\Explorer\Run" $who 'Policy Run'
}
function Get-Tasks($f) {
    try { foreach ($t in $f.GetTasks(1)) { $t } } catch { }
    try { foreach ($s in $f.GetFolders(0)) { if ($s.Path -ne '\Microsoft') { Get-Tasks $s } } } catch { }
}
function Get-Autorun($prof) {
    $L = New-Object System.Collections.ArrayList
    Add-Root $L $HKLM 'CALCULATOR'
    Add-Reg $L "$HKLM\SOFTWARE\Wow6432Node\Microsoft\Windows\CurrentVersion\Run" 'CALCULATOR' 'Run x86'
    Add-Reg $L "$HKLM\SOFTWARE\Wow6432Node\Microsoft\Windows\CurrentVersion\RunOnce" 'CALCULATOR' 'RunOnce86'
    Add-Fold $L "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\Startup" 'CALCULATOR'
    foreach ($u in $prof) {
        Add-Root $L $u.Root $u.Nume
        Add-Fold $L "$($u.Dir)\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Startup" $u.Nume
    }
    try {
        $ts = New-Object -ComObject Schedule.Service; $ts.Connect()
        foreach ($t in @(Get-Tasks $ts.GetFolder('\'))) {
            try {
                $d = $t.Definition
                if (@($d.Triggers | Where-Object { 8, 9 -contains $_.Type }).Count) {
                    $a = @($d.Actions | Where-Object { $_.Type -eq 0 })[0]
                    [void]$L.Add((New-Obj @{ On = [bool]$t.Enabled; Tip = 'Task'; Unde = 'TASK'; Nume = $t.Name; Cmd = $(if ($a) { "$($a.Path) $($a.Arguments)".Trim() } else { '?' }); Src = $t.Path; Task = $t }))
                }
            } catch { }
        }
    } catch { }
    $L | Sort-Object @{ Expression = { !$_.On } }, Unde, Tip, Nume
}

function Disable-Item($x) {
    if ($x.Task) { $x.Task.Enabled = $false }
    elseif ($x.Tip -eq 'Startup') {
        New-Item $BkItems -ItemType Directory -Force | Out-Null
        $d = Join-Path $BkItems ((Get-Date -Format 'yyyyMMddHHmmss') + '__' + $x.Nume)
        Move-Item -LiteralPath $x.Src -Destination $d -Force
        Add-Bk 'Folder' $x.Nume $x.Src $d
    }
    else {
        # se salveaza valoarea neexpandata si tipul ei (REG_SZ / REG_EXPAND_SZ), pentru o restaurare identica
        $key = Get-Item -LiteralPath $x.Src
        Add-Bk 'Registry' $x.Nume $x.Src $key.GetValue($x.Nume, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames) $key.GetValueKind($x.Nume).ToString()
        Remove-ItemProperty -LiteralPath $x.Src -Name $x.Nume -Force
    }
    Write-Host "  [OK] Element dezactivat: $($x.Nume)" -ForegroundColor Green
}

function Invoke-Autorun {
    $p = @(Get-Profiles)
    Write-Host "Profiluri detectate: $(($p | ForEach-Object { $_.Nume }) -join ', ')" -ForegroundColor DarkGray
    $it = @(Get-Autorun $p)
    if (!$it) { Write-Host 'Nu au fost identificate elemente de pornire automata.' -ForegroundColor Yellow; return }
    $cw = 50; try { $cw = [math]::Max(20, $Host.UI.RawUI.WindowSize.Width - 80) } catch { }
    $f = "{0,3} {1,-10} {2,-10} {3,-18} {4,-32} {5}"
    Write-Host ($f -f '#', 'Stare', 'Tip', 'Locatie', 'Nume', 'Comanda') -ForegroundColor White
    for ($i = 0; $i -lt $it.Count; $i++) {
        $x = $it[$i]
        Write-Host ($f -f ($i + 1), $(if ($x.On) { 'Activ' } else { 'Dezactivat' }), $x.Tip, (Cut $x.Unde 18), (Cut $x.Nume 32), (Cut $x.Cmd $cw)) -ForegroundColor $(if ($x.On) { 'Gray' } else { 'DarkGray' })
    }
    Write-Host "`nTotal: $($it.Count) elemente ($(@($it | Where-Object { $_.On }).Count) active)" -ForegroundColor DarkGray
    $idx = @(Get-Sel (Read-Host 'Elemente de dezactivat (ex.: 3 | 1,4 | 2-6; Enter = inapoi)') $it.Count | Where-Object { $it[$_ - 1].On })
    if (!$idx) { return }
    $idx | ForEach-Object { Write-Host "  [$_] $($it[$_ - 1].Nume) ($($it[$_ - 1].Tip) / $($it[$_ - 1].Unde))" -ForegroundColor Yellow }
    if (!(Ask 'Confirmati dezactivarea?')) { return }
    foreach ($i in $idx) { try { Disable-Item $it[$i - 1] } catch { Write-Host "  [EROARE] $($it[$i - 1].Nume): $($_.Exception.Message)" -ForegroundColor Red } }
}

function Invoke-Restore {
    $L = @(Get-Autorun (Get-Profiles) | Where-Object { !$_.On } | ForEach-Object { New-Obj @{ Nume = $_.Nume; Info = "Sarcina programata: $($_.Src)"; X = $_; B = $null } }) +
         @(Get-Bk | ForEach-Object { New-Obj @{ Nume = $_.Nume; Info = "$($_.Tip): $($_.Sursa)"; X = $null; B = $_ } })
    if (!$L) { Write-Host 'Nu exista elemente de restaurat.' -ForegroundColor Yellow; return }
    for ($i = 0; $i -lt $L.Count; $i++) { Write-Host ("{0,3} {1,-34} {2}" -f ($i + 1), (Cut $L[$i].Nume 34), (Cut $L[$i].Info 80)) }
    $sel = @(Get-Sel (Read-Host 'Elemente de reactivat (Enter = inapoi)') $L.Count)
    foreach ($n in $sel) {
        $e = $L[$n - 1]
        try {
            if ($b = $e.B) {
                if ($b.Tip -eq 'Folder') { Move-Item -LiteralPath $b.Valoare -Destination $b.Sursa -Force }
                else {
                    if (!(Test-Path -LiteralPath $b.Sursa)) { New-Item -Path $b.Sursa -Force | Out-Null }
                    New-ItemProperty -LiteralPath $b.Sursa -Name $b.Nume -Value $b.Valoare -PropertyType $(if ($b.Kind) { $b.Kind } else { 'String' }) -Force | Out-Null
                }
                Save-Bk @(Get-Bk | Where-Object { $_.Id -ne $b.Id })
            }
            else { $e.X.Task.Enabled = $true }
            Write-Host "  [OK] Element reactivat: $($e.Nume)" -ForegroundColor Green
        }
        catch { Write-Host "  [EROARE] $($e.Nume): $($_.Exception.Message)" -ForegroundColor Red }
    }
}

# ================= 2. APLICATII INSTALATE =================
function Get-Apps {
    Get-ItemProperty "$HKLM\$CV\Uninstall\*", "$HKLM\SOFTWARE\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*", "HKCU:\$CV\Uninstall\*" -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -and $_.UninstallString -and !$_.SystemComponent -and !$_.ReleaseType -and !$_.ParentKeyName -and $_.DisplayName -notmatch '^(KB\d{6,}|Update for|Security Update|Hotfix)' } |
        ForEach-Object { New-Obj @{ Nume = $_.DisplayName; Ver = "$($_.DisplayVersion)"; Prod = "$($_.Publisher)"; MB = $(if ($_.EstimatedSize) { [math]::Round($_.EstimatedSize / 1024, 1) } else { -1 }); Un = $_.UninstallString; Q = $_.QuietUninstallString; Key = $_.PSPath; Dir = (Get-AppDir $_.InstallLocation $_.UninstallString $_.DisplayIcon) } } |
        Sort-Object Nume, Ver -Unique | Sort-Object @{ Expression = { $_.MB }; Descending = $true }, Nume
}
function Uninstall-App($x, $q) {
    $c = $(if ($q -and $x.Q) { $x.Q } else { $x.Un })
    if ($c -match 'msiexec' -and $c -match '\{[0-9A-F-]{36}\}') { $f = 'msiexec.exe'; $r = "/x $($Matches[0]) /norestart$(if ($q) { ' /qn' })" }
    else {
        $f, $r = Split-Cmd $c
        if ($q -and !$x.Q) {
            if ($f -match 'unins\d+\.exe$') { $r = "$r /VERYSILENT /SUPPRESSMSGBOXES /NORESTART".Trim() }
            elseif ($IsSys) { Write-Host '  [ATENTIE] Dezinstalarea silentioasa nu este disponibila, iar sub SYSTEM interfata grafica nu este vizibila. Se continua cu eliminarea fortata.' -ForegroundColor Yellow; Remove-AppForced $x | Out-Null; return }
            else { Write-Host '  [ATENTIE] Dezinstalarea silentioasa nu este disponibila; se deschide interfata grafica.' -ForegroundColor Yellow }
        }
    }
    Write-Host "  -> $f $r" -ForegroundColor DarkGray
    $p = [Diagnostics.Process]::Start($f, $r); $p.WaitForExit(); $p.ExitCode
}
# --- eliminare fortata (aplicatii fara dezinstalare silentioasa, sub SYSTEM) ---
function Write-Log($m) { Write-Host "    - $m" -ForegroundColor DarkGray }
function Invoke-Step([scriptblock]$b) { try { & $b } catch { Write-Log "[eroare] $($_.Exception.Message)" } }
function Test-Shared($p, $x) { @($script:AllApps | Where-Object { $_.Key -ne $x.Key -and $_.Dir -and (Test-In $_.Dir $p) }).Count -gt 0 }
function Remove-RegValue($k, $n) {
    if ("$k" -match '^(?:.*::)?HKEY_(LOCAL_MACHINE|USERS)\\(.+)$') {
        $b = $(if ($Matches[1] -eq 'USERS') { [Microsoft.Win32.Registry]::Users } else { [Microsoft.Win32.Registry]::LocalMachine })
        $w = $b.OpenSubKey($Matches[2], $true); if ($w) { $w.DeleteValue($n, $false); $w.Close() }
    }
}
# sterge valorile al caror continut (sau nume, cu -ByName) indica in folderul aplicatiei; intoarce numele sterse
function Remove-RegVals($k, $d, [switch]$ByName) {
    $key = Get-Item -LiteralPath $k -ErrorAction SilentlyContinue; if (!$key) { return }
    foreach ($v in @($key.GetValueNames())) {
        if (!$v) { continue }
        $s = $(if ($ByName) { $v } else { "$($key.GetValue($v))" })
        if ((Test-Has $s $d) -or (Test-In $s $d)) { Remove-RegValue $k $v; Write-Log "Registru: $k -> $v"; $v }
    }
}
function Clear-PathVar($k, $d) {
    $key = Get-Item -LiteralPath $k -ErrorAction SilentlyContinue; if (!$key) { return }
    $all = @("$($key.GetValue('Path', '', [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames))" -split ';' | Where-Object { $_ })
    $keep = @($all | Where-Object { !(Test-In $_ $d) })
    if ($keep.Count -lt $all.Count) { New-ItemProperty -LiteralPath $k -Name Path -Value ($keep -join ';') -PropertyType ExpandString -Force | Out-Null; Write-Log "Variabila PATH actualizata: $k" }
}
# sterge un folder; ce e blocat se programeaza pentru stergere la repornire
function Remove-Dir($p) {
    if (!(Test-Path -LiteralPath $p)) { return }
    # "rd" nu urmareste jonctiunile, spre deosebire de Remove-Item -Recurse din versiunile vechi de PowerShell
    if (Test-Path -LiteralPath $p -PathType Leaf) { try { Remove-Item -LiteralPath $p -Force -ErrorAction Stop } catch { } }
    else { cmd /c "rd /s /q `"$p`" >nul 2>&1" }
    if (Test-Path -LiteralPath $p) {
        if (!('AM.Win' -as [type])) { Add-Type -Namespace AM -Name Win -MemberDefinition '[DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] public static extern bool MoveFileEx(string a, string b, int f);' }
        $all = @(Get-Files $p | Sort-Object { $_.FullName.Length } -Descending | ForEach-Object { $_.FullName }) + $p
        foreach ($i in $all) { [void][AM.Win]::MoveFileEx($i, $null, 4) }
        $script:NeedReboot = $true; Write-Log "In uz, programat pentru stergere la repornire: $p"
    }
    else { Write-Log "Sters: $p" }
}
# nume posibile pentru resturi (chei Software\..., foldere AppData/ProgramData), fara cele folosite si de alte aplicatii
function Get-Names($x) {
    $o = @($script:AllApps | Where-Object { $_.Key -ne $x.Key })
    $bad = '^(Microsoft|Windows|Classes|Clients|Policies|Wow6432Node|RegisteredApplications|Program Files|Common Files|Package Cache|Programs|Packages|Installer|Temp|Application|App|Apps|Bin|Data|Common|Shared|Setup|Update|Updater|Uninstall|Tools|Software|Users)$'
    $c = @($x.Nume, ((($x.Nume -replace '\s*\([^)]*\)', '') -replace '\s+v?\d+(\.\d+)+.*$', '') -replace '\s+(x64|x86|64-bit|32-bit)$', ''))
    if ($x.Dir) { $c += Split-Path $x.Dir -Leaf }
    $pb = "$($x.Prod)".Trim(); $cp = @($pb, ($pb -replace ',?\s+(Inc\.?|LLC|Ltd\.?|Limited|Corporation|Corp\.?|GmbH|Co\.?|S\.?A\.?|B\.?V\.?|s\.r\.o\.|S\.?R\.?L\.?)$', ''))
    $f = { @($args[0] | ForEach-Object { "$_".Trim() } | Where-Object { $_.Length -ge 3 -and $_ -notmatch '[\\/:*?"<>|]' -and $_ -notmatch $bad } | Sort-Object -Unique) }
    $n = @(& $f $c | Where-Object {
        $nm = $_
        !@($o | Where-Object { "$($_.Nume)".StartsWith($nm, [StringComparison]::OrdinalIgnoreCase) -or "$($_.Prod)".StartsWith($nm, [StringComparison]::OrdinalIgnoreCase) -or ($_.Dir -and (Split-Path $_.Dir -Leaf) -eq $nm) }).Count
    })
    New-Obj @{ N = $n; P = @(& $f $cp) }
}
function Remove-AppForced($x) {
    $d = $x.Dir
    if ($d -and (Test-Shared $d $x)) { Write-Host "  [ATENTIE] Folderul $d contine si alte aplicatii instalate si NU va fi sters." -ForegroundColor Yellow; $d = $null }
    Write-Host '  ELIMINARE FORTATA (ireversibila): procese, servicii, sarcini programate, comenzi rapide, fisiere si date din registru.' -ForegroundColor Yellow
    Write-Host "  Folder: $(if ($d) { $d } else { '(nedeterminat - se curata doar registrul si datele reziduale, dupa nume)' })" -ForegroundColor Yellow
    if (!(Ask '  Confirmati eliminarea fortata?')) { return }
    $prof = @(Get-Profiles); $hku = @($prof | ForEach-Object { $_.Root })
    $cvs = @("$HKLM\$CV", "$HKLM\SOFTWARE\Wow6432Node\Microsoft\Windows\CurrentVersion") + @($hku | ForEach-Object { "$_\$CV" })
    $sm = @("$env:ProgramData\Microsoft\Windows\Start Menu\Programs") + @($prof | ForEach-Object { "$($_.Dir)\AppData\Roaming\Microsoft\Windows\Start Menu\Programs" })
    if ($d) {
        # 1. servicii care ruleaza din folderul aplicatiei
        Invoke-Step {
            foreach ($s in @(Get-WmiObject Win32_Service -ErrorAction SilentlyContinue | Where-Object { Test-Has $_.PathName $d })) {
                try { Stop-Service -Name $s.Name -Force -ErrorAction SilentlyContinue } catch { }
                sc.exe delete "$($s.Name)" | Out-Null; Write-Log "Serviciu sters: $($s.Name)"
            }
        }
        # 2. procese pornite din folder
        Invoke-Step {
            foreach ($p in @(Get-WmiObject Win32_Process -ErrorAction SilentlyContinue | Where-Object { Test-In $_.ExecutablePath $d })) {
                try { Stop-Process -Id $p.ProcessId -Force -ErrorAction Stop; Write-Log "Proces oprit: $($p.Name) ($($p.ProcessId))" } catch { }
            }
            Start-Sleep -Seconds 2
        }
        # 3. sarcini programate
        Invoke-Step {
            $ts = New-Object -ComObject Schedule.Service; $ts.Connect()
            foreach ($t in @(Get-Tasks $ts.GetFolder('\'))) {
                try {
                    if (@($t.Definition.Actions | Where-Object { $_.Type -eq 0 -and (Test-Has $_.Path $d) }).Count) {
                        $pf = Split-Path $t.Path -Parent; if (!$pf) { $pf = '\' }
                        $ts.GetFolder($pf).DeleteTask($t.Name, 0); Write-Log "Sarcina programata stearsa: $($t.Path)"
                    }
                } catch { }
            }
        }
        # 4. scurtaturi (Start Menu toti utilizatorii + Desktop)
        Invoke-Step {
            $lnk = @($sm | ForEach-Object { Get-ChildItem -LiteralPath $_ -Recurse -Force -ErrorAction SilentlyContinue }) +
                   @(@("$env:PUBLIC\Desktop") + @($prof | ForEach-Object { "$($_.Dir)\Desktop" }) | ForEach-Object { Get-ChildItem -LiteralPath $_ -Force -ErrorAction SilentlyContinue })
            foreach ($l in @($lnk | Where-Object { !$_.PSIsContainer -and $_.Extension -eq '.lnk' })) {
                $t = ''; try { $t = $Sh.CreateShortcut($l.FullName).TargetPath } catch { }
                if ($t -and (Test-In $t $d)) {
                    Remove-Item -LiteralPath $l.FullName -Force; Write-Log "Comanda rapida stearsa: $($l.FullName)"
                    $pd = $l.DirectoryName
                    if ($sm -notcontains $pd -and $pd -match '\\Start Menu\\Programs\\' -and $pd -notmatch '\\Startup$' -and !@(Get-ChildItem -LiteralPath $pd -Force -ErrorAction SilentlyContinue).Count) { Remove-Item -LiteralPath $pd -Force }
                }
            }
        }
        # 5. autorun (Run/RunOnce/Policies + StartupApproved) si App Paths
        Invoke-Step {
            foreach ($c in $cvs) {
                $rn = @(foreach ($k in 'Run', 'RunOnce', 'Policies\Explorer\Run') { Remove-RegVals "$c\$k" $d })
                foreach ($n in $rn) { foreach ($sa in 'Run', 'Run32') { Remove-RegValue "$c\Explorer\StartupApproved\$sa" $n } }
                foreach ($ap in @(Get-ChildItem -LiteralPath "$c\App Paths" -ErrorAction SilentlyContinue)) {
                    if ((Test-Has $ap.GetValue('') $d) -or (Test-In $ap.GetValue('Path') $d)) { Remove-Item -LiteralPath $ap.PSPath -Recurse -Force; Write-Log "App Paths: $($ap.PSChildName)" }
                }
            }
        }
        # 6. variabila PATH (masina + fiecare utilizator)
        Invoke-Step {
            Clear-PathVar "$HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Environment" $d
            foreach ($r in $hku) { Clear-PathVar "$r\Environment" $d }
        }
        # 7. reguli firewall, Installer\Folders, SharedDLLs, AppCompat, surse EventLog
        Invoke-Step {
            Remove-RegVals "$HKLM\SYSTEM\CurrentControlSet\Services\SharedAccess\Parameters\FirewallPolicy\FirewallRules" $d | Out-Null
            foreach ($k in "$HKLM\$CV\Installer\Folders", "$HKLM\$CV\SharedDLLs", "$HKLM\SOFTWARE\Wow6432Node\Microsoft\Windows\CurrentVersion\SharedDLLs", "$HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers") { Remove-RegVals $k $d -ByName | Out-Null }
            foreach ($r in $hku) { foreach ($k in 'Layers', 'Compatibility Assistant\Store') { Remove-RegVals "$r\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\$k" $d -ByName | Out-Null } }
            foreach ($e in @(Get-ChildItem -LiteralPath "$HKLM\SYSTEM\CurrentControlSet\Services\EventLog\Application" -ErrorAction SilentlyContinue)) {
                if (Test-Has $e.GetValue('EventMessageFile') $d) { Remove-Item -LiteralPath $e.PSPath -Recurse -Force; Write-Log "EventLog: $($e.PSChildName)" }
            }
        }
        # 8. obiecte COM inregistrate din folderul aplicatiei (scanare CLSID, dureaza cateva secunde)
        Invoke-Step {
            Write-Log 'Se scaneaza inregistrarile COM (CLSID)...'
            $dd = "$d\"
            foreach ($cp in 'SOFTWARE\Classes\CLSID', 'SOFTWARE\Classes\Wow6432Node\CLSID') {
                $ck = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($cp); if (!$ck) { continue }
                $del = @(foreach ($g in $ck.GetSubKeyNames()) {
                    foreach ($s in 'InprocServer32', 'LocalServer32') {
                        $sk = $ck.OpenSubKey("$g\$s")
                        if ($sk) { $v = "$($sk.GetValue(''))" -replace '"', ''; $sk.Close(); if ($v.IndexOf($dd, [StringComparison]::OrdinalIgnoreCase) -ge 0) { $g; break } }
                    }
                })
                $ck.Close()
                foreach ($g in $del) { Remove-Item -LiteralPath "$HKLM\$cp\$g" -Recurse -Force; Write-Log "COM: $g" }
            }
        }
        # 9. folderul aplicatiei
        Invoke-Step { Remove-Dir $d }
    }
    # 10. intrarea din Uninstall
    Invoke-Step { if ($x.Key -and (Test-Path -LiteralPath $x.Key)) { Remove-Item -LiteralPath $x.Key -Recurse -Force; Write-Log 'Inregistrarea de dezinstalare a fost stearsa.' } }
    # 11. resturi dupa nume: chei Software\[Producator\]Nume (HKLM, Wow6432Node, toti utilizatorii)
    $nm = Get-Names $x
    Invoke-Step {
        foreach ($r in @("$HKLM\SOFTWARE", "$HKLM\SOFTWARE\Wow6432Node") + @($hku | ForEach-Object { "$_\Software" })) {
            foreach ($k in @(foreach ($n in $nm.N) { "$r\$n"; foreach ($p in $nm.P) { "$r\$p\$n" } })) {
                if (Test-Path -LiteralPath $k) { Remove-Item -LiteralPath $k -Recurse -Force; Write-Log "Registru: $k" }
            }
            foreach ($p in $nm.P) {
                $pk = Get-Item -LiteralPath "$r\$p" -ErrorAction SilentlyContinue
                if ($pk -and !$pk.SubKeyCount -and !$pk.ValueCount) { Remove-Item -LiteralPath "$r\$p" -Force; Write-Log "Registru: $r\$p" }
            }
        }
    }
    # 12. resturi dupa nume: ProgramData, Program Files, AppData (Roaming/Local/LocalLow/Programs) ale tuturor, Start Menu
    Invoke-Step {
        $fr = @($env:ProgramData, $env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramW6432) + @($prof | ForEach-Object { foreach ($s in 'Roaming', 'Local', 'LocalLow', 'Local\Programs') { "$($_.Dir)\AppData\$s" } })
        foreach ($r in @($fr | Where-Object { $_ } | Sort-Object -Unique)) {
            foreach ($q in @(foreach ($n in $nm.N) { "$r\$n"; foreach ($p in $nm.P) { "$r\$p\$n" } })) {
                if ((Test-Path -LiteralPath $q -PathType Container) -and (Test-SafeDir $q) -and !(Test-Shared $q $x)) { Remove-Dir $q }
            }
            foreach ($p in $nm.P) {
                $q = "$r\$p"
                if ((Test-Path -LiteralPath $q -PathType Container) -and (Test-SafeDir $q) -and !@(Get-ChildItem -LiteralPath $q -Force -ErrorAction SilentlyContinue).Count) { Remove-Item -LiteralPath $q -Force; Write-Log "Sters: $q" }
            }
        }
        foreach ($s in $sm) { foreach ($n in $nm.N) { if (Test-Path -LiteralPath "$s\$n" -PathType Container) { Remove-Dir "$s\$n" } } }
    }
    Write-Host "  [OK] Eliminare fortata finalizata: $($x.Nume)" -ForegroundColor Green
}

function Invoke-Apps {
    $flt = Read-Host 'Filtru dupa nume sau producator (Enter = toate)'
    $script:AllApps = @(Get-Apps); $script:NeedReboot = $false
    $a = @($script:AllApps | Where-Object { !$flt -or $_.Nume -like "*$flt*" -or $_.Prod -like "*$flt*" })
    if (!$a) { Write-Host 'Nu a fost gasita nicio aplicatie.' -ForegroundColor Yellow; return }
    $f = "{0,3} {1,-50} {2,-16} {3,10} {4}"
    Write-Host ($f -f '#', 'Aplicatie', 'Versiune', 'Dimensiune', 'Producator') -ForegroundColor White
    for ($i = 0; $i -lt $a.Count; $i++) {
        $x = $a[$i]
        $m = $(if ($x.MB -lt 0) { 'n/a' } elseif ($x.MB -ge 1024) { '{0:N2} GB' -f ($x.MB / 1024) } else { '{0:N1} MB' -f $x.MB })
        Write-Host ($f -f ($i + 1), (Cut $x.Nume 50), (Cut $x.Ver 16), $m, (Cut $x.Prod 30))
    }
    Write-Host ("`nTotal: {0} aplicatii, {1:N1} GB (dimensiune raportata)" -f $a.Count, (($a | Where-Object { $_.MB -gt 0 } | Measure-Object MB -Sum).Sum / 1024)) -ForegroundColor DarkGray
    $idx = @(Get-Sel (Read-Host 'Aplicatii de dezinstalat (Enter = inapoi)') $a.Count)
    if (!$idx) { return }
    $idx | ForEach-Object { Write-Host "  [$_] $($a[$_ - 1].Nume) $($a[$_ - 1].Ver)" -ForegroundColor Yellow }
    if (!(Ask 'Confirmati dezinstalarea?')) { return }
    $q = $IsSys -or (Ask 'Utilizati modul silentios?')
    foreach ($i in $idx) {
        $x = $a[$i - 1]; Write-Host "Se dezinstaleaza: $($x.Nume)" -ForegroundColor Cyan
        try {
            $rc = Uninstall-App $x $q
            if ($null -ne $rc) { $m = $ExitMsg[[int]$rc]; if (!$m) { $m = "[ATENTIE] Cod de iesire: $rc" }; Write-Host "  $m" -ForegroundColor $(if (0, 1641, 3010 -contains $rc) { 'Green' } else { 'Yellow' }) }
        }
        catch { Write-Host "  [EROARE] $($_.Exception.Message)" -ForegroundColor Red }
    }
    if ($script:NeedReboot) { Write-Host '[ATENTIE] Unele fisiere sunt in uz si vor fi sterse la urmatoarea repornire.' -ForegroundColor Yellow }
}

# ================= 4. EXTENSII BROWSERE =================
# D = folderul de date (relativ la profilul Windows), C = folder cache daca e altul, Pol = cheia de politici (HKLM\SOFTWARE\Policies\...), Ext = cheia de extensii externe
$Browsers = @(
    @{ N = 'Chrome';   D = 'AppData\Local\Google\Chrome\User Data';               Exe = 'chrome';  Pol = 'Google\Chrome';       Ext = 'Google\Chrome\Extensions' }
    @{ N = 'Edge';     D = 'AppData\Local\Microsoft\Edge\User Data';              Exe = 'msedge';  Pol = 'Microsoft\Edge';      Ext = 'Microsoft\Edge\Extensions' }
    @{ N = 'Brave';    D = 'AppData\Local\BraveSoftware\Brave-Browser\User Data'; Exe = 'brave';   Pol = 'BraveSoftware\Brave' }
    @{ N = 'Chromium'; D = 'AppData\Local\Chromium\User Data';                    Exe = 'chrome';  Pol = 'Chromium';            Ext = 'Chromium\Extensions' }
    @{ N = 'Vivaldi';  D = 'AppData\Local\Vivaldi\User Data';                     Exe = 'vivaldi' }
    @{ N = 'Yandex';   D = 'AppData\Local\Yandex\YandexBrowser\User Data';        Exe = 'browser' }
    @{ N = 'Opera';    D = 'AppData\Roaming\Opera Software\Opera Stable';         Exe = 'opera';   C = 'AppData\Local\Opera Software\Opera Stable' }
    @{ N = 'Opera GX'; D = 'AppData\Roaming\Opera Software\Opera GX Stable';      Exe = 'opera';   C = 'AppData\Local\Opera Software\Opera GX Stable' }
    @{ N = 'Firefox';  D = 'AppData\Roaming\Mozilla\Firefox\Profiles';            Exe = 'firefox'; C = 'AppData\Local\Mozilla\Firefox\Profiles'; Ff = $true }
)
# JSON compatibil PS2 (JavaScriptSerializer din .NET 3.5+), altfel ConvertFrom-Json
function ConvertFrom-JsonCompat($s) {
    if ($null -eq $script:Jss) {
        $script:Jss = $false
        try { [void][Reflection.Assembly]::LoadWithPartialName('System.Web.Extensions'); $j = New-Object System.Web.Script.Serialization.JavaScriptSerializer; $j.MaxJsonLength = [int]::MaxValue; $j.RecursionLimit = 512; $script:Jss = $j } catch { }
    }
    if ($script:Jss) { return , $script:Jss.DeserializeObject($s) }
    ConvertFrom-Json $s
}
function Get-Msg($vd, $loc, $key) {
    $ld = "$vd\_locales"
    foreach ($l in @($loc, 'ro', 'en', 'en_US', 'en_GB') + @(Get-ChildItem -LiteralPath $ld -ErrorAction SilentlyContinue | ForEach-Object { $_.Name })) {
        $f = "$ld\$l\messages.json"
        if (!$l -or !(Test-Path -LiteralPath $f)) { continue }
        $m = [regex]::Match([IO.File]::ReadAllText($f), '"' + [regex]::Escape($key) + '"\s*:\s*\{[^{}]*?"message"\s*:\s*"((?:[^"\\]|\\.)*)"', 'IgnoreCase')
        if ($m.Success) { return [regex]::Unescape($m.Groups[1].Value) }
    }
    "__MSG_$($key)__"
}
function Read-Manifest($vd) {
    $n = '?'; $v = ''; $loc = ''
    try {
        $t = [IO.File]::ReadAllText("$vd\manifest.json")
        try { $j = ConvertFrom-JsonCompat $t; $n = "$($j.name)"; $v = "$($j.version)"; $loc = "$($j.default_locale)" }
        catch {
            if ($t -match '"name"\s*:\s*"((?:[^"\\]|\\.)*)"') { $n = [regex]::Unescape($Matches[1]) }
            if ($t -match '"version"\s*:\s*"([^"]*)"') { $v = $Matches[1] }
            if ($t -match '"default_locale"\s*:\s*"([^"]*)"') { $loc = $Matches[1] }
        }
        if ($n -match '^__MSG_(.+)__$') { $n = Get-Msg $vd $loc $Matches[1] }
    } catch { }
    New-Obj @{ N = $n; V = $v }
}
function New-Ext($b, $u, $prof, $id, $nume, $ver, $pdir, $path) { New-Obj @{ Br = $b.N; Def = $b; U = $u; Prof = $prof; Id = $id; Nume = $nume; Ver = $ver; PDir = $pdir; Path = $path; Pol = $false } }
function Get-ChromiumExt($b, $u, $root) {
    foreach ($pd in @(Get-Item -LiteralPath $root -Force) + @(Get-ChildItem -LiteralPath $root -Force -ErrorAction SilentlyContinue | Where-Object { $_.PSIsContainer })) {
        $ed = Join-Path $pd.FullName 'Extensions'
        if (!(Test-Path -LiteralPath $ed -PathType Container)) { continue }
        foreach ($e in @(Get-ChildItem -LiteralPath $ed -Force -ErrorAction SilentlyContinue | Where-Object { $_.PSIsContainer -and $_.Name -match '^[a-p]{32}$' })) {
            $vd = @(Get-ChildItem -LiteralPath $e.FullName -Force -ErrorAction SilentlyContinue | Where-Object { $_.PSIsContainer -and (Test-Path -LiteralPath "$($_.FullName)\manifest.json") } | Sort-Object LastWriteTime -Descending)
            $m = $(if ($vd.Count) { Read-Manifest $vd[0].FullName } else { New-Obj @{ N = '?'; V = '' } })
            New-Ext $b $u.Nume $(if ($pd.FullName -eq $root) { '-' } else { $pd.Name }) $e.Name $m.N $m.V $pd.FullName $e.FullName
        }
    }
}
function Get-FirefoxExt($b, $u, $root) {
    foreach ($pd in @(Get-ChildItem -LiteralPath $root -Force -ErrorAction SilentlyContinue | Where-Object { $_.PSIsContainer })) {
        $f = "$($pd.FullName)\extensions.json"
        if (!(Test-Path -LiteralPath $f)) { continue }
        try { $j = ConvertFrom-JsonCompat ([IO.File]::ReadAllText($f)) } catch { continue }
        foreach ($a in @($j.addons)) {
            if ("$($a.type)" -ne 'extension' -or "$($a.location)" -ne 'app-profile') { continue }
            $nm = "$($a.defaultLocale.name)"; if (!$nm) { $nm = "$($a.id)" }
            if ($a.active -eq $false) { $nm = "$nm (dezactivata)" }
            New-Ext $b $u.Nume ($pd.Name -replace '^[^.]+\.', '') "$($a.id)" $nm "$($a.version)" $pd.FullName "$($a.path)"
        }
    }
}
# extensii impuse prin politica ExtensionInstallForcelist (HKLM si fiecare utilizator) - des folosit de adware
function Get-ForceList($prof) {
    foreach ($b in @($Browsers | Where-Object { $_.Pol })) {
        foreach ($r in @($HKLM) + @($prof | ForEach-Object { $_.Root })) {
            $k = "$r\SOFTWARE\Policies\$($b.Pol)\ExtensionInstallForcelist"
            $key = Get-Item -LiteralPath $k -ErrorAction SilentlyContinue
            if ($key) { foreach ($v in @($key.GetValueNames())) { New-Obj @{ Br = $b.N; Def = $b; Id = ("$($key.GetValue($v))" -split ';')[0].Trim(); K = $k; V = $v } } }
        }
    }
}
function Add-BlockList($b, $id) {
    $k = [Microsoft.Win32.Registry]::LocalMachine.CreateSubKey("SOFTWARE\Policies\$($b.Pol)\ExtensionInstallBlocklist")
    try {
        $names = @($k.GetValueNames())
        if (!@($names | Where-Object { "$($k.GetValue($_))" -eq $id }).Count) {
            $n = 1; while ($names -contains "$n") { $n++ }
            $k.SetValue("$n", $id); Write-Log "Blocat prin politica ($($b.N)): $id"
        }
    }
    finally { $k.Close() }
}
function Stop-Browsers($defs) {
    $ex = @($defs | ForEach-Object { $_.Exe } | Where-Object { $_ } | Sort-Object -Unique)
    if (!$ex.Count) { return }
    $run = @(Get-Process -Name $ex -ErrorAction SilentlyContinue)
    if (!$run.Count) { return }
    if (Ask "Browsere in executie: $(@($run | ForEach-Object { $_.ProcessName } | Sort-Object -Unique) -join ', '). Permiteti inchiderea fortata? (datele nesalvate se pot pierde)") {
        $run | Stop-Process -Force -ErrorAction SilentlyContinue; Start-Sleep -Seconds 2
    }
    else { Write-Host '  [ATENTIE] Fisierele browserelor deschise pot ramane blocate sau pot fi rescrise de browser.' -ForegroundColor Yellow }
}
function Remove-Ext($x, $blk, $prof) {
    $b = $x.Def; $id = $x.Id; $hku = @($prof | ForEach-Object { $_.Root })
    if ($b.Pol) {
        foreach ($r in @($HKLM) + $hku) {
            $k = "$r\SOFTWARE\Policies\$($b.Pol)\ExtensionInstallForcelist"
            $key = Get-Item -LiteralPath $k -ErrorAction SilentlyContinue
            if ($key) { foreach ($v in @($key.GetValueNames())) { if (("$($key.GetValue($v))" -split ';')[0].Trim() -eq $id) { Remove-RegValue $k $v; Write-Log "Eliminat din ExtensionInstallForcelist: $k" } } }
        }
        if ($blk) { Add-BlockList $b $id }
    }
    if ($b.Ext -and $id) {
        foreach ($k in @("$HKLM\SOFTWARE\$($b.Ext)\$id", "$HKLM\SOFTWARE\Wow6432Node\$($b.Ext)\$id") + @($hku | ForEach-Object { "$_\Software\$($b.Ext)\$id" })) {
            if (Test-Path -LiteralPath $k) { Remove-Item -LiteralPath $k -Recurse -Force; Write-Log "Registru: $k" }
        }
    }
    if (!$x.PDir -or !$id) { return }   # un ID gol ar indica spre folderul tuturor extensiilor
    $p = $x.PDir
    if ($b.Ff) { $del = @("$p\extensions\$id.xpi", "$p\extensions\$id", "$p\browser-extension-data\$id"); if ($x.Path -and (Test-In $x.Path $p)) { $del += $x.Path } }
    else {
        $del = @(foreach ($s in 'Extensions', 'Local Extension Settings', 'Sync Extension Settings', 'Managed Extension Settings', 'Storage\ext') { "$p\$s\$id" }) +
               @(Get-ChildItem -LiteralPath "$p\IndexedDB" -Force -ErrorAction SilentlyContinue | Where-Object { $_.Name -like "chrome-extension_$($id)_*" } | ForEach-Object { $_.FullName })
    }
    foreach ($d in $del) { if (Test-Path -LiteralPath $d) { Remove-Dir $d } }
}
function Invoke-BlockList($it) {
    $L = @(foreach ($b in @($Browsers | Where-Object { $_.Pol })) {
        $k = "$HKLM\SOFTWARE\Policies\$($b.Pol)\ExtensionInstallBlocklist"
        $key = Get-Item -LiteralPath $k -ErrorAction SilentlyContinue
        if (!$key) { continue }
        foreach ($v in @($key.GetValueNames())) {
            $id = "$($key.GetValue($v))"; $n = @($it | Where-Object { $_.Id -eq $id -and $_.Nume -ne '?' })
            New-Obj @{ Br = $b.N; K = $k; V = $v; Id = $id; Nume = $(if ($n.Count) { $n[0].Nume } else { '' }) }
        }
    })
    if (!$L) { Write-Host 'Nu exista extensii blocate prin politica.' -ForegroundColor Yellow; return }
    for ($i = 0; $i -lt $L.Count; $i++) { Write-Host ("{0,3} {1,-9} {2,-34} {3}" -f ($i + 1), $L[$i].Br, $L[$i].Id, (Cut $L[$i].Nume 40)) }
    foreach ($n in @(Get-Sel (Read-Host 'Extensii de deblocat (Enter = inapoi)') $L.Count)) {
        $e = $L[$n - 1]
        try { Remove-RegValue $e.K $e.V; Write-Host "  [OK] Extensie deblocata: $($e.Br) $($e.Id)" -ForegroundColor Green } catch { Write-Host "  [EROARE] $($_.Exception.Message)" -ForegroundColor Red }
    }
}
function Invoke-Browsers {
    $prof = @(Get-Profiles); $fl = @(Get-ForceList $prof)
    $it = New-Object System.Collections.ArrayList
    foreach ($u in $prof) {
        foreach ($b in $Browsers) {
            $root = Join-Path $u.Dir $b.D
            if (!(Test-Path -LiteralPath $root -PathType Container)) { continue }
            foreach ($e in @(if ($b.Ff) { Get-FirefoxExt $b $u $root } else { Get-ChromiumExt $b $u $root })) {
                $e.Pol = [bool]@($fl | Where-Object { $_.Br -eq $e.Br -and $_.Id -eq $e.Id }).Count; [void]$it.Add($e)
            }
        }
    }
    foreach ($f in $fl) {
        if (!@($it | Where-Object { $_.Br -eq $f.Br -and $_.Id -eq $f.Id }).Count) { $e = New-Ext $f.Def 'POLITICA' '-' $f.Id '(impusa prin politica, neinstalata)' '' $null $null; $e.Pol = $true; [void]$it.Add($e) }
    }
    $it = @($it | Sort-Object Br, U, Prof, Nume)
    if (!$it) { Write-Host 'Nu au fost identificate extensii de browser.' -ForegroundColor Yellow; Invoke-BlockList @(); return }
    $f = "{0,3} {1,-9} {2,-14} {3,-11} {4,-40} {5,-13} {6}"
    Write-Host ($f -f '#', 'Browser', 'Utilizator', 'Profil', 'Extensie', 'Versiune', 'ID') -ForegroundColor White
    for ($i = 0; $i -lt $it.Count; $i++) {
        $x = $it[$i]
        Write-Host ($f -f ($i + 1), $x.Br, (Cut $x.U 14), (Cut $x.Prof 11), (Cut "$(if ($x.Pol) { '[POL] ' })$($x.Nume)" 40), (Cut $x.Ver 13), $x.Id) -ForegroundColor $(if ($x.Pol) { 'Yellow' } else { 'Gray' })
    }
    Write-Host "`nTotal: $($it.Count) extensii. [POL] = impusa prin politica (ExtensionInstallForcelist)." -ForegroundColor DarkGray
    $s = "$(Read-Host 'Extensii de eliminat (ex.: 3 | 1,4 | 2-6; B = extensii blocate prin politica; Enter = inapoi)')".Trim()
    if ($s -match '^[bB]$') { Invoke-BlockList $it; return }
    $idx = @(Get-Sel $s $it.Count)
    if (!$idx) { return }
    $xs = @($idx | ForEach-Object { $it[$_ - 1] })
    $xs | ForEach-Object { Write-Host "  $($_.Br) / $($_.U) / $($_.Prof): $($_.Nume) [$($_.Id)]" -ForegroundColor Yellow }
    if (!(Ask 'Confirmati eliminarea?')) { return }
    $blk = $false
    if (@($xs | Where-Object { $_.Def.Pol }).Count) { $blk = Ask 'Blocati reinstalarea prin politica? (recomandat; altfel, Chrome/Edge le pot reinstala din magazin)' }
    Stop-Browsers @($xs | ForEach-Object { $_.Def })
    foreach ($x in $xs) {
        Write-Host "Se elimina: $($x.Nume) ($($x.Br))" -ForegroundColor Cyan
        try { Remove-Ext $x $blk $prof; Write-Host '  [OK] Extensie eliminata.' -ForegroundColor Green } catch { Write-Host "  [EROARE] $($_.Exception.Message)" -ForegroundColor Red }
    }
    Write-Host 'Nota: la urmatoarea pornire browserul elimina automat referintele la extensiile sterse.' -ForegroundColor DarkGray
    if (@($xs | Where-Object { !$_.Def.Pol }).Count) { Write-Host '      Opera/Vivaldi/Yandex/Firefox nu sunt acoperite de blocarea prin politica; utilizatorul poate reinstala extensia.' -ForegroundColor DarkGray }
}

# ================= 5. CURATARE =================
function Format-Size($b) { if ($b -ge 1GB) { '{0:N2} GB' -f ($b / 1GB) } elseif ($b -ge 1MB) { '{0:N1} MB' -f ($b / 1MB) } else { '{0:N0} KB' -f ($b / 1KB) } }
# fisiere + foldere (folderele dupa continutul lor), fara a intra in jonctiuni/linkuri
function Get-Files($p) {
    foreach ($i in @(Get-ChildItem -LiteralPath $p -Force -ErrorAction SilentlyContinue)) {
        if ($i.PSIsContainer) { if (!($i.Attributes -band [IO.FileAttributes]::ReparsePoint)) { Get-Files $i.FullName; $i } }
        else { $i }
    }
}
function Get-PathItems($p) {
    if (!$p) { return }
    if (Test-Path -LiteralPath $p -PathType Leaf) { Get-Item -LiteralPath $p -Force }
    elseif (Test-Path -LiteralPath $p -PathType Container) { Get-Files $p }
}
function Get-PathSize($paths) {
    $s = [long]0
    foreach ($p in @($paths)) { foreach ($f in @(Get-PathItems $p)) { if (!$f.PSIsContainer) { $s += $f.Length } } }
    $s
}
function Clear-Paths($paths, $days, $rm) {
    $lim = (Get-Date).AddDays(-$days); $r = New-Obj @{ B = [long]0; N = 0; E = 0 }
    foreach ($p in @($paths)) {
        foreach ($i in @(Get-PathItems $p)) {
            try {
                if ($i.PSIsContainer) { if (!@(Get-ChildItem -LiteralPath $i.FullName -Force -ErrorAction SilentlyContinue).Count) { Remove-Item -LiteralPath $i.FullName -Force -ErrorAction Stop } }
                elseif ($days -le 0 -or $i.LastWriteTime -lt $lim) { $l = $i.Length; Remove-Item -LiteralPath $i.FullName -Force -ErrorAction Stop; $r.B += $l; $r.N++ }
            }
            catch { if (!$i.PSIsContainer) { $r.E++ } }
        }
        if ($rm -and $p -and (Test-Path -LiteralPath $p -PathType Container) -and !@(Get-ChildItem -LiteralPath $p -Force -ErrorAction SilentlyContinue).Count) { try { Remove-Item -LiteralPath $p -Force } catch { } }
    }
    $r
}
# D: -1 = intreaba varsta (TEMP), 0 = tot, N = doar mai vechi de N zile; Rm = sterge si folderul radacina daca ramane gol
function New-Target($n, $p, $d, $svc, $br, $rm) { New-Obj @{ N = $n; P = @($p | Where-Object { $_ } | Sort-Object -Unique); D = $d; Svc = @($svc | Where-Object { $_ }); Br = [bool]$br; Rm = [bool]$rm; Size = [long]0 } }
function Get-CleanTargets($prof) {
    $pd = @($prof | ForEach-Object { $_.Dir })
    $ut = @(@($pd | ForEach-Object { "$_\AppData\Local\Temp" }) + @($env:TEMP, "$env:windir\System32\config\systemprofile\AppData\Local\Temp") | Where-Object { $_ -and !(Test-In $_ "$env:windir\Temp") })
    $bc = @(foreach ($p in $pd) {
        foreach ($b in $Browsers) {
            $cr = Join-Path $p $(if ($b.C) { $b.C } else { $b.D })
            if (!(Test-Path -LiteralPath $cr -PathType Container)) { continue }
            foreach ($q in @($cr) + @(Get-ChildItem -LiteralPath $cr -Force -ErrorAction SilentlyContinue | Where-Object { $_.PSIsContainer } | ForEach-Object { $_.FullName })) {
                foreach ($s in $(if ($b.Ff) { 'cache2', 'thumbnails', 'startupCache' } else { 'Cache', 'Code Cache', 'GPUCache', 'ShaderCache', 'GrShaderCache' })) {
                    $c = Join-Path $q $s; if (Test-Path -LiteralPath $c -PathType Container) { $c }
                }
            }
        }
    })
    $wer = @("$env:ProgramData\Microsoft\Windows\WER\ReportArchive", "$env:ProgramData\Microsoft\Windows\WER\ReportQueue", "$env:ProgramData\Microsoft\Windows\WER\Temp", "$env:windir\Minidump", "$env:windir\LiveKernelReports", "$env:windir\MEMORY.DMP") +
           @($pd | ForEach-Object { "$_\AppData\Local\CrashDumps"; "$_\AppData\Local\Microsoft\Windows\WER" })
    $rb = @(Get-WmiObject Win32_LogicalDisk -Filter 'DriveType=3' -ErrorAction SilentlyContinue | ForEach-Object { "$($_.DeviceID)\`$Recycle.Bin" })
    $old = @(@(Get-ChildItem -LiteralPath $env:windir -Force -ErrorAction SilentlyContinue) + @(Get-ChildItem -LiteralPath (Get-SysPath '') -Force -ErrorAction SilentlyContinue) |
             Where-Object { $_.PSIsContainer -and $_.Name -match '^(SoftwareDistribution|catroot2)\.old_' } | ForEach-Object { $_.FullName })
    @(
        New-Target 'Fisiere temporare Windows (C:\Windows\Temp)' @("$env:windir\Temp") -1
        New-Target 'Fisiere temporare utilizatori (toate profilurile)' $ut -1
        New-Target 'Cache browsere (Chrome, Edge, Firefox, Opera...)' $bc 0 $null $true
        New-Target 'Cache Windows Update (Download)' @("$env:windir\SoftwareDistribution\Download") 0 @('wuauserv', 'bits')
        New-Target 'Cache Delivery Optimization' @("$env:windir\ServiceProfiles\NetworkService\AppData\Local\Microsoft\Windows\DeliveryOptimization\Cache", "$env:windir\SoftwareDistribution\DeliveryOptimization") 0 @('dosvc')
        New-Target 'Rapoarte de erori (WER) si dump-uri de memorie' $wer 0
        New-Target 'Cos de reciclare (toate discurile, toti utilizatorii)' $rb 0
        New-Target 'Jurnale Windows (CBS, DISM) mai vechi de 30 de zile' @("$env:windir\Logs\CBS", "$env:windir\Logs\DISM") 30
        New-Target 'Copii ramase dupa resetarea Windows Update (*.old_*)' $old 0 $null $false $true
    )
}
function Invoke-Clean {
    $prof = @(Get-Profiles)
    Write-Host 'Se calculeaza spatiul ocupat...' -ForegroundColor DarkGray
    $t = @(Get-CleanTargets $prof)
    $f = "{0,3} {1,-55} {2,12}"
    Write-Host ($f -f '#', 'Categorie', 'Dimensiune') -ForegroundColor White
    for ($i = 0; $i -lt $t.Count; $i++) { $t[$i].Size = Get-PathSize $t[$i].P; Write-Host ($f -f ($i + 1), $t[$i].N, (Format-Size $t[$i].Size)) }
    Write-Host ("`nTotal: {0}" -f (Format-Size (($t | Measure-Object Size -Sum).Sum))) -ForegroundColor DarkGray
    $s = "$(Read-Host 'Categorii de curatat (ex.: 1,2,5 | 1-4 | A = toate; Enter = inapoi)')".Trim()
    $idx = @(if ($s -match '^[aA]$') { 1..$t.Count } else { Get-Sel $s $t.Count })
    if (!$idx) { return }
    $days = 1
    if (@($idx | Where-Object { $t[$_ - 1].D -lt 0 }).Count) { $r = "$(Read-Host 'TEMP: vechimea minima a fisierelor sterse, in zile (Enter = 1, 0 = toate)')".Trim(); if ($r -match '^\d+$') { $days = [int]$r } }
    if (@($idx | Where-Object { $t[$_ - 1].Br }).Count) { Stop-Browsers $Browsers }
    $tot = [long]0
    foreach ($i in $idx) {
        $x = $t[$i - 1]; Write-Host "Se curata: $($x.N)" -ForegroundColor Cyan
        $st = @(foreach ($sv in $x.Svc) { $g = Get-Service -Name $sv -ErrorAction SilentlyContinue; if ($g -and $g.Status -eq 'Running') { try { Stop-Service -Name $sv -Force -ErrorAction Stop; $sv } catch { } } })
        try {
            $r = Clear-Paths $x.P $(if ($x.D -lt 0) { $days } else { $x.D }) $x.Rm; $tot += $r.B
            Write-Host ("  [OK] Spatiu eliberat: {0} ({1} fisiere sterse, {2} omise)" -f (Format-Size $r.B), $r.N, $r.E) -ForegroundColor Green
        }
        catch { Write-Host "  [EROARE] $($_.Exception.Message)" -ForegroundColor Red }
        foreach ($sv in $st) { try { Start-Service -Name $sv -ErrorAction Stop } catch { Write-Log "[eroare] Serviciul nu a putut fi repornit: $sv" } }
    }
    Write-Host ("`nSpatiu total eliberat: {0}" -f (Format-Size $tot)) -ForegroundColor Cyan
}

# ================= 6. MENTENANTA / UTILITARE =================
# cale catre System32 reala si din PowerShell pe 32 de biti
function Get-SysPath($n) { if (Test-Path -LiteralPath "$env:windir\Sysnative") { "$env:windir\Sysnative\$n".TrimEnd('\') } else { "$env:windir\System32\$n".TrimEnd('\') } }
function Invoke-Native($f, [string[]]$a, [switch]$Uni) {
    $ErrorActionPreference = 'Continue'
    Write-Host "  -> $f $($a -join ' ')" -ForegroundColor DarkGray
    $oe = $null; if ($Uni) { try { $oe = [Console]::OutputEncoding; [Console]::OutputEncoding = [Text.Encoding]::Unicode } catch { } }
    try { & $f $a | Out-Host } finally { if ($oe) { try { [Console]::OutputEncoding = $oe } catch { } } }
    Write-Host "  Cod de iesire: $LASTEXITCODE" -ForegroundColor $(if ($LASTEXITCODE -eq 0) { 'Green' } else { 'Yellow' })
}
function Get-PendingReboot {
    $pr = @()
    if (Test-Path "$HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending") { $pr += 'CBS' }
    if (Test-Path "$HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired") { $pr += 'Windows Update' }
    elseif ($(try { (New-Object -ComObject Microsoft.Update.SystemInfo).RebootRequired } catch { $false })) { $pr += 'Windows Update' }
    if ((Get-ItemProperty "$HKLM\SYSTEM\CurrentControlSet\Control\Session Manager" -ErrorAction SilentlyContinue).PendingFileRenameOperations) { $pr += 'fisiere in asteptare' }
    $pr
}
function Test-Win8 { [Environment]::OSVersion.Version -ge (New-Object Version 6, 2) }
function Show-Row($k, $v) { Write-Host ("  {0,-20} {1}" -f $k, $v) }
function Show-SysInfo {
    $os = Get-WmiObject Win32_OperatingSystem; $cs = Get-WmiObject Win32_ComputerSystem; $bi = Get-WmiObject Win32_BIOS
    $cpu = @(Get-WmiObject Win32_Processor)[0]; $nt = Get-ItemProperty "$HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion" -ErrorAction SilentlyContinue
    $boot = $os.ConvertToDateTime($os.LastBootUpTime); $up = (Get-Date) - $boot
    $ver = "$($os.Version)"; if ($nt.DisplayVersion) { $ver += " ($($nt.DisplayVersion))" } elseif ($nt.ReleaseId) { $ver += " ($($nt.ReleaseId))" }
    if ($nt.UBR) { $ver += ", build $($nt.CurrentBuild).$($nt.UBR)" }
    Write-Host "`n--- INFORMATII SISTEM ---" -ForegroundColor Cyan
    Show-Row 'Calculator' "$($cs.Name)  ($(if ($cs.PartOfDomain) { "domeniu $($cs.Domain)" } else { "grup de lucru $($cs.Workgroup)" }))"
    Show-Row 'Utilizator conectat' "$($cs.UserName)"
    Show-Row 'Model' "$($cs.Manufacturer) $($cs.Model)"
    Show-Row 'Numar serie / BIOS' "$($bi.SerialNumber) / $($bi.SMBIOSBIOSVersion)"
    Show-Row 'Sistem de operare' "$($os.Caption) $($os.OSArchitecture)"
    Show-Row 'Versiune' $ver
    Show-Row 'Instalat la' ($os.ConvertToDateTime($os.InstallDate).ToString('dd.MM.yyyy'))
    Show-Row 'Pornit la' ('{0:dd.MM.yyyy HH:mm}  (de {1} z {2} h {3} min)' -f $boot, $up.Days, $up.Hours, $up.Minutes)
    Show-Row 'Procesor' (("$($cpu.Name)" -replace '\s+', ' ').Trim())
    Show-Row 'Memorie RAM' ('{0:N1} GB total, {1:N1} GB liber' -f ($os.TotalVisibleMemorySize / 1MB), ($os.FreePhysicalMemory / 1MB))
    foreach ($d in @(Get-WmiObject Win32_LogicalDisk -Filter 'DriveType=3')) {
        if ($d.Size) { Show-Row "Disc $($d.DeviceID)" ('{0:N1} GB liber din {1:N1} GB ({2:N0}% liber)' -f ($d.FreeSpace / 1GB), ($d.Size / 1GB), ($d.FreeSpace * 100 / $d.Size)) }
    }
    foreach ($n in @(Get-WmiObject Win32_NetworkAdapterConfiguration -Filter 'IPEnabled=TRUE')) {
        Show-Row 'Retea' "$($n.Description)"
        Show-Row '   IP / MAC' "$(@($n.IPAddress | Where-Object { $_ -match '^\d+\.' }) -join ', ')  /  $($n.MACAddress)"
        Show-Row '   Gateway / DNS' "$(@($n.DefaultIPGateway) -join ', ')  /  $(@($n.DNSServerSearchOrder) -join ', ')"
    }
    try {
        $hf = @(Get-WmiObject Win32_QuickFixEngineering | Where-Object { $_.InstalledOn } | Sort-Object { try { [datetime]$_.InstalledOn } catch { [datetime]::MinValue } } -Descending)
        if ($hf.Count) { Show-Row 'Ultima actualizare' "$($hf[0].HotFixID) ($($hf[0].InstalledOn))" }
    } catch { }
    $pr = @(Get-PendingReboot)
    if ($pr) { Write-Host ("  {0,-20} DA ({1})" -f 'Repornire necesara', ($pr -join ', ')) -ForegroundColor Yellow } else { Show-Row 'Repornire necesara' 'nu' }
}
function Invoke-Services {
    $s = @(Get-WmiObject Win32_Service -Filter "StartMode='Auto' AND State<>'Running'" | Sort-Object DisplayName)
    if (!$s) { Write-Host 'Toate serviciile cu pornire automata sunt in executie.' -ForegroundColor Green; return }
    for ($i = 0; $i -lt $s.Count; $i++) { Write-Host ("{0,3} {1,-45} {2,-28} {3}" -f ($i + 1), (Cut $s[$i].DisplayName 45), (Cut $s[$i].Name 28), $s[$i].State) }
    Write-Host 'Nota: unele servicii (pornire intarziata / la cerere) se opresc automat; comportamentul este normal.' -ForegroundColor DarkGray
    foreach ($n in @(Get-Sel (Read-Host 'Servicii de pornit (Enter = inapoi)') $s.Count)) {
        $x = $s[$n - 1]
        try { Start-Service -Name $x.Name -ErrorAction Stop; Write-Host "  [OK] Serviciu pornit: $($x.DisplayName)" -ForegroundColor Green } catch { Write-Host "  [EROARE] $($x.DisplayName): $($_.Exception.Message)" -ForegroundColor Red }
    }
}
function Show-Events {
    $h = 24; $r = "$(Read-Host 'Intervalul analizat, in ore (Enter = 24)')".Trim(); if ($r -match '^\d+$') { $h = [int]$r }
    $since = (Get-Date).AddHours(-$h)
    $ev = @(foreach ($l in 'System', 'Application') { Get-EventLog -LogName $l -EntryType Error -After $since -ErrorAction SilentlyContinue | ForEach-Object { New-Obj @{ L = $l; T = $_.TimeGenerated; S = $_.Source; Id = $_.EventID; M = $_.Message } } })
    if (!$ev) { Write-Host "Nu exista erori in jurnalele System/Application din ultimele $h ore." -ForegroundColor Green; return }
    Write-Host ("{0,5} {1,-11} {2,-28} {3,6} {4,-11} {5}" -f 'Nr', 'Jurnal', 'Sursa', 'ID', 'Ultima', 'Mesaj') -ForegroundColor White
    foreach ($g in @($ev | Group-Object L, S, Id | Sort-Object Count -Descending | Select-Object -First 40)) {
        $last = @($g.Group | Sort-Object T -Descending)[0]
        Write-Host ("{0,4}x {1,-11} {2,-28} {3,6} {4,-11} {5}" -f $g.Count, $last.L, (Cut $last.S 28), $last.Id, $last.T.ToString('dd.MM HH:mm'), (Cut $last.M 70))
    }
    Write-Host "`nTotal: $($ev.Count) erori in ultimele $h ore." -ForegroundColor DarkGray
}
function Invoke-Chk {
    $dl = "$(Read-Host 'Disc (Enter = C)')".Trim().TrimEnd(':'); if (!$dl) { $dl = 'C' }
    if ($dl -notmatch '^[A-Za-z]$') { Write-Host 'Litera de unitate invalida.' -ForegroundColor Yellow; return }
    Invoke-Native (Get-SysPath 'chkdsk.exe') $(if (Test-Win8) { @("$($dl):", '/scan') } else { @("$($dl):") })
    if (Ask "Programati verificarea completa (chkdsk /f) a discului $($dl): la urmatoarea repornire?") { Invoke-Native (Get-SysPath 'fsutil.exe') @('dirty', 'set', "$($dl):") }
}
function Reset-Net {
    Invoke-Native (Get-SysPath 'ipconfig.exe') @('/flushdns')
    Invoke-Native (Get-SysPath 'ipconfig.exe') @('/registerdns')
    if (Ask 'Resetati si Winsock + TCP/IP? (necesita repornire)') {
        Invoke-Native (Get-SysPath 'netsh.exe') @('winsock', 'reset')
        Invoke-Native (Get-SysPath 'netsh.exe') @('int', 'ip', 'reset')
        Write-Host '[ATENTIE] Reporniti calculatorul pentru a finaliza resetarea retelei.' -ForegroundColor Yellow
    }
}
function Reset-Spooler {
    Stop-Service -Name Spooler -Force -ErrorAction SilentlyContinue; Start-Sleep -Seconds 1
    $n = 0
    foreach ($f in @(Get-ChildItem -LiteralPath "$env:windir\System32\spool\PRINTERS" -Force -ErrorAction SilentlyContinue)) { try { Remove-Item -LiteralPath $f.FullName -Recurse -Force -ErrorAction Stop; $n++ } catch { } }
    Start-Service -Name Spooler
    Write-Host "[OK] Serviciul de imprimare a fost repornit; fisiere sterse din coada: $n." -ForegroundColor Green
}
function Reset-WU {
    if (!(Ask 'Confirmati oprirea serviciilor Windows Update si redenumirea SoftwareDistribution si catroot2?')) { return }
    foreach ($s in 'wuauserv', 'bits', 'cryptsvc', 'msiserver') { try { Stop-Service -Name $s -Force -ErrorAction Stop; Write-Log "Serviciu oprit: $s" } catch { Write-Log "[eroare] Serviciul nu a putut fi oprit: $s" } }
    $ts = Get-Date -Format 'yyyyMMddHHmmss'
    foreach ($p in "$env:windir\SoftwareDistribution", (Get-SysPath 'catroot2')) {
        if (Test-Path -LiteralPath $p) { try { [IO.Directory]::Move($p, "$p.old_$ts"); Write-Log "Redenumit: $p -> $p.old_$ts" } catch { Write-Log "[eroare] $p : $($_.Exception.Message)" } }
    }
    foreach ($s in 'cryptsvc', 'bits', 'wuauserv') { try { Start-Service -Name $s -ErrorAction Stop; Write-Log "Serviciu pornit: $s" } catch { Write-Log "[eroare] Serviciul nu a putut fi pornit: $s" } }
    Write-Host '[OK] Componentele Windows Update au fost resetate. Copiile .old_* se pot sterge din modulul Curatare.' -ForegroundColor Green
}
function Invoke-Reboot {
    $r = "$(Read-Host 'Minute pana la repornire (A = anuleaza repornirea programata; Enter = inapoi)')".Trim()
    if ($r -match '^[aA]$') { Invoke-Native (Get-SysPath 'shutdown.exe') @('/a'); return }
    if ($r -notmatch '^\d+$') { return }
    if (!(Ask "Confirmati repornirea calculatorului peste $r min?")) { return }
    Invoke-Native (Get-SysPath 'shutdown.exe') @('/r', '/t', "$([int]$r * 60)", '/c', "Calculatorul va reporni peste $r min pentru lucrari de mentenanta IT. Salvati documentele deschise.")
}
function Invoke-Maint {
    $m = @('Informatii sistem', 'Servicii automate oprite (listare si pornire)', 'Erori din jurnalele de evenimente', 'SFC /scannow - verificarea fisierelor de sistem (durata mare)',
           'DISM RestoreHealth - repararea imaginii Windows (durata mare)', 'DISM - curatarea componentelor WinSxS', 'Verificarea discului (chkdsk)', 'Optimizarea discurilor (defrag / TRIM)',
           'Retea: golirea cache-ului DNS (optional, resetare Winsock/TCP-IP)', 'Imprimare: repornirea serviciului si golirea cozii', 'Windows Update: resetarea componentelor',
           'Politici de grup: actualizare (gpupdate /force)', 'Sincronizarea orei (w32tm)', 'Repornire programata / anulare')
    while ($true) {
        Write-Host "`n--- MENTENANTA ---" -ForegroundColor Cyan
        for ($i = 0; $i -lt $m.Count; $i++) { Write-Host ("{0,3} - {1}" -f ($i + 1), $m[$i]) }
        Write-Host '  0 - Inapoi'
        $o = "$(Read-Host 'Optiune')".Trim()
        if (!$o -or $o -eq '0') { return }
        try {
            switch ($o) {
                '1' { Show-SysInfo }
                '2' { Invoke-Services }
                '3' { Show-Events }
                '4' { Invoke-Native (Get-SysPath 'sfc.exe') @('/scannow') -Uni }
                '5' { Invoke-Native (Get-SysPath 'dism.exe') @('/Online', '/Cleanup-Image', '/RestoreHealth') }
                '6' {
                    $a = @('/Online', '/Cleanup-Image', '/StartComponentCleanup')
                    if (Ask 'Utilizati /ResetBase? (elibereaza mai mult spatiu, dar actualizarile instalate nu mai pot fi dezinstalate)') { $a += '/ResetBase' }
                    Invoke-Native (Get-SysPath 'dism.exe') $a
                }
                '7' { Invoke-Chk }
                '8' {
                    if (Test-Win8) { Invoke-Native (Get-SysPath 'defrag.exe') @('/C', '/O', '/U') }
                    elseif (Ask 'Pe Windows 7, defragmentarea nu recunoaste unitatile SSD. Confirmati ca toate discurile sunt HDD?') { Invoke-Native (Get-SysPath 'defrag.exe') @('/C', '/U') }
                }
                '9' { Reset-Net }
                '10' { Reset-Spooler }
                '11' { Reset-WU }
                '12' { Invoke-Native (Get-SysPath 'gpupdate.exe') $(if ($IsSys) { @('/force', '/target:computer') } else { @('/force') }) }
                '13' { try { Start-Service -Name w32time -ErrorAction Stop } catch { }; Invoke-Native (Get-SysPath 'w32tm.exe') @('/resync'); Write-Host "  Ora sistemului: $(Get-Date -Format 'dd.MM.yyyy HH:mm:ss')" }
                '14' { Invoke-Reboot }
                default { Write-Host 'Optiune invalida. Selectati un numar din meniu.' -ForegroundColor Yellow }
            }
        }
        catch { Write-Host "[EROARE] $($_.Exception.Message)" -ForegroundColor Red }
    }
}

# ================= 7. WINDOWS UPDATE (API Windows Update Agent, merge si sub SYSTEM) =================
$WURes = @{ 0 = 'Neinceput'; 1 = 'In curs'; 2 = 'Reusit'; 3 = 'Finalizat cu erori'; 4 = 'Esuat'; 5 = 'Anulat' }
$WUPhase = @{ 1 = 'pregatire'; 2 = 'descarcare'; 3 = 'verificare' }
$WUErr = @{
    '8024402C' = 'fara conexiune la serverul de actualizari (retea/proxy/WSUS)'; '80244022' = 'serverul de actualizari este indisponibil'; '8024401C' = 'timp de conectare depasit'
    '80072EE2' = 'timp de raspuns al retelei depasit'; '80072EFD' = 'conectarea la server a esuat'; '80070422' = 'serviciul Windows Update este dezactivat'; '8024001E' = 'serviciul se opreste/reporneste'
    '80240016' = 'alt proces instaleaza actualizari acum'; '8024002E' = 'accesul la Windows Update este blocat prin politica'; '80240438' = 'Windows Update blocat (politica/retea)'
    '80070005' = 'acces refuzat'; '80240022' = 'toate actualizarile au esuat'; '8024200D' = 'actualizarea trebuie descarcata din nou'; '80070BC9' = 'este necesara repornirea prealabila'
}
function Format-WUErr($er) {
    $ex = $er.Exception; while ($ex.InnerException) { $ex = $ex.InnerException }
    $h = $(if ($ex -is [Runtime.InteropServices.COMException]) { '{0:X8}' -f $ex.ErrorCode } elseif ("$($er.Exception.Message)" -match '0x([0-9A-Fa-f]{8})') { $Matches[1].ToUpper() } else { '' })
    "$("$($ex.Message)".Trim())$(if ($h) { " [0x$h]" })$(if ($h -and $WUErr[$h]) { " - $($WUErr[$h])" })"
}
function Get-KB($u) { $a = @(for ($i = 0; $i -lt $u.KBArticleIDs.Count; $i++) { "KB$($u.KBArticleIDs.Item($i))" }); if ($a) { $a -join ',' } else { '-' } }
function Get-WUCat($u) { if ($u.Type -eq 2) { 'Driver' } elseif ($u.Categories.Count) { "$($u.Categories.Item(0).Name)" } else { '' } }
function Get-WsusServer {
    $w = Get-ItemProperty "$HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate" -ErrorAction SilentlyContinue
    $a = Get-ItemProperty "$HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" -ErrorAction SilentlyContinue
    if ($a.UseWUServer -eq 1 -and $w.WUServer) { "$($w.WUServer)" }
}
function Start-WUServices {
    foreach ($n in 'wuauserv', 'bits', 'cryptsvc') {
        $s = Get-WmiObject Win32_Service -Filter "Name='$n'"
        if (!$s) { continue }
        if ($s.StartMode -eq 'Disabled') { Set-Service -Name $n -StartupType Manual; Write-Log "Serviciul $n era dezactivat; tipul de pornire a fost setat la Manual." }
        if ($s.State -ne 'Running') { try { Start-Service -Name $n -ErrorAction Stop; Write-Log "Serviciu pornit: $n" } catch { Write-Log "[eroare] Serviciul nu a putut fi pornit: $n" } }
    }
}
# obiect callback pentru BeginDownload/BeginInstall (necesar pentru progres); fara el se lucreaza sincron, actualizare cu actualizare
function Get-WUCallback {
    if ($null -eq $script:WUCb) {
        $script:WUCb = $false
        try {
            if (!('AMWU.Cb' -as [type])) {
                Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace AMWU {
    [ComImport, Guid("8c3f1cdd-6173-4591-aebd-a56a53ca77c1"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    public interface IDownloadProgressChangedCallback { void Invoke(IntPtr job, IntPtr args); }
    [ComImport, Guid("77254866-9f5b-4c8e-b9e2-c77a8530d64b"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    public interface IDownloadCompletedCallback { void Invoke(IntPtr job, IntPtr args); }
    [ComImport, Guid("e01402d5-f8da-43ba-a012-38894bd048f1"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    public interface IInstallationProgressChangedCallback { void Invoke(IntPtr job, IntPtr args); }
    [ComImport, Guid("45f4f6f3-d602-4f98-9a8a-3efa152ad2d3"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    public interface IInstallationCompletedCallback { void Invoke(IntPtr job, IntPtr args); }
    [ComVisible(true)]
    public class Cb : IDownloadProgressChangedCallback, IDownloadCompletedCallback, IInstallationProgressChangedCallback, IInstallationCompletedCallback {
        public void Invoke(IntPtr job, IntPtr args) { }
    }
}
'@
            }
            $script:WUCb = New-Object AMWU.Cb
        } catch { }
    }
    $script:WUCb
}
function Show-WURes($u, $ur, $txt) {
    $c = [int]$ur.ResultCode
    $m = "     $txt $(Get-KB $u): $($WURes[$c])"
    if ($c -ge 4 -or ($ur.HResult -and $c -ne 2)) { $m += ' [0x{0:X8}]' -f $ur.HResult; $h = '{0:X8}' -f $ur.HResult; if ($WUErr[$h]) { $m += " - $($WUErr[$h])" } }
    Write-Host $m -ForegroundColor $(if ($c -eq 2) { 'Green' } elseif ($c -eq 3) { 'Yellow' } else { 'Red' })
}
# $k: D = descarcare, I = instalare. Intoarce Ok/Fail/Reboot
function Invoke-WUJob($o, $coll, $k) {
    $txt = $(if ($k -eq 'D') { 'Descarcare' } else { 'Instalare' })
    $st = New-Obj @{ Ok = 0; Fail = 0; Reboot = $false }
    $cb = Get-WUCallback
    if ($cb) {
        try {
            $job = $(if ($k -eq 'D') { $o.BeginDownload($cb, $cb, $null) } else { $o.BeginInstall($cb, $cb, $null) })
            $lm = ''; $lt = [datetime]::MinValue
            while (!$job.IsCompleted) {
                Start-Sleep -Milliseconds 700
                try {
                    $p = $job.GetProgress(); $i = [int]$p.CurrentUpdateIndex
                    $kb = $(if ($i -lt $coll.Count) { Get-KB $coll.Item($i) } else { '' })
                    $m = $(if ($k -eq 'D') { '{0} {1,3}% | [{2}/{3}] {4} {5}: {6} / {7}' -f $txt, $p.PercentComplete, ($i + 1), $coll.Count, $kb, $WUPhase[[int]$p.CurrentUpdateDownloadPhase], (Format-Size $p.CurrentUpdateBytesDownloaded), (Format-Size $p.CurrentUpdateBytesToDownload) }
                           else { '{0} {1,3}% | [{2}/{3}] {4}: {5}%' -f $txt, $p.PercentComplete, ($i + 1), $coll.Count, $kb, $p.CurrentUpdatePercentComplete })
                    if ($m -ne $lm -and ((Get-Date) - $lt).TotalSeconds -ge 3) { Write-Host "  $m"; $lm = $m; $lt = Get-Date }
                } catch { }
            }
            $r = $(if ($k -eq 'D') { $o.EndDownload($job) } else { $o.EndInstall($job) })
            for ($i = 0; $i -lt $coll.Count; $i++) { $ur = $r.GetUpdateResult($i); Show-WURes $coll.Item($i) $ur $txt; if (@(2, 3) -contains [int]$ur.ResultCode) { $st.Ok++ } else { $st.Fail++ } }
            if ($k -eq 'I') { $st.Reboot = [bool]$r.RebootRequired }
            return $st
        }
        catch { Write-Host "  [ATENTIE] Afisarea progresului nu este disponibila ($(Format-WUErr $_)); actualizarile se proceseaza individual." -ForegroundColor DarkGray; $st = New-Obj @{ Ok = 0; Fail = 0; Reboot = $false } }
    }
    for ($i = 0; $i -lt $coll.Count; $i++) {
        $u = $coll.Item($i); $one = New-Object -ComObject Microsoft.Update.UpdateColl; [void]$one.Add($u)
        Write-Host ("  [{0}/{1}] {2} {3} ({4}) - {5}" -f ($i + 1), $coll.Count, $txt, (Get-KB $u), (Format-Size $u.MaxDownloadSize), (Cut $u.Title 70))
        $o.Updates = $one
        try {
            $r = $(if ($k -eq 'D') { $o.Download() } else { $o.Install() }); $ur = $r.GetUpdateResult(0); Show-WURes $u $ur $txt
            if (@(2, 3) -contains [int]$ur.ResultCode) { $st.Ok++ } else { $st.Fail++ }
            if ($k -eq 'I' -and $r.RebootRequired) { $st.Reboot = $true }
        }
        catch { Write-Host "     [EROARE] $(Format-WUErr $_)" -ForegroundColor Red; $st.Fail++ }
    }
    $st
}
function Search-WU($q, $src) {
    $ses = New-Object -ComObject Microsoft.Update.Session; $ses.ClientApplicationID = 'ManagerPC'
    $se = $ses.CreateUpdateSearcher()
    if ($src -eq '2') { $se.ServerSelection = 2 }
    elseif ($src -eq '3') {
        try {
            $sm = New-Object -ComObject Microsoft.Update.ServiceManager; $sm.ClientApplicationID = 'ManagerPC'
            [void]$sm.AddService2('7971f918-a847-4430-9279-4a52d1efe18d', 7, ''); $se.ServerSelection = 3; $se.ServiceID = '7971f918-a847-4430-9279-4a52d1efe18d'
        }
        catch { Write-Host "  [ATENTIE] Microsoft Update nu a putut fi activat: $(Format-WUErr $_). Se utilizeaza sursa implicita." -ForegroundColor Yellow }
    }
    Write-Host 'Se cauta actualizari (operatiunea poate dura cateva minute)...' -ForegroundColor Cyan
    $res = $se.Search($q)
    New-Obj @{ Ses = $ses; U = @(for ($i = 0; $i -lt $res.Updates.Count; $i++) { $res.Updates.Item($i) }) }
}
function Show-WUList($up) {
    $cw = 60; try { $cw = [math]::Max(30, $Host.UI.RawUI.WindowSize.Width - 58) } catch { }
    $f = "{0,3} {1,-14} {2,10} {3,-24} {4}"
    Write-Host ($f -f '#', 'KB', 'Dimensiune', 'Categorie', 'Titlu') -ForegroundColor White
    for ($i = 0; $i -lt $up.Count; $i++) {
        $u = $up[$i]
        Write-Host ($f -f ($i + 1), (Cut (Get-KB $u) 14), (Format-Size $u.MaxDownloadSize), (Cut (Get-WUCat $u) 24), (Cut $u.Title $cw)) -ForegroundColor $(if ("$($u.MsrcSeverity)" -eq 'Critical') { 'Yellow' } else { 'Gray' })
    }
    $tot = [decimal]0; foreach ($u in $up) { $tot += $u.MaxDownloadSize }
    Write-Host ("`nTotal: {0} actualizari, maxim {1} de descarcat. Cu galben: actualizari critice." -f $up.Count, (Format-Size $tot)) -ForegroundColor DarkGray
}
function Invoke-WUInstall {
    Start-WUServices
    $pr = @(Get-PendingReboot)
    if ($pr) {
        Write-Host "[ATENTIE] Exista modificari in asteptarea repornirii ($($pr -join ', ')). Unele actualizari se pot instala doar dupa repornire." -ForegroundColor Yellow
        if (!(Ask 'Continuati cautarea?')) { return }
    }
    $ws = Get-WsusServer
    Write-Host " Sursa:  1 - $(if ($ws) { "WSUS ($ws)" } else { 'Windows Update' }) [implicit]   2 - Windows Update online$(if ($ws) { ' (ocoleste WSUS)' })   3 - Microsoft Update (si Office, alte produse MS)"
    $src = "$(Read-Host 'Sursa (Enter = 1)')".Trim()
    $q = "IsInstalled=0 and IsHidden=0$(if (!(Ask 'Includeti driverele?')) { " and Type='Software'" })"
    try { $s = Search-WU $q $src } catch { Write-Host "  [EROARE] Cautarea actualizarilor a esuat: $(Format-WUErr $_)" -ForegroundColor Red; return }
    $up = $s.U
    if (!$up.Count) { Write-Host '[OK] Sistemul este actualizat; nu exista actualizari disponibile.' -ForegroundColor Green; return }
    Show-WUList $up
    $t = "$(Read-Host 'Actualizari de instalat (ex.: 1,3 | 2-5 | A = toate; H 2,4 = ascunde; Enter = inapoi)')".Trim()
    if ($t -match '^[hH]\s*(.+)$') {
        foreach ($n in @(Get-Sel $Matches[1] $up.Count)) { try { $up[$n - 1].IsHidden = $true; Write-Host "  [OK] Actualizare ascunsa: $(Get-KB $up[$n - 1])" -ForegroundColor Green } catch { Write-Host "  [EROARE] $(Format-WUErr $_)" -ForegroundColor Red } }
        return
    }
    $idx = @(if ($t -match '^[aA]$') { 1..$up.Count } else { Get-Sel $t $up.Count })
    if (!$idx) { return }
    $sel = New-Object -ComObject Microsoft.Update.UpdateColl
    foreach ($n in $idx) { $u = $up[$n - 1]; if (!$u.EulaAccepted) { try { $u.AcceptEula() } catch { } }; [void]$sel.Add($u) }
    $dl = New-Object -ComObject Microsoft.Update.UpdateColl
    for ($i = 0; $i -lt $sel.Count; $i++) { if (!$sel.Item($i).IsDownloaded) { [void]$dl.Add($sel.Item($i)) } }
    if ($dl.Count) {
        Write-Host "`nSe descarca $($dl.Count) actualizari..." -ForegroundColor Cyan
        $d = $s.Ses.CreateUpdateDownloader(); $d.Updates = $dl; try { $d.Priority = 3 } catch { }
        [void](Invoke-WUJob $d $dl 'D')
    }
    $ins = New-Object -ComObject Microsoft.Update.UpdateColl
    for ($i = 0; $i -lt $sel.Count; $i++) { $u = $sel.Item($i); if ($u.IsDownloaded) { [void]$ins.Add($u) } else { Write-Host "  [ATENTIE] Descarcare nereusita, actualizare omisa: $(Get-KB $u) $(Cut $u.Title 60)" -ForegroundColor Yellow } }
    if (!$ins.Count) { Write-Host '[ATENTIE] Nu exista actualizari pregatite pentru instalare.' -ForegroundColor Yellow; return }
    $in = $s.Ses.CreateUpdateInstaller()
    if ($in.IsBusy) { Write-Host '[ATENTIE] Un alt proces instaleaza actualizari. Reincercati mai tarziu.' -ForegroundColor Yellow; return }
    $in.Updates = $ins; $in.AllowSourcePrompts = $false; try { $in.ForceQuiet = $true } catch { }
    Write-Host "`nSe instaleaza $($ins.Count) actualizari (nu inchideti consola)..." -ForegroundColor Cyan
    $r = Invoke-WUJob $in $ins 'I'
    Write-Host ("`nRezultat: {0} instalate, {1} esuate." -f $r.Ok, $r.Fail) -ForegroundColor $(if ($r.Fail) { 'Yellow' } else { 'Green' })
    if ($r.Reboot -or @(Get-PendingReboot).Count) {
        Write-Host '[ATENTIE] Este necesara repornirea pentru finalizarea actualizarilor.' -ForegroundColor Yellow
        if (Ask 'Reporniti acum? (utilizatorul este avertizat cu 1 minut inainte)') { Invoke-Native (Get-SysPath 'shutdown.exe') @('/r', '/t', '60', '/c', 'Calculatorul va reporni peste 1 minut pentru finalizarea actualizarilor Windows. Salvati documentele.') }
        else { Write-Host '  Repornirea se poate programa din Mentenanta, optiunea 14.' -ForegroundColor DarkGray }
    }
}
function Invoke-WUHidden {
    Start-WUServices
    try { $s = Search-WU 'IsInstalled=0 and IsHidden=1' '' } catch { Write-Host "  [EROARE] $(Format-WUErr $_)" -ForegroundColor Red; return }
    if (!$s.U.Count) { Write-Host 'Nu exista actualizari ascunse.' -ForegroundColor Yellow; return }
    Show-WUList $s.U
    foreach ($n in @(Get-Sel (Read-Host 'Actualizari de reafisat (Enter = inapoi)') $s.U.Count)) {
        try { $s.U[$n - 1].IsHidden = $false; Write-Host "  [OK] Actualizare reafisata: $(Get-KB $s.U[$n - 1])" -ForegroundColor Green } catch { Write-Host "  [EROARE] $(Format-WUErr $_)" -ForegroundColor Red }
    }
}
function Show-WUHistory {
    $se = (New-Object -ComObject Microsoft.Update.Session).CreateUpdateSearcher()
    $n = $se.GetTotalHistoryCount()
    if (!$n) { Write-Host 'Istoricul de actualizari este gol.' -ForegroundColor Yellow; return }
    $def = Ask 'Excludeti actualizarile de definitii (Defender / Security Intelligence)?'
    $h = $se.QueryHistory(0, [math]::Min($n, 300))
    $L = @(for ($i = 0; $i -lt $h.Count; $i++) {
        $e = $h.Item($i)
        if (!$e.Title -or ($def -and $e.Title -match 'Security Intelligence|Definition Update|KB2267602|KB2461484|KB4052623|KB890830')) { continue }
        $e
    })
    $L = @($L | Select-Object -First 40)
    $f = "{0,-16} {1,-12} {2,-12} {3}"
    Write-Host ($f -f 'Data', 'Operatiune', 'Rezultat', 'Titlu') -ForegroundColor White
    foreach ($e in $L) {
        $c = [int]$e.ResultCode
        $m = $f -f $e.Date.ToLocalTime().ToString('dd.MM.yyyy HH:mm'), $(if ($e.Operation -eq 2) { 'Dezinstalare' } else { 'Instalare' }), $WURes[$c], (Cut $e.Title 90)
        if ($c -ge 4) { $m += ' [0x{0:X8}]' -f $e.HResult }
        Write-Host $m -ForegroundColor $(if ($c -eq 2) { 'Gray' } elseif ($c -eq 3) { 'Yellow' } else { 'Red' })
    }
}
function Invoke-WUUninstall {
    $hf = @(Get-WmiObject Win32_QuickFixEngineering | Sort-Object { try { [datetime]$_.InstalledOn } catch { [datetime]::MinValue } } -Descending | Select-Object -First 30)
    for ($i = 0; $i -lt $hf.Count; $i++) { Write-Host ("{0,3} {1,-12} {2,-22} {3}" -f ($i + 1), $hf[$i].HotFixID, (Cut $hf[$i].Description 22), $hf[$i].InstalledOn) }
    $s = "$(Read-Host 'Numar din lista sau cod KB (ex.: KB5034441; Enter = inapoi)')".Trim()
    $kb = $(if ($s -match '^\d{1,3}$' -and [int]$s -ge 1 -and [int]$s -le $hf.Count) { "$($hf[[int]$s - 1].HotFixID)" -replace '\D', '' } elseif ($s -match '^(?:KB)?(\d{6,8})$') { $Matches[1] })
    if (!$kb) { return }
    if (!(Ask "Confirmati dezinstalarea KB$($kb)?")) { return }
    Write-Host 'Se dezinstaleaza (operatiunea poate dura cateva minute)...' -ForegroundColor Cyan
    Invoke-Native (Get-SysPath 'wusa.exe') @('/uninstall', "/kb:$kb", '/quiet', '/norestart')
    switch ($LASTEXITCODE) {
        0 { Write-Host '[OK] Actualizarea a fost dezinstalata.' -ForegroundColor Green }
        3010 { Write-Host '[OK] Actualizarea a fost dezinstalata; este necesara repornirea.' -ForegroundColor Green }
        2359303 { Write-Host '[ATENTIE] Actualizarea nu este instalata.' -ForegroundColor Yellow }
        default { Write-Host '[ATENTIE] Actualizarea nu a putut fi dezinstalata cu wusa. Actualizarile cumulative combinate cu SSU (Windows 10/11 recente) se elimina cu DISM /Remove-Package.' -ForegroundColor Yellow }
    }
}
function Invoke-WU {
    while ($true) {
        $nt = Get-ItemProperty "$HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion" -ErrorAction SilentlyContinue
        $pr = @(Get-PendingReboot); $ws = Get-WsusServer
        Write-Host "`n--- WINDOWS UPDATE ---" -ForegroundColor Cyan
        Write-Host ("  {0} {1}, build {2}.{3}" -f $nt.ProductName, $(if ($nt.DisplayVersion) { $nt.DisplayVersion } else { $nt.ReleaseId }), $nt.CurrentBuild, $nt.UBR) -ForegroundColor DarkGray
        Write-Host "  Sursa actualizari: $(if ($ws) { "WSUS $ws" } else { 'Windows Update (Microsoft)' })" -ForegroundColor DarkGray
        Write-Host "  Repornire necesara: $(if ($pr) { "DA ($($pr -join ', '))" } else { 'nu' })" -ForegroundColor $(if ($pr) { 'Yellow' } else { 'DarkGray' })
        Write-Host ' 1 - Cautare si instalare actualizari'
        Write-Host ' 2 - Istoricul actualizarilor'
        Write-Host ' 3 - Actualizari ascunse (reafisare)'
        Write-Host ' 4 - Dezinstalarea unei actualizari (KB)'
        Write-Host ' 5 - Resetarea componentelor Windows Update (la erori de cautare sau instalare)'
        Write-Host ' 0 - Inapoi'
        $o = "$(Read-Host 'Optiune')".Trim()
        if (!$o -or $o -eq '0') { return }
        try { switch ($o) { '1' { Invoke-WUInstall } '2' { Show-WUHistory } '3' { Invoke-WUHidden } '4' { Invoke-WUUninstall } '5' { Reset-WU } default { Write-Host 'Optiune invalida. Selectati un numar din meniu.' -ForegroundColor Yellow } } }
        catch { Write-Host "[EROARE] $(Format-WUErr $_)" -ForegroundColor Red }
    }
}

# ================= MENIU PRINCIPAL =================
$IsAdm = (New-Object Security.Principal.WindowsPrincipal ([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (!$IsAdm) { Write-Host '[ATENTIE] Scriptul nu ruleaza cu drepturi de administrator; majoritatea operatiunilor vor esua.' -ForegroundColor Yellow }
if ($env:PROCESSOR_ARCHITEW6432) { Write-Host '[ATENTIE] PowerShell ruleaza pe 32 de biti; unele date din registru pot lipsi. Utilizati versiunea pe 64 de biti.' -ForegroundColor Yellow }
$Empty = 0   # raspunsuri goale consecutive: fara consola interactiva, Read-Host intoarce la nesfarsit text gol

try {
    while ($true) {
        $ln = '=' * 62
        Write-Host "`n$ln" -ForegroundColor Cyan
        Write-Host '  MANAGER PC - Administrare si mentenanta Windows' -ForegroundColor Cyan
        Write-Host "  Calculator: $env:COMPUTERNAME | Cont: $(if ($IsSys) { 'SYSTEM' } else { $env:USERNAME })" -ForegroundColor DarkGray
        Write-Host $ln -ForegroundColor Cyan
        Write-Host '  1 - Programe la pornire (autorun)'
        Write-Host '  2 - Aplicatii instalate'
        Write-Host '  3 - Restaurarea elementelor de pornire'
        Write-Host '  4 - Extensii de browser'
        Write-Host '  5 - Curatare (fisiere temporare, cache)'
        Write-Host '  6 - Mentenanta si diagnosticare'
        Write-Host '  7 - Windows Update'
        Write-Host '  0 - Iesire'
        $op = "$(Read-Host 'Optiune')".Trim()
        if ($op -eq '0') { break }
        if (!$op) {
            if (++$Empty -ge 5) { Write-Host '[ATENTIE] Nu s-a primit nicio optiune. Rulati scriptul intr-o consola interactiva.' -ForegroundColor Yellow; break }
            continue
        }
        $Empty = 0
        try { switch ($op) { '1' { Invoke-Autorun } '2' { Invoke-Apps } '3' { Invoke-Restore } '4' { Invoke-Browsers } '5' { Invoke-Clean } '6' { Invoke-Maint } '7' { Invoke-WU } default { Write-Host 'Optiune invalida. Selectati un numar din meniu.' -ForegroundColor Yellow } } }
        catch { Write-Host "[EROARE] $($_.Exception.Message)" -ForegroundColor Red }
        finally { Dismount-Hives }
    }
}
finally { Dismount-Hives }
