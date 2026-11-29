param(
    [ValidateSet('H2', 'MySQL')]
    [string]$DatabaseProfile = 'H2'
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$backend = Join-Path $root 'backend'
$target = Join-Path $backend 'target'
$logPath = Join-Path $target 'startup.log'
$errorPath = Join-Path $target 'startup-error.log'
$wrapper = Join-Path $backend 'mvnw.cmd'
$baseUrl = 'http://localhost:8080'
$appProcess = $null
$adminPassword = $null
$villagerPassword = $null
$adminToken = $null
$villagerToken = $null
$script:DemoResults = @()
$script:AppProcessIds = @()
$portFree = $false

function New-RandomText([int]$length) {
    $alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789'
    $bytes = New-Object byte[] $length
    $generator = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try {
        $generator.GetBytes($bytes)
        $characters = New-Object char[] $length
        for ($index = 0; $index -lt $length; $index++) {
            $characters[$index] = $alphabet[$bytes[$index] % $alphabet.Length]
        }
        return -join $characters
    }
    finally {
        [Array]::Clear($bytes, 0, $bytes.Length)
        $generator.Dispose()
    }
}

function Invoke-DemoCall {
    param(
        [Parameter(Mandatory = $true)][string]$Method,
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][int]$ExpectedStatus,
        [hashtable]$Headers = @{},
        [object]$Body,
        [scriptblock]$BodyCheck
    )

    $responseBody = $null
    $actualStatus = $null
    $requestParameters = @{
        Uri = "$baseUrl$Path"
        Method = $Method
        Headers = $Headers
        UseBasicParsing = $true
        ErrorAction = 'Stop'
    }
    if ($null -ne $Body) {
        $requestParameters.ContentType = 'application/json'
        $requestParameters.Body = ConvertTo-Json -InputObject $Body -Depth 8 -Compress
    }

    try {
        $responseBody = Invoke-RestMethod @requestParameters
        $actualStatus = 200
        if ($Method -eq 'POST' -and $Path -eq '/api/auth/register') {
            $actualStatus = 201
        }
        elseif ($Method -eq 'POST' -and $Path -eq '/api/complaints') {
            $actualStatus = 201
        }
    }
    catch {
        $response = $_.Exception.Response
        if ($null -ne $response -and $null -ne $response.StatusCode) {
            $actualStatus = [int]$response.StatusCode
        }
    }

    $passed = $actualStatus -eq $ExpectedStatus
    if ($passed -and $BodyCheck) {
        try {
            $passed = [bool](& $BodyCheck $responseBody)
        }
        catch {
            $passed = $false
        }
    }

    $actualText = if ($null -eq $actualStatus) { 'no HTTP response' } else { "HTTP $actualStatus" }
    if ($passed -and $BodyCheck) {
        $actualText += ' + response verified'
    }
    elseif (-not $passed -and $actualStatus -eq $ExpectedStatus) {
        $actualText += ' + response check failed'
    }
    $result = if ($passed) { 'PASS' } else { 'FAIL' }
    Write-Host "$result | $Method $Path | expected HTTP $ExpectedStatus | actual $actualText"
    $script:DemoResults += [pscustomobject]@{
        Method = $Method
        Path = $Path
        Passed = $passed
    }
    return $responseBody
}

function Get-ProcessTreeIds([int]$RootProcessId) {
    $allProcesses = @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue)
    $ids = @($RootProcessId)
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

function Stop-DemoProcessTree {
    if ($null -eq $appProcess) {
        return
    }
    $ids = @(Get-ProcessTreeIds -RootProcessId $appProcess.Id)
    $script:AppProcessIds = $ids
    $reverseIds = @($ids)
    [Array]::Reverse($reverseIds)
    foreach ($processId in $reverseIds) {
        Stop-Process -Id $processId -Force -ErrorAction SilentlyContinue
    }
    try {
        Wait-Process -Id $appProcess.Id -Timeout 10 -ErrorAction SilentlyContinue
    }
    catch {
    }
}

function Test-Port8080Free {
    $listeners = @(Get-NetTCPConnection -LocalPort 8080 -State Listen -ErrorAction SilentlyContinue)
    return $listeners.Count -eq 0
}

try {
    if (-not (Test-Path -LiteralPath $wrapper -PathType Leaf)) {
        throw 'Maven wrapper is missing from backend.'
    }
    if ($DatabaseProfile -eq 'MySQL' -and -not (Test-Path -LiteralPath (Join-Path $backend 'src\main\resources\application-local.properties') -PathType Leaf)) {
        throw 'MySQL profile requires backend\src\main\resources\application-local.properties; create it locally without committing it.'
    }
    if (-not (Test-Port8080Free)) {
        throw 'Port 8080 is already in use; the demo will not stop an unrelated process.'
    }

    New-Item -ItemType Directory -Path $target -Force | Out-Null
    Remove-Item -LiteralPath $logPath, $errorPath -Force -ErrorAction SilentlyContinue
    $adminEmail = 'demo-admin-' + [guid]::NewGuid().ToString('N') + '@example.test'
    $villagerEmail = 'demo-villager-' + [guid]::NewGuid().ToString('N') + '@example.test'
    $adminPassword = New-RandomText 36
    $villagerPassword = New-RandomText 36

    $env:OMNIAI_ADMIN_EMAIL = $adminEmail
    $env:OMNIAI_ADMIN_PASSWORD = $adminPassword
    $springProfiles = if ($DatabaseProfile -eq 'MySQL') { 'dev,local' } else { 'dev,h2' }
    $appProcess = Start-Process -FilePath $wrapper `
        -ArgumentList @('spring-boot:run', "-Dspring-boot.run.profiles=$springProfiles") `
        -WorkingDirectory $backend `
        -RedirectStandardOutput $logPath `
        -RedirectStandardError $errorPath `
        -PassThru `
        -WindowStyle Hidden
    Remove-Item Env:\OMNIAI_ADMIN_EMAIL, Env:\OMNIAI_ADMIN_PASSWORD -ErrorAction SilentlyContinue

    $ready = $false
    $deadline = (Get-Date).AddSeconds(120)
    while ((Get-Date) -lt $deadline) {
        if ($appProcess.HasExited) {
            break
        }
        if (-not (Test-Port8080Free)) {
            $ready = $true
            break
        }
        Start-Sleep -Seconds 2
    }
    if (-not $ready) {
        throw 'Backend did not start listening on port 8080 within 120 seconds.'
    }

    $health = Invoke-DemoCall -Method 'GET' -Path '/api/health' -ExpectedStatus 200 `
        -BodyCheck { param($response) $response.status -eq 'UP' }
    $registered = Invoke-DemoCall -Method 'POST' -Path '/api/auth/register' -ExpectedStatus 201 `
        -Body @{ name = 'Demo Villager'; email = $villagerEmail; password = $villagerPassword } `
        -BodyCheck { param($response) $response.role -eq 'VILLAGER' }
    $villagerLogin = Invoke-DemoCall -Method 'POST' -Path '/api/auth/login' -ExpectedStatus 200 `
        -Body @{ email = $villagerEmail; password = $villagerPassword } `
        -BodyCheck { param($response) -not [string]::IsNullOrWhiteSpace($response.token) }
    $villagerToken = $villagerLogin.token
    if ([string]::IsNullOrWhiteSpace($villagerToken)) {
        throw 'Villager login response did not contain an authentication token.'
    }
    $villagerHeaders = @{ Authorization = "Bearer $villagerToken" }

    $submission = Invoke-DemoCall -Method 'POST' -Path '/api/complaints' -ExpectedStatus 201 `
        -Headers $villagerHeaders `
        -Body @{ title = 'Demo water leak'; description = 'A water pipe is leaking near the village school.' } `
        -BodyCheck { param($response) $response.category -eq 'WATER' -and $response.id }
    if (-not $submission.id) {
        throw 'Complaint submission response did not contain a complaint ID.'
    }
    $complaintId = [long]$submission.id

    $myComplaints = Invoke-DemoCall -Method 'GET' -Path '/api/complaints/my' -ExpectedStatus 200 `
        -Headers $villagerHeaders `
        -BodyCheck { param($response) @($response | Where-Object { [long]$_.id -eq $complaintId }).Count -gt 0 }
    $myComplaint = Invoke-DemoCall -Method 'GET' -Path "/api/complaints/$complaintId" -ExpectedStatus 200 `
        -Headers $villagerHeaders `
        -BodyCheck { param($response) [long]$response.id -eq $complaintId }

    $adminLogin = Invoke-DemoCall -Method 'POST' -Path '/api/auth/login' -ExpectedStatus 200 `
        -Body @{ email = $adminEmail; password = $adminPassword } `
        -BodyCheck { param($response) $response.role -eq 'ADMIN' -and -not [string]::IsNullOrWhiteSpace($response.token) }
    $adminToken = $adminLogin.token
    if ([string]::IsNullOrWhiteSpace($adminToken)) {
        throw 'Admin login response did not contain an authentication token.'
    }
    $adminHeaders = @{ Authorization = "Bearer $adminToken" }

    $adminQueue = Invoke-DemoCall -Method 'GET' -Path '/api/admin/complaints' -ExpectedStatus 200 `
        -Headers $adminHeaders `
        -BodyCheck { param($response) @($response | Where-Object { [long]$_.id -eq $complaintId }).Count -gt 0 }
    $statusPath = "/api/admin/complaints/$complaintId/status"
    $statusUpdate = Invoke-DemoCall -Method 'PATCH' -Path $statusPath -ExpectedStatus 200 `
        -Headers $adminHeaders `
        -Body @{ status = 'ASSIGNED'; note = 'Demo assignment.' } `
        -BodyCheck { param($response) $response.status -eq 'ASSIGNED' }
    $filteredQueue = Invoke-DemoCall -Method 'GET' `
        -Path '/api/admin/complaints?status=ASSIGNED&category=WATER&department=Water%20Supply' `
        -ExpectedStatus 200 `
        -Headers $adminHeaders `
        -BodyCheck { param($response) @($response | Where-Object { [long]$_.id -eq $complaintId }).Count -gt 0 }
    $historyPath = "/api/admin/complaints/$complaintId/history"
    $history = Invoke-DemoCall -Method 'GET' -Path $historyPath -ExpectedStatus 200 `
        -Headers $adminHeaders `
        -BodyCheck { param($response) @($response | Where-Object { $_.newStatus -eq 'ASSIGNED' }).Count -gt 0 }
    $stats = Invoke-DemoCall -Method 'GET' -Path '/api/admin/stats' -ExpectedStatus 200 `
        -Headers $adminHeaders `
        -BodyCheck { param($response) $response.total -ge 1 }
    $blocked = Invoke-DemoCall -Method 'GET' -Path '/api/admin/stats' -ExpectedStatus 403 `
        -Headers $villagerHeaders
}
catch {
    Write-Host ('Demo stopped: ' + $_.Exception.Message)
    $script:DemoResults += [pscustomobject]@{
        Method = 'SETUP'
        Path = 'demo'
        Passed = $false
    }
}
finally {
    Remove-Item Env:\OMNIAI_ADMIN_EMAIL, Env:\OMNIAI_ADMIN_PASSWORD -ErrorAction SilentlyContinue
    Stop-DemoProcessTree
    Start-Sleep -Seconds 2
    $portFree = Test-Port8080Free
    $portResult = if ($portFree) { 'PASS' } else { 'FAIL' }
    Write-Host "$portResult | CLEANUP port 8080 | expected free | actual $(if ($portFree) { 'free' } else { 'still listening' })"
    $script:DemoResults += [pscustomobject]@{
        Method = 'CLEANUP'
        Path = 'port 8080'
        Passed = $portFree
    }
    $adminPassword = $null
    $villagerPassword = $null
    $adminToken = $null
    $villagerToken = $null
    $adminHeaders = $null
    $villagerHeaders = $null
    $adminEmail = $null
    $villagerEmail = $null
}

$failed = @($script:DemoResults | Where-Object { -not $_.Passed }).Count
Write-Host ''
Write-Host 'Demo summary'
Write-Host ('Checks passed: {0}/{1}' -f ($script:DemoResults.Count - $failed), $script:DemoResults.Count)
Write-Host ('Checks failed: {0}' -f $failed)
if ($failed -gt 0) {
    exit 1
}
