$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$backend = Join-Path $root 'backend'
$frontend = Join-Path $root 'frontend'
$aiService = Join-Path $root 'ai-service'
$credentialFile = Join-Path $env:LOCALAPPDATA 'Omniai\admin-login.txt'
$stateDirectory = Join-Path $env:LOCALAPPDATA 'Omniai'
$stateFile = Join-Path $stateDirectory 'run-all-processes.json'
$wrapper = Join-Path $backend 'mvnw.cmd'
$python = Join-Path $aiService '.venv\Scripts\python.exe'
$powershell = Join-Path $PSHOME 'powershell.exe'
$script:StartedWindows = @()

function Save-RunState {
    $state = [pscustomobject]@{
        Processes = @($script:StartedWindows)
    }
    $state | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $stateFile -Encoding ASCII
}

function New-EncodedCommand([string]$Command) {
    [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($Command))
}

function Add-RunWindow {
    param(
        [Parameter(Mandatory = $true)][string]$WorkingDirectory,
        [Parameter(Mandatory = $true)][string]$Command
    )

    $encoded = New-EncodedCommand $Command
    $process = Start-Process -FilePath $powershell `
        -ArgumentList @('-NoExit', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', $encoded) `
        -WorkingDirectory $WorkingDirectory `
        -WindowStyle Normal `
        -PassThru
    $script:StartedWindows += [pscustomobject]@{
        Id = $process.Id
        StartTimeUtcTicks = $process.StartTime.ToUniversalTime().Ticks
    }
    Save-RunState
}

function Quote-PowerShellLiteral([string]$Value) {
    "'" + $Value.Replace("'", "''") + "'"
}

function Get-ProcessTreeIds([int[]]$RootProcessIds) {
    $allProcesses = @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue)
    $ids = @($RootProcessIds | Select-Object -Unique)
    $changed = $true
    while ($changed) {
        $changed = $false
        foreach ($process in $allProcesses) {
            $processId = [int]$process.ProcessId
            $parentId = [int]$process.ParentProcessId
            if ($ids -contains $parentId -and $ids -notcontains $processId) {
                $ids += $processId
                $changed = $true
            }
        }
    }
    return $ids
}

try {
    if ([string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
        throw 'LOCALAPPDATA is not available for the local administrator credentials file.'
    }
    if (-not (Test-Path -LiteralPath $credentialFile -PathType Leaf)) {
        throw 'Administrator credentials file is missing from %LOCALAPPDATA%\Omniai\admin-login.txt.'
    }
    if (-not (Test-Path -LiteralPath $wrapper -PathType Leaf)) {
        throw 'Maven wrapper is missing from backend\.'
    }
    if (-not (Test-Path -LiteralPath $python -PathType Leaf)) {
        throw 'AI service virtual environment is missing; install ai-service\requirements.txt first.'
    }

    foreach ($port in @(8080, 5500, 8000)) {
        $listeners = @(Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue)
        if ($listeners.Count -gt 0) {
            throw "Port $port is already in use; stop that process before starting Omniai."
        }
    }

    if (Test-Path -LiteralPath $stateFile -PathType Leaf) {
        $previousState = Get-Content -LiteralPath $stateFile -Raw | ConvertFrom-Json
        $active = @()
        foreach ($entry in @($previousState.Processes)) {
            try {
                $existing = Get-Process -Id ([int]$entry.Id) -ErrorAction Stop
                if ($existing.StartTime.ToUniversalTime().Ticks -eq [long]$entry.StartTimeUtcTicks) {
                    $active += $existing.Id
                }
            }
            catch {
            }
        }
        if ($active.Count -gt 0) {
            throw 'An Omniai run-all session is already recorded; use scripts\stop-all.ps1 first.'
        }
        Remove-Item -LiteralPath $stateFile -Force
    }

    New-Item -ItemType Directory -Path $stateDirectory -Force | Out-Null
    $backendCommand = @"
`$ErrorActionPreference = 'Stop'
`$credentialPath = $(Quote-PowerShellLiteral $credentialFile)
`$credentials = @{}
foreach (`$line in Get-Content -LiteralPath `$credentialPath) {
    if (`$line -match '^\s*(OMNIAI_ADMIN_EMAIL|OMNIAI_ADMIN_PASSWORD|email|password)\s*=\s*(.*)\s*$') {
        `$key = switch (`$Matches[1].ToLowerInvariant()) {
            'email' { 'OMNIAI_ADMIN_EMAIL' }
            'password' { 'OMNIAI_ADMIN_PASSWORD' }
            default { `$Matches[1].ToUpperInvariant() }
        }
        `$credentials[`$key] = `$Matches[2]
    }
}
if ([string]::IsNullOrWhiteSpace(`$credentials['OMNIAI_ADMIN_EMAIL']) -or [string]::IsNullOrWhiteSpace(`$credentials['OMNIAI_ADMIN_PASSWORD'])) {
    throw 'Administrator credentials file must contain email/password or OMNIAI_ADMIN_EMAIL/OMNIAI_ADMIN_PASSWORD entries.'
}
`$env:OMNIAI_ADMIN_EMAIL = `$credentials['OMNIAI_ADMIN_EMAIL']
`$env:OMNIAI_ADMIN_PASSWORD = `$credentials['OMNIAI_ADMIN_PASSWORD']
try {
    Set-Location $(Quote-PowerShellLiteral $backend)
    & $(Quote-PowerShellLiteral $wrapper) spring-boot:run '-Dspring-boot.run.profiles=dev,h2'
    if (`$LASTEXITCODE -ne 0) {
        Write-Error 'Backend process exited with a non-zero status.'
    }
}
finally {
    Remove-Item Env:\OMNIAI_ADMIN_EMAIL, Env:\OMNIAI_ADMIN_PASSWORD -ErrorAction SilentlyContinue
    `$credentials.Clear()
    `$credentials = `$null
}
"@
    $frontendCommand = @"
`$ErrorActionPreference = 'Stop'
Set-Location $(Quote-PowerShellLiteral $frontend)
py -m http.server 5500 --bind 127.0.0.1
"@
    $aiCommand = @"
`$ErrorActionPreference = 'Stop'
Set-Location $(Quote-PowerShellLiteral $aiService)
& $(Quote-PowerShellLiteral $python) -m uvicorn app.main:app --host 127.0.0.1 --port 8000
"@

    Add-RunWindow -WorkingDirectory $backend -Command $backendCommand
    Add-RunWindow -WorkingDirectory $frontend -Command $frontendCommand
    Add-RunWindow -WorkingDirectory $aiService -Command $aiCommand
    Write-Host 'Opened visible Omniai windows for backend (8080), frontend (5500), and AI service (8000).'
}
catch {
    if ($script:StartedWindows.Count -gt 0) {
        $processIds = @(Get-ProcessTreeIds -RootProcessIds @($script:StartedWindows | ForEach-Object { [int]$_.Id }))
        [Array]::Reverse($processIds)
        foreach ($processId in $processIds) {
            Stop-Process -Id $processId -Force -ErrorAction SilentlyContinue
        }
    }
    Remove-Item -LiteralPath $stateFile -Force -ErrorAction SilentlyContinue
    throw
}
