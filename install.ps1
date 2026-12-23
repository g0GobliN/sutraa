<#
.SYNOPSIS
    SUTRAa installer for Windows.

.DESCRIPTION
    Installs the frozen original SUTRA tool-output compressor from this
    repository into an isolated virtual environment, adds sutraa shims in
    ~/.local/bin, verifies the CLI, and wires every detected supported agent
    host with `sutra install`. No package registry is used. Safe to re-run:
    the source is reinstalled into the existing environment and the shims are
    refreshed. A missing host or a failed integration never aborts the install;
    the package stays installed.

        irm https://raw.githubusercontent.com/g0GobliN/sutraa/main/install.ps1 | iex
        .\install.ps1 -DryRun
        .\install.ps1 -NoIntegrations
        .\install.ps1 -Uninstall

.PARAMETER DryRun
    Print the actions without writing anything.

.PARAMETER NoIntegrations
    Install the package only; do not run sutra install. SUTRAA_NO_INTEGRATIONS=1
    has the same effect.

.PARAMETER Uninstall
    Remove SUTRAa-owned agent wiring, the sutraa shims and the virtual
    environment.

.PARAMETER Venv
    Virtual environment location. Defaults to SUTRAA_VENV or %USERPROFILE%\.sutraa-venv.

.PARAMETER BinDir
    Shim directory. Defaults to SUTRAA_BIN_DIR or %USERPROFILE%\.local\bin.

.PARAMETER Source
    Source archive URL or local checkout. Defaults to SUTRAA_SOURCE or the
    main archive of https://github.com/g0GobliN/sutraa.

.PARAMETER Ref
    Branch or tag for the default archive URL. Defaults to SUTRAA_REF or main.
#>
[CmdletBinding()]
param(
    [switch]$DryRun,
    [switch]$NoIntegrations,
    [switch]$Uninstall,
    [string]$Venv = '',
    [string]$BinDir = '',
    [string]$Source = '',
    [string]$Ref = ''
)

$ErrorActionPreference = 'Stop'
if ($env:SUTRAA_NO_INTEGRATIONS -and $env:SUTRAA_NO_INTEGRATIONS -ne '0') {
    $NoIntegrations = $true
}

if (-not $Venv) {
    if ($env:SUTRAA_VENV) { $Venv = $env:SUTRAA_VENV }
    else { $Venv = Join-Path $HOME '.sutraa-venv' }
}
if (-not $BinDir) {
    if ($env:SUTRAA_BIN_DIR) { $BinDir = $env:SUTRAA_BIN_DIR }
    else { $BinDir = Join-Path $HOME '.local\bin' }
}
if (-not $Ref) {
    if ($env:SUTRAA_REF) { $Ref = $env:SUTRAA_REF }
    else { $Ref = 'main' }
}
if (-not $Source) {
    if ($env:SUTRAA_SOURCE) { $Source = $env:SUTRAA_SOURCE }
    else { $Source = "https://github.com/g0GobliN/sutraa/archive/$Ref.tar.gz" }
}

$venvPython = Join-Path $Venv 'Scripts\python.exe'
$venvSutra = Join-Path $Venv 'Scripts\sutra.exe'
$shimNames = @('sutraa', 'sutraa-tui', 'sutraa-mcp', 'sutraa-hook')

if ($Uninstall) {
    if ($DryRun) {
        Write-Host "sutraa: would run $venvSutra uninstall (agent wiring)"
        foreach ($name in $shimNames) {
            Write-Host "sutraa: would remove $(Join-Path $BinDir "$name.cmd") if owned by this install"
        }
        Write-Host "sutraa: would remove $Venv"
        Write-Host "sutraa: dry run; nothing was written"
        exit 0
    }
    if (Test-Path $venvSutra) {
        Write-Host "sutraa: removing SUTRAa-owned agent integrations"
        & $venvSutra uninstall
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "sutra uninstall reported a problem; continuing."
        }
    }
    foreach ($name in $shimNames) {
        $shim = Join-Path $BinDir "$name.cmd"
        if (Test-Path $shim) {
            $text = Get-Content -Raw -Path $shim -ErrorAction SilentlyContinue
            if ($text -and $text.Contains($Venv)) {
                Remove-Item -Force -Path $shim
                Write-Host "sutraa: removed $shim"
            } else {
                Write-Warning "leaving $shim (not owned by this install)."
            }
        }
    }
    if ($Venv -and $Venv -ne '/' -and $Venv -ne $HOME -and (Test-Path $Venv)) {
        Remove-Item -Recurse -Force -Path $Venv
        Write-Host "sutraa: removed $Venv"
    }
    Write-Host "sutraa: uninstalled."
    exit 0
}

function Get-PythonVersion {
    param([string]$Exe, [string[]]$Prefix)

    if (-not (Get-Command $Exe -ErrorAction SilentlyContinue)) {
        return $null
    }
    try {
        $version = & $Exe @Prefix -c "import sys; print('%d.%d' % sys.version_info[:2]); raise SystemExit(0 if sys.version_info >= (3, 11) else 1)" 2>$null
        if ($LASTEXITCODE -eq 0 -and $version) {
            return ($version | Select-Object -First 1)
        }
    } catch {
        return $null
    }
    return $null
}

$candidates = @(
    @{ Exe = 'python';  Prefix = @() },
    @{ Exe = 'py';      Prefix = @('-3.14') },
    @{ Exe = 'py';      Prefix = @('-3.13') },
    @{ Exe = 'py';      Prefix = @('-3.12') },
    @{ Exe = 'py';      Prefix = @('-3.11') }
)

$python = $null
$pythonPrefix = @()
$pythonVersion = $null

if ($env:SUTRAA_PYTHON) {
    $pythonVersion = Get-PythonVersion -Exe $env:SUTRAA_PYTHON -Prefix @()
    if (-not $pythonVersion) {
        Write-Error "SUTRAA_PYTHON=$($env:SUTRAA_PYTHON) is not Python 3.11 or newer."
        exit 1
    }
    $python = $env:SUTRAA_PYTHON
} else {
    foreach ($candidate in $candidates) {
        $pythonVersion = Get-PythonVersion -Exe $candidate.Exe -Prefix $candidate.Prefix
        if ($pythonVersion) {
            $python = $candidate.Exe
            $pythonPrefix = $candidate.Prefix
            break
        }
    }
}

if (-not $python) {
    Write-Error @"
Python 3.11 or newer is required and none was found.

Install it first, then re-run this script:
  winget install Python.Python.3.13
"@
    exit 1
}

$prefixText = if ($pythonPrefix.Count -gt 0) { ' ' + ($pythonPrefix -join ' ') } else { '' }
Write-Host "sutraa: using Python $pythonVersion ($python$prefixText)"
Write-Host "sutraa: virtual environment: $Venv"
Write-Host "sutraa: source: $Source"
Write-Host "sutraa: shims: $(Join-Path $BinDir 'sutraa.cmd')"

if ($DryRun) {
    if (Test-Path $Venv) {
        Write-Host "sutraa: would reuse the existing environment"
    } else {
        Write-Host "sutraa: would create the environment"
    }
    Write-Host "sutraa: would install the source archive $Source"
    Write-Host "sutraa: would verify $venvSutra --version"
    Write-Host "sutraa: would write the sutraa shims in $BinDir"
    if ($NoIntegrations) {
        Write-Host "sutraa: would skip agent wiring (-NoIntegrations)"
    } else {
        Write-Host "sutraa: would wire detected agent hosts with $venvSutra install"
    }
    Write-Host "sutraa: dry run; nothing was written"
    exit 0
}

if (Test-Path $Venv) {
    Write-Host "sutraa: reusing the existing environment"
} else {
    & $python @pythonPrefix -m venv $Venv
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

& $venvPython -m pip install --quiet --upgrade pip
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& $venvPython -m pip install --quiet --force-reinstall --no-deps $Source
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

& $venvSutra --version
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

New-Item -ItemType Directory -Force -Path $BinDir | Out-Null
$shimsExe = @{
    'sutraa' = 'sutra.exe'
    'sutraa-tui' = 'sutra-tui.exe'
    'sutraa-mcp' = 'sutra-mcp.exe'
    'sutraa-hook' = 'sutra-hook.exe'
}
foreach ($name in $shimNames) {
    $target = Join-Path $Venv "Scripts\$($shimsExe[$name])"
    $shim = Join-Path $BinDir "$name.cmd"
    if ((Test-Path $shim) -and -not ((Get-Content -Raw -Path $shim -ErrorAction SilentlyContinue) -like "*$Venv*")) {
        Write-Warning "not overwriting existing file $shim"
        continue
    }
    Set-Content -Path $shim -Value "@echo off`r`n`"$target`" %*" -Encoding Ascii
}

$wiringOk = $true
if (-not $NoIntegrations) {
    Write-Host "sutraa: wiring detected agent hosts"
    $previousErrorAction = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $installOutput = & $venvSutra install 2>&1 | ForEach-Object { "$_" }
        $installStatus = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $previousErrorAction
    }
    if ($installOutput) {
        Write-Host ($installOutput -join [Environment]::NewLine)
    }
    if ($installStatus -ne 0) {
        $wiringOk = $false
        $installText = $installOutput -join "`n"
        if ($installText -match 'no supported client detected') {
            Write-Warning "no supported agent host was detected; no integrations were configured."
        } else {
            Write-Warning "sutra install exited with status $installStatus; some integrations may not be configured."
        }
        Write-Host "sutraa: the package is installed. Once a supported host is installed, run:"
        Write-Host "  $(Join-Path $BinDir 'sutraa.cmd') install"
    }
}

Write-Host ""
Write-Host "sutraa: installed."
Write-Host ""
Write-Host "Add the shims to this session:"
Write-Host "  `$env:Path = `"$BinDir;`$env:Path`""
Write-Host ""
Write-Host "Add them permanently (user scope):"
Write-Host "  [Environment]::SetEnvironmentVariable('Path', `"$BinDir;`" + [Environment]::GetEnvironmentVariable('Path', 'User'), 'User')"
Write-Host ""
if ($NoIntegrations) {
    Write-Host "Agent wiring was skipped (-NoIntegrations)."
    Write-Host "Once a supported host is installed, wire it with:"
    Write-Host "  sutraa install"
    Write-Host ""
    Write-Host "Verify the integrations with:"
    Write-Host "  sutraa doctor"
} elseif ($wiringOk) {
    Write-Host "Detected agent hosts were wired automatically."
    Write-Host "Verify the integrations with:"
    Write-Host "  sutraa doctor"
    Write-Host ""
    Write-Host "To configure a host installed later, run:"
    Write-Host "  sutraa install"
} else {
    Write-Host "Agent wiring reported a problem; see the warning above."
    Write-Host "Verify the integrations with:"
    Write-Host "  sutraa doctor"
    Write-Host ""
    Write-Host "Once a supported host is available or the issue is fixed, run:"
    Write-Host "  sutraa install"
}
