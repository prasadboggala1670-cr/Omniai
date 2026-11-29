$ErrorActionPreference = 'Stop'
$stateDirectory = Join-Path $env:LOCALAPPDATA 'Omniai'
$stateFile = Join-Path $stateDirectory 'run-all-processes.json'
$ownedRootIds = @()
$remaining = @()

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

if (Test-Path -LiteralPath $stateFile -PathType Leaf) {
    $state = Get-Content -LiteralPath $stateFile -Raw | ConvertFrom-Json
    foreach ($entry in @($state.Processes)) {
        try {
            $rootProcess = Get-Process -Id ([int]$entry.Id) -ErrorAction Stop
            if ($rootProcess.StartTime.ToUniversalTime().Ticks -eq [long]$entry.StartTimeUtcTicks) {
                $ownedRootIds += $rootProcess.Id
            }
        }
        catch {
        }
    }

    if ($ownedRootIds.Count -gt 0) {
        $processIds = @(Get-ProcessTreeIds -RootProcessIds $ownedRootIds)
        [Array]::Reverse($processIds)
        foreach ($processId in $processIds) {
            Stop-Process -Id $processId -Force -ErrorAction SilentlyContinue
        }
        Start-Sleep -Seconds 2
    }

    $remaining = @()
    foreach ($processId in $ownedRootIds) {
        if (Get-Process -Id $processId -ErrorAction SilentlyContinue) {
            $remaining += $processId
        }
    }
    if ($remaining.Count -eq 0) {
        Remove-Item -LiteralPath $stateFile -Force -ErrorAction SilentlyContinue
        Write-Host 'PASS | stopped recorded Omniai process trees'
    } else {
        Write-Host ('FAIL | Omniai launcher processes still running: ' + ($remaining -join ', '))
    }
} else {
    Write-Host 'INFO | no run-all process state was found'
}

$portsFree = $true
foreach ($port in @(8080, 5500, 8000)) {
    $listeners = @(Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue)
    if ($listeners.Count -eq 0) {
        Write-Host "PASS | port $port is free"
    } else {
        $portsFree = $false
        Write-Host "FAIL | port $port still has a listening process"
    }
}

if (-not $portsFree -or $remaining.Count -gt 0) {
    exit 1
}
