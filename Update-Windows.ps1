<#
.SYNOPSIS
    Detecteaza sistemul de operare si instaleaza actualizarile Windows si driverele disponibile.

.DESCRIPTION
    - Afiseaza sistemul de operare, editia, versiunea si compilarea inainte de orice operatiune.
    - Instaleaza, prin serviciul Windows Update, actualizarile de sistem si driverele, inclusiv cele optionale.
    - Porneste temporar serviciile Windows Update dezactivate si le readuce la final la starea initiala.
    - Are doua moduri: automat (implicit, fara intrebari) si cu confirmare (-Interactive).
    - NU reporneste calculatorul, in afara de cazul in care se cere explicit (-Reboot sau confirmare).
    - Nu instaleaza implicit: versiuni noi de Windows (upgrade), firmware/BIOS si actualizari de previzualizare.

.PARAMETER Interactive
    Afiseaza actualizarile gasite si solicita confirmarea instalarii si a repornirii.
    Fara acest parametru, scriptul ruleaza automat, fara intrebari (pentru grupuri de calculatoare).
.PARAMETER CheckOnly
    Doar cauta si afiseaza actualizarile; nu descarca si nu instaleaza nimic.
.PARAMETER NoDrivers
    Nu instaleaza drivere.
.PARAMETER IncludeFirmware
    Include firmware/BIOS. ATENTIE: BitLocker poate solicita cheia de recuperare.
.PARAMETER IncludeUpgrade
    Include versiunile noi de Windows. ATENTIE: operatiune de durata.
.PARAMETER Online
    Cauta direct pe serverele Microsoft, ocolind WSUS.
.PARAMETER Reboot
    Reporneste calculatorul, daca este necesar, cu o avertizare de 5 minute. ATENTIE: vizibil pentru utilizator.

.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Update-Windows.ps1
.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Update-Windows.ps1 -Interactive

.NOTES
    Cerinte   : Windows 10 / Server 2016 sau mai nou, Windows PowerShell 5.1, administrator sau SYSTEM.
    Jurnal    : %windir%\Logs\ScripturiIT\windows_update.log
    Cod iesire: 0 = actualizat / nu este necesar; 1 = eroare; 2 = sistem neacceptat; 3 = alta instalare in curs;
                10 = actualizari disponibile (-CheckOnly); 3010 = instalat, este necesara repornirea.
#>
[CmdletBinding()]
param(
    [switch]$Interactive,
    [switch]$CheckOnly,
    [switch]$NoDrivers,
    [switch]$IncludeFirmware,
    [switch]$IncludeUpgrade,
    [switch]$Online,
    [switch]$Reboot
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$LogDir = Join-Path $env:windir 'Logs\ScripturiIT'
$LogFile = $null
$MaxRounds = 3
$MinFreeGB = 10
$UpgradeCategory = '3689bdc8-b205-4af4-8d4a-a63924c5e9d5'
$ResultText = @{ 0 = 'neinceput'; 1 = 'in curs'; 2 = 'reusit'; 3 = 'reusit, cu erori'; 4 = 'esuat'; 5 = 'anulat' }
$ErrorText = @{
    '8024402C' = 'fara conexiune la serverul de actualizari'; '80072EE2' = 'timp de raspuns al retelei depasit'; '80072EFD' = 'conectarea la server a esuat'
    '80070422' = 'serviciul Windows Update este dezactivat'; '8024002E' = 'accesul la Windows Update este blocat prin politica'; '80240438' = 'Windows Update este blocat (politica/retea)'
    '80240016' = 'alta instalare este in curs'; '80070005' = 'acces refuzat'; '80070070' = 'spatiu insuficient pe disc'; '80070BC9' = 'este necesara repornirea prealabila'
}

# ---------- functii comune ----------
function Write-Log([string]$Level, [string]$Text) {
    $line = "[$Level] $Text"
    $color = switch ($Level) { 'OK' { 'Green' } 'ATENTIE' { 'Yellow' } 'EROARE' { 'Red' } default { 'Cyan' } }
    Write-Host $line -ForegroundColor $color
    if ($script:LogFile) { try { Add-Content -LiteralPath $script:LogFile -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $line" } catch { } }
}

# numai un raspuns explicit D/DA confirma; lipsa consolei sau Enter inseamna refuz
function Confirm-Step([string]$Question) {
    $answer = ''
    try { $answer = Read-Host "$Question [D/N]" } catch { }
    [bool]("$answer".Trim() -match '^(d|da|y|yes)$')
}

function Test-Admin {
    (New-Object Security.Principal.WindowsPrincipal ([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Format-Error($Err) {
    $ex = $Err.Exception
    while ($ex.InnerException) { $ex = $ex.InnerException }
    $h = '{0:X8}' -f $ex.HResult
    # codurile 8013xxxx sunt erori generice .NET, fara valoare pentru operator
    "$("$($ex.Message)".Trim())$(if ($h -notlike '8013*') { " [0x$h]" })$(if ($ErrorText[$h]) { " - $($ErrorText[$h])" })"
}

function Format-MB([double]$Bytes) { if ($Bytes -ge 1GB) { '{0:N1} GB' -f ($Bytes / 1GB) } else { '{0:N0} MB' -f ($Bytes / 1MB) } }
function Cut([string]$s, [int]$n) { if ($s.Length -gt $n) { $s.Substring(0, $n - 2) + '..' } else { $s } }

# ---------- sistemul de operare ----------
function Get-OSInfo {
    $os = Get-CimInstance Win32_OperatingSystem
    $nt = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    $server = $os.ProductType -ne 1
    $build = [int]$os.BuildNumber
    # in registru, Windows 11 apare tot ca Windows 10; numarul de compilare este decisiv
    $family = $(if ($server) { switch ($build) { { $_ -ge 26100 } { 'Windows Server 2025 sau mai nou'; break } { $_ -ge 20348 } { 'Windows Server 2022'; break } { $_ -ge 17763 } { 'Windows Server 2019'; break } default { 'Windows Server 2016' } } }
        elseif ($build -ge 22000) { 'Windows 11' } else { 'Windows 10' })
    [pscustomobject]@{
        Family = $family; Caption = "$($os.Caption)"; Edition = "$($nt.EditionID)"; Server = $server; Build = $build
        Release = $(if ($nt.DisplayVersion) { "$($nt.DisplayVersion)" } else { "$($nt.ReleaseId)" }); UBR = "$($nt.UBR)"
        Arch = $(if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE })
        Supported = ([version]$os.Version).Major -ge 10 -and $build -ge 10240
    }
}

function Get-FreeGB { [math]::Round((Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$env:SystemDrive'").FreeSpace / 1GB, 1) }

function Test-PendingReboot {
    (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') -or
    (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired')
}

function Get-Wsus {
    $w = Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' -ErrorAction SilentlyContinue
    $a = Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' -ErrorAction SilentlyContinue
    if ($a.UseWUServer -eq 1 -and $w.WUServer) { "$($w.WUServer)" }
}

# ---------- serviciile Windows Update ----------
# porneste serviciile dezactivate si intoarce lista celor care trebuie readuse la starea initiala
function Enable-WUServices {
    foreach ($n in 'wuauserv', 'bits', 'cryptsvc') {
        $s = Get-CimInstance Win32_Service -Filter "Name='$n'"
        if (-not $s) { continue }
        if ($s.StartMode -eq 'Disabled') {
            Set-Service -Name $n -StartupType Manual
            Write-Log 'ATENTIE' "Serviciul $n era dezactivat; a fost activat temporar."
            $n
        }
    }
}

function Restore-WUServices($Names) {
    foreach ($n in @($Names | Where-Object { $_ })) {
        try { Set-Service -Name $n -StartupType Disabled; Stop-Service -Name $n -Force -ErrorAction SilentlyContinue; Write-Log 'INFO' "Serviciul $n a fost readus la starea initiala (dezactivat)." }
        catch { Write-Log 'ATENTIE' "Serviciul $n nu a putut fi readus la starea initiala." }
    }
}

# ---------- Windows Update Agent ----------
function Get-WUSession {
    if (-not $script:WUSession) { $script:WUSession = New-Object -ComObject Microsoft.Update.Session; $script:WUSession.ClientApplicationID = 'ScripturiIT' }
    $script:WUSession
}

function Search-WU([string]$Criteria) {
    $se = (Get-WUSession).CreateUpdateSearcher()
    if ($Online) { $se.ServerSelection = 2 }
    $r = $se.Search($Criteria)
    for ($i = 0; $i -lt $r.Updates.Count; $i++) { $r.Updates.Item($i) }
}

function Test-InstallerBusy { (Get-WUSession).CreateUpdateInstaller().IsBusy }

function New-Single($Update) { $c = New-Object -ComObject Microsoft.Update.UpdateColl; [void]$c.Add($Update); , $c }

function Invoke-WUDownload($Update) {
    $d = (Get-WUSession).CreateUpdateDownloader()
    $d.Updates = New-Single $Update
    try { $d.Priority = 3 } catch { }
    $r = $d.Download().GetUpdateResult(0)
    [pscustomobject]@{ Code = [int]$r.ResultCode; HResult = [int]$r.HResult; Reboot = $false }
}

function Invoke-WUInstall($Update) {
    $n = (Get-WUSession).CreateUpdateInstaller()
    $n.Updates = New-Single $Update
    $n.AllowSourcePrompts = $false
    try { $n.ForceQuiet = $true } catch { }
    $x = $n.Install(); $r = $x.GetUpdateResult(0)
    [pscustomobject]@{ Code = [int]$r.ResultCode; HResult = [int]$r.HResult; Reboot = [bool]($x.RebootRequired -or $r.RebootRequired) }
}

function Get-KB($Update) {
    $k = @(for ($i = 0; $i -lt $Update.KBArticleIDs.Count; $i++) { "KB$($Update.KBArticleIDs.Item($i))" })
    if ($k.Count) { $k -join ',' } else { '-' }
}

function Get-CategoryIds($Update) { @(for ($i = 0; $i -lt $Update.Categories.Count; $i++) { "$($Update.Categories.Item($i).CategoryID)" }) }

# ce se instaleaza: $null = da, altfel motivul excluderii
function Get-SkipReason($Update) {
    if ([int]$Update.Type -eq 2) {
        if ($NoDrivers) { return 'drivere excluse' }
        if (-not $IncludeFirmware -and ("$($Update.DriverClass)" -match 'firmware' -or "$($Update.Title)" -match '\b(firmware|BIOS|UEFI)\b')) { return 'firmware/BIOS' }
    }
    elseif (-not $IncludeUpgrade -and (Get-CategoryIds $Update) -contains $UpgradeCategory) { return 'versiune noua de Windows' }
    if ($Update.InstallationBehavior.CanRequestUserInput) { return 'necesita interactiune' }
    $null
}

# actualizarile eligibile, fara duplicate si fara cele deja incercate
function Find-Updates($Tried) {
    $q = @("IsInstalled=0 and IsHidden=0 and Type='Software' and BrowseOnly=0")
    if (-not $NoDrivers) { $q += "(IsInstalled=0 and IsHidden=0 and Type='Driver') or (IsInstalled=0 and IsHidden=0 and Type='Driver' and DeploymentAction='OptionalInstallation')" }
    $seen = @{}; $first = $true
    foreach ($c in $q) {
        try { $found = @(Search-WU $c) }
        catch {
            # driverele pot sa nu fie disponibile (de exemplu, in WSUS); actualizarile de sistem sunt obligatorii
            if ($first) { throw }
            Write-Log 'ATENTIE' "Driverele nu au putut fi cautate: $(Format-Error $_)"; $found = @()
        }
        $first = $false
        foreach ($u in $found) {
            $id = "$($u.Identity.UpdateID)"
            if ($seen[$id] -or $Tried[$id]) { continue }
            $seen[$id] = $true
            $why = Get-SkipReason $u
            if ($why) { $Tried[$id] = $true; Write-Log 'INFO' "Omis ($why): $(Cut "$($u.Title)" 100)" } else { $u }
        }
    }
}

function Show-Updates($List) {
    $sum = 0.0
    foreach ($u in $List) {
        $sum += [double]$u.MaxDownloadSize
        Write-Log 'INFO' ('  {0,-9} {1,-10} {2}' -f $(if ([int]$u.Type -eq 2) { 'Driver' } else { 'Sistem' }), (Get-KB $u), (Cut "$($u.Title)" 100))
    }
    Write-Log 'INFO' "Total: $(@($List).Count) actualizari, cel mult $(Format-MB $sum) de descarcat."
}

function Install-Updates($List, $State) {
    $n = 0; $count = @($List).Count
    foreach ($u in $List) {
        $n++; $State.Tried["$($u.Identity.UpdateID)"] = $true
        $name = "$(Get-KB $u) $(Cut "$($u.Title)" 80)"
        try {
            if (-not $u.EulaAccepted) { $u.AcceptEula() }
            if (-not $u.IsDownloaded) {
                Write-Log 'INFO' "[$n/$count] Se descarca: $name"
                $r = Invoke-WUDownload $u
                if ($r.Code -ne 2 -and $r.Code -ne 3) { throw (New-Object Exception ("descarcare: $($ResultText[$r.Code]) [0x{0:X8}] {1}" -f $r.HResult, $ErrorText['{0:X8}' -f $r.HResult])) }
            }
            Write-Log 'INFO' "[$n/$count] Se instaleaza: $name"
            $r = Invoke-WUInstall $u
            if ($r.Reboot) { $State.Reboot = $true }
            if ($r.Code -eq 2 -or $r.Code -eq 3) { $State.Ok++; Write-Log 'OK' "$($ResultText[$r.Code]): $name" }
            else { $State.Fail++; Write-Log 'EROARE' ("$($ResultText[$r.Code]): $name [0x{0:X8}] {1}" -f $r.HResult, $ErrorText['{0:X8}' -f $r.HResult]) }
        }
        catch { $State.Fail++; Write-Log 'EROARE' "$name - $(Format-Error $_)" }
    }
}

function Start-Reboot {
    & (Join-Path $env:windir 'System32\shutdown.exe') /r /t 300 /c 'Calculatorul va reporni peste 5 minute pentru finalizarea actualizarilor Windows. Salvati documentele deschise.'
    if ($LASTEXITCODE -eq 0) { Write-Log 'ATENTIE' 'Calculatorul reporneste peste 5 minute (anulare: shutdown /a).' } else { Write-Log 'EROARE' "Repornirea nu a putut fi programata (cod $LASTEXITCODE)." }
}

function Invoke-Main {
    # 1. sistemul de operare, inaintea oricarei operatiuni
    $os = Get-OSInfo
    Write-Log 'INFO' "Sistem de operare: $($os.Family) ($($os.Edition), $($os.Arch))"
    Write-Log 'INFO' "Versiune curenta: $($os.Release), compilare $($os.Build).$($os.UBR)"
    if (-not $os.Supported) { Write-Log 'ATENTIE' 'Acest sistem de operare nu este acceptat de script.'; return 2 }
    $ws = Get-Wsus
    Write-Log 'INFO' "Sursa actualizarilor: $(if ($Online) { 'servere Microsoft' } elseif ($ws) { "WSUS ($ws)" } else { 'Windows Update' })"
    if (Test-PendingReboot) { Write-Log 'ATENTIE' 'O repornire anterioara este in asteptare; unele actualizari se pot instala doar dupa aceasta.' }

    $restore = @(); $state = [pscustomobject]@{ Ok = 0; Fail = 0; Reboot = $false; Tried = @{} }
    $mutex = $null; $owned = $false
    try {
        if (-not $CheckOnly) {
            if (-not (Test-Admin)) { throw 'Sunt necesare drepturi de administrator sau SYSTEM.' }
            $mutex = New-Object Threading.Mutex $false, 'Global\ScripturiIT_WindowsUpdate'
            try { $owned = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $owned = $true }
            if (-not $owned) { Write-Log 'ATENTIE' 'Scriptul ruleaza deja pe acest calculator.'; return 3 }
            $free = Get-FreeGB
            if ($free -lt $MinFreeGB) { throw "Spatiu insuficient pe $env:SystemDrive ($free GB liberi, minimum $MinFreeGB GB)." }
            $restore = @(Enable-WUServices)
        }

        # 2. cautare si instalare; unele actualizari apar abia dupa instalarea altora
        for ($round = 1; $round -le $MaxRounds; $round++) {
            Write-Log 'INFO' 'Se cauta actualizari si drivere (operatiunea poate dura cateva minute)...'
            $list = @(Find-Updates $state.Tried)
            if (-not $list.Count) { break }
            Show-Updates $list
            if ($CheckOnly) { Write-Log 'ATENTIE' 'Sunt disponibile actualizari.'; return 10 }
            if ($Interactive -and -not (Confirm-Step "Instalati aceste $($list.Count) actualizari?")) {
                if ($round -eq 1) { Write-Log 'INFO' 'Operatiune anulata. Nu s-a instalat nimic.'; return 0 }
                break
            }
            if (Test-InstallerBusy) {
                Write-Log 'ATENTIE' 'O alta instalare este in curs; reincercati mai tarziu.'
                if ($round -eq 1) { return 3 } else { break }
            }
            Install-Updates $list $state
            if ($state.Reboot) { break }
        }
    }
    finally {
        Restore-WUServices $restore
        if ($mutex) { if ($owned) { $mutex.ReleaseMutex() }; $mutex.Dispose() }
    }

    # 3. rezultat
    if ($CheckOnly -or (-not $state.Ok -and -not $state.Fail)) { Write-Log 'OK' 'Nu exista actualizari de instalat.' }
    else { Write-Log $(if ($state.Fail) { 'ATENTIE' } else { 'OK' }) "Rezultat: $($state.Ok) instalate, $($state.Fail) esuate." }
    $need = $state.Reboot -or (-not $CheckOnly -and (Test-PendingReboot))
    if ($need) {
        Write-Log 'ATENTIE' 'Este necesara repornirea calculatorului pentru finalizare.'
        if ($Reboot -or ($Interactive -and (Confirm-Step 'Reporniti calculatorul? (cu avertizare de 5 minute)'))) { Start-Reboot }
        else { Write-Log 'INFO' 'Calculatorul nu a fost repornit.' }
    }
    if ($state.Fail) { return 1 }
    if ($need) { return 3010 }
    return 0
}

if ((Test-Admin) -and -not $CheckOnly) {
    try { [void](New-Item -ItemType Directory -Path $LogDir -Force); $LogFile = Join-Path $LogDir 'windows_update.log' } catch { }
}

$code = 1
try { $code = [int]@(Invoke-Main)[-1] }
catch { Write-Log 'EROARE' (Format-Error $_) }
exit $code
