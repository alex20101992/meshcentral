#Requires -Version 5.1
<#
.SYNOPSIS
    Inventariaza imprimantele instalate si permite eliminarea lor.

.DESCRIPTION
    Afiseaza toate imprimantele instalate pe statie (nume, tip, port, driver,
    stare, imprimanta implicita) si permite eliminarea uneia sau mai multor
    imprimante. Scriptul poate rula interactiv (meniu cu selectie dupa numar)
    sau complet automat, prin parametri, pentru rulare de la distanta
    (MeshCentral, GPO, sarcina programata). Nu deschide nicio fereastra.

    Sub SYSTEM sunt afisate imprimantele calculatorului; conexiunile de retea
    ale fiecarui utilizator (\\server\imprimanta) se gestioneaza cu Manage-SavedCreds.ps1.

.PARAMETER Name
    Numele imprimantelor de eliminat. Accepta wildcard si mai multe valori.
    Cand este folosit, scriptul nu mai afiseaza meniul interactiv.

.PARAMETER ListOnly
    Afiseaza doar inventarul, fara nicio modificare.

.PARAMETER Force
    Elimina imprimantele fara a cere confirmare.

.EXAMPLE
    .\Manage-Printers.ps1
    Ruleaza interactiv: afiseaza lista si cere selectia.

.EXAMPLE
    .\Manage-Printers.ps1 -ListOnly
    Afiseaza doar inventarul imprimantelor.

.EXAMPLE
    .\Manage-Printers.ps1 -Name "HP LaserJet*","Fax" -Force
    Elimina automat, fara confirmare (util din MeshCentral).

.EXAMPLE
    .\Manage-Printers.ps1 -Name "Microsoft XPS*" -WhatIf
    Simuleaza eliminarea, fara sa stearga nimic.

.NOTES
    Necesita drepturi de administrator pentru eliminarea imprimantelor.
    Pentru rulare invizibila, folositi contul SYSTEM (sesiunea 0).
    Cod de iesire: 0 = succes, 1 = cel putin o eroare, 2 = conditii neindeplinite.
#>

[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter()]
    [string[]]$Name,

    [Parameter()]
    [switch]$ListOnly,

    [Parameter()]
    [switch]$Force
)

Set-StrictMode -Version Latest

# ------------------------------------------------------------------
# Functii utilitare de afisare
# ------------------------------------------------------------------

function Write-Title {
    param([Parameter(Mandatory)][string]$Text)

    $line = '=' * 55
    Write-Host ''
    Write-Host $line -ForegroundColor Cyan
    Write-Host ("  {0}" -f $Text.ToUpper()) -ForegroundColor Cyan
    Write-Host $line -ForegroundColor Cyan
    Write-Host ''
}

function Write-Ok      { param([string]$Text) Write-Host "  [OK]    $Text" -ForegroundColor Green }
function Write-Info    { param([string]$Text) Write-Host "  [INFO]  $Text" -ForegroundColor Gray }
function Write-Warning2{ param([string]$Text) Write-Host "  [ATENTIE] $Text" -ForegroundColor Yellow }
function Write-Fail    { param([string]$Text) Write-Host "  [EROARE] $Text" -ForegroundColor Red }

# ------------------------------------------------------------------
# Verificari de mediu
# ------------------------------------------------------------------

function Test-Administrator {
    $identity  = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Test-SpoolerService {
    $spooler = Get-Service -Name 'Spooler' -ErrorAction SilentlyContinue

    if (-not $spooler) {
        Write-Fail 'Serviciul Print Spooler nu exista pe acest sistem.'
        return $false
    }

    if ($spooler.Status -ne 'Running') {
        if ($ListOnly -or $WhatIfPreference) {
            Write-Fail 'Serviciul Print Spooler este oprit; inventarul nu poate fi citit fara pornirea lui.'
            return $false
        }
        Write-Warning2 'Serviciul Print Spooler este oprit. Se incearca pornirea...'
        try {
            Start-Service -Name 'Spooler' -ErrorAction Stop
            Write-Ok 'Serviciul Print Spooler a fost pornit.'
        }
        catch {
            Write-Fail "Serviciul Print Spooler nu a putut fi pornit: $($_.Exception.Message)"
            return $false
        }
    }

    return $true
}

# ------------------------------------------------------------------
# Inventar imprimante
# ------------------------------------------------------------------

# Imprimanta implicita este per utilizator: sub SYSTEM se citesc valorile utilizatorilor conectati.
function Get-DefaultPrinterNames {
    $sub = 'Software\Microsoft\Windows NT\CurrentVersion\Windows'
    foreach ($hive in @(Get-ChildItem -Path 'Registry::HKEY_USERS' -ErrorAction SilentlyContinue)) {
        if ($hive.PSChildName -notmatch '^S-1-(5-21|12-1)-[\d-]+$') { continue }
        try {
            $key = [Microsoft.Win32.Registry]::Users.OpenSubKey("$($hive.PSChildName)\$sub")
            if ($key) {
                $device = "$($key.GetValue('Device'))"
                $key.Close()
                if ($device -match '^(.+),[^,]*,[^,]*$') { $Matches[1] }
            }
        }
        catch { }
    }
}

function Get-PrinterInventory {
    [CmdletBinding()]
    param()

    $defaultNames = @(Get-DefaultPrinterNames)

    $index = 0
    Get-Printer -ErrorAction Stop | Sort-Object Name | ForEach-Object {
        $index++
        [pscustomobject]@{
            Index     = $index
            Name      = $_.Name
            IsDefault = ($defaultNames -contains $_.Name)
            Type      = [string]$_.Type
            PortName  = $_.PortName
            Driver    = $_.DriverName
            Shared    = [bool]$_.Shared
            Status    = [string]$_.PrinterStatus
        }
    }
}

function Show-PrinterInventory {
    param([Parameter(Mandatory)][object[]]$Printers)

    foreach ($printer in $Printers) {
        if ($printer.IsDefault) {
            Write-Host ("  [{0,2}] {1}" -f $printer.Index, $printer.Name) -NoNewline -ForegroundColor Green
            Write-Host '   <-- IMPLICITA' -ForegroundColor Yellow
        }
        else {
            Write-Host ("  [{0,2}] {1}" -f $printer.Index, $printer.Name) -ForegroundColor White
        }

        Write-Host ("       Tip: {0,-8}  Stare: {1}" -f $printer.Type, $printer.Status) -ForegroundColor DarkGray
        Write-Host ("       Port: {0}" -f $printer.PortName) -ForegroundColor DarkGray
        Write-Host ("       Driver: {0}" -f $printer.Driver) -ForegroundColor DarkGray
        if ($printer.Shared) {
            Write-Host '       Partajata: DA' -ForegroundColor DarkGray
        }
        Write-Host ''
    }
}

# ------------------------------------------------------------------
# Interpretarea selectiei utilizatorului
# ------------------------------------------------------------------

function ConvertFrom-Selection {
    <#
        Accepta: "1", "1,3,5", "2-4", "1;3 5-7", "T" sau "A" pentru toate.
        Returneaza indecsii validi, unici si sortati.
    #>
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Selection,
        [Parameter(Mandatory)][int]$MaxIndex
    )

    if ([string]::IsNullOrWhiteSpace($Selection)) { return @() }

    if ($Selection.Trim() -match '^(T|A)$') { return 1..$MaxIndex }

    $indexes = New-Object System.Collections.Generic.List[int]

    foreach ($token in ($Selection -split '[,;\s]+' | Where-Object { $_ })) {
        if ($token -match '^\d{1,5}$') {
            $indexes.Add([int]$token)
        }
        elseif ($token -match '^(\d{1,5})-(\d{1,5})$') {
            $start = [int]$Matches[1]
            $end   = [int]$Matches[2]
            if ($start -gt $end) { $start, $end = $end, $start }
            $end = [Math]::Max($start, [Math]::Min($end, $MaxIndex))
            $start..$end | ForEach-Object { $indexes.Add($_) }
        }
        else {
            Write-Warning2 "Valoare ignorata (format invalid): '$token'"
        }
    }

    $outOfRange = $indexes | Where-Object { $_ -lt 1 -or $_ -gt $MaxIndex } | Sort-Object -Unique
    foreach ($value in $outOfRange) {
        Write-Warning2 "Numarul $value nu exista in lista."
    }

    return @($indexes | Where-Object { $_ -ge 1 -and $_ -le $MaxIndex } | Sort-Object -Unique)
}

# ------------------------------------------------------------------
# Eliminarea imprimantelor
# ------------------------------------------------------------------

function Remove-PrinterEntry {
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)][object]$Printer)

    if (-not $PSCmdlet.ShouldProcess($Printer.Name, 'Eliminare imprimanta')) {
        return $null
    }

    try {
        Remove-Printer -Name $Printer.Name -ErrorAction Stop
        Write-Ok "Eliminata: $($Printer.Name)"
        return $true
    }
    catch {
        Write-Fail "$($Printer.Name) - $($_.Exception.Message)"
        return $false
    }
}

# ------------------------------------------------------------------
# Program principal
# ------------------------------------------------------------------

Write-Title 'Imprimante instalate pe calculator'

if (-not (Test-SpoolerService)) { exit 2 }

try {
    $printers = @(Get-PrinterInventory)
}
catch {
    Write-Fail "Inventarul imprimantelor nu a putut fi citit: $($_.Exception.Message)"
    exit 2
}

if ($printers.Count -eq 0) {
    Write-Warning2 'Nu au fost gasite imprimante instalate.'
    exit 0
}

Write-Info ("Imprimante gasite: {0}" -f $printers.Count)
Write-Host ''
Show-PrinterInventory -Printers $printers

if ($ListOnly) { exit 0 }

if (-not (Test-Administrator)) {
    Write-Warning2 'Scriptul nu ruleaza cu drepturi de administrator - eliminarea poate esua.'
    Write-Host ''
}

# --- Determinarea imprimantelor tinta -----------------------------

$targets = @()

if ($Name) {
    # numele exact are prioritate (poate contine [ ] sau virgule); apoi wildcard
    $patterns = foreach ($value in $Name) {
        if (@($printers | Where-Object { $_.Name -eq $value -or $_.Name -like $value }).Count -gt 0) { $value }
        else { $value -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ } }   # prin "powershell -File" lista ajunge un singur text
    }
    foreach ($pattern in $patterns) {
        $matched = @($printers | Where-Object { $_.Name -eq $pattern })
        if ($matched.Count -eq 0) { $matched = @($printers | Where-Object { $_.Name -like $pattern }) }
        if ($matched.Count -eq 0) {
            Write-Warning2 "Nu exista imprimante pentru criteriul '$pattern'."
        }
        $targets += $matched
    }
    $targets = @($targets | Sort-Object Index -Unique)
}
else {
    Write-Host '  Introduceti numerele imprimantelor de eliminat.' -ForegroundColor Yellow
    Write-Host '  Exemple: 1   |   1,3,5   |   2-4   |   T (toate)' -ForegroundColor DarkGray
    Write-Host '  Q sau Enter = iesire.' -ForegroundColor DarkGray
    Write-Host ''

    $selection = Read-Host '  Selectie'

    if ([string]::IsNullOrWhiteSpace($selection) -or $selection.Trim() -match '^Q$') {
        Write-Host ''
        Write-Info 'Operatiune anulata de utilizator.'
        exit 0
    }

    $indexes = ConvertFrom-Selection -Selection $selection -MaxIndex $printers.Count
    $targets = @($printers | Where-Object { $indexes -contains $_.Index })
}

if ($targets.Count -eq 0) {
    Write-Host ''
    Write-Fail 'Nu a fost selectata nicio imprimanta valida.'
    exit 2
}

# --- Confirmare ----------------------------------------------------

Write-Title 'Imprimante selectate pentru eliminare'

foreach ($printer in $targets) {
    $suffix = if ($printer.IsDefault) { '  (IMPRIMANTA IMPLICITA)' } else { '' }
    Write-Host ("   - {0}{1}" -f $printer.Name, $suffix) -ForegroundColor Yellow
}
Write-Host ''

if (@($targets | Where-Object { $_.IsDefault }).Count -gt 0) {
    Write-Warning2 'Selectia include imprimanta implicita a unui utilizator.'
    Write-Host ''
}

if (-not $Force -and -not $WhatIfPreference) {
    $confirm = Read-Host '  Confirmati eliminarea? (DA/NU)'
    # fara consola, Read-Host intoarce o valoare goala, pentru care -notmatch ar fi fals: se cere explicit DA
    if (-not ("$confirm".Trim() -match '^(DA|D|YES|Y)$')) {
        Write-Host ''
        Write-Info 'Operatiune anulata. Nicio imprimanta nu a fost eliminata.'
        exit 0
    }
}

# --- Executie ------------------------------------------------------

Write-Title 'Rezultatul operatiunii'

$removed = 0
$failed  = 0

foreach ($printer in $targets) {
    $result = Remove-PrinterEntry -Printer $printer
    if ($result -eq $true)  { $removed++ }
    if ($result -eq $false) { $failed++ }
}

Write-Host ''
Write-Host ('-' * 55) -ForegroundColor Cyan
Write-Host ("  Eliminate cu succes : {0}" -f $removed) -ForegroundColor Green
if ($failed -gt 0) {
    Write-Host ("  Esuate              : {0}" -f $failed) -ForegroundColor Red
}
Write-Host ("  Ramase instalate    : {0}" -f (@(Get-Printer -ErrorAction SilentlyContinue).Count)) -ForegroundColor Gray
Write-Host ('-' * 55) -ForegroundColor Cyan
Write-Host ''

exit ([int]($failed -gt 0))
