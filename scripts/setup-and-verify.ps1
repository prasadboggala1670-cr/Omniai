$ErrorActionPreference = 'Stop'

$script:Checks = New-Object 'System.Collections.Generic.List[object]'
$script:PlainPassword = $null
$script:SecurePassword = $null
$script:AppRootProcess = $null
$script:Failure = $null
$script:Step = 'Password input'

$repoRoot = Split-Path -Parent $PSScriptRoot
$backendRoot = Join-Path $repoRoot 'backend'
$propertiesPath = Join-Path $backendRoot 'src\main\resources\application-local.properties'
$mysqlPwdWasSet = Test-Path Env:MYSQL_PWD
$previousMysqlPwd = [Environment]::GetEnvironmentVariable('MYSQL_PWD', 'Process')

function Add-Check {
    param(
        [string]$Name,
        [string]$Status,
        [string]$Evidence
    )

    $script:Checks.Add([pscustomobject]@{
        Check       = $Name
        'Pass/Fail' = $Status
        Evidence    = $Evidence
    })
}

function Protect-Text {
    param([AllowNull()][string]$Text)

    if ($null -eq $Text) {
        return ''
    }

    if (-not [string]::IsNullOrEmpty($script:PlainPassword)) {
        $Text = $Text.Replace($script:PlainPassword, '[REDACTED]')
        $escapedPassword = $script:PlainPassword.Replace('\', '\\')
        if ($escapedPassword -cne $script:PlainPassword) {
            $Text = $Text.Replace($escapedPassword, '[REDACTED]')
        }
    }

    return $Text
}

function Get-ProcessTreeIds {
    param([int]$RootId)

    $processes = @(Get-CimInstance Win32_Process)
    $ids = @($RootId)
    $foundChildren = $true

    while ($foundChildren) {
        $children = @(
            $processes |
                Where-Object {
                    $ids -contains [int]$_.ParentProcessId -and
                    $ids -notcontains [int]$_.ProcessId
                } |
                ForEach-Object { [int]$_.ProcessId }
        )
        if ($children.Count -gt 0) {
            $ids += $children
        }
        else {
            $foundChildren = $false
        }
    }

    return $ids
}

function Stop-AppProcessTree {
    param([System.Diagnostics.Process]$RootProcess)

    if ($null -eq $RootProcess) {
        return
    }

    $processIds = @(Get-ProcessTreeIds -RootId $RootProcess.Id)
    [array]::Reverse($processIds)
    foreach ($processId in $processIds) {
        $process = Get-Process -Id $processId -ErrorAction SilentlyContinue
        if ($null -ne $process) {
            Stop-Process -Id $processId -Force -ErrorAction SilentlyContinue
        }
    }
}

function Get-StartupLogLines {
    param([string]$Path)

    if (Test-Path -LiteralPath $Path) {
        return @(Get-Content -LiteralPath $Path -ErrorAction SilentlyContinue)
    }

    return @()
}

function Write-LogEvidence {
    param(
        [string]$Label,
        [string[]]$Lines,
        [string]$Pattern
    )

    $line = $Lines | Where-Object { $_ -match $Pattern } | Select-Object -First 1
    if ($null -ne $line) {
        Write-Host "$Label`: $(Protect-Text -Text $line)"
        return $true
    }

    Write-Host "$Label`: NOT FOUND"
    return $false
}

try {
    $script:Step = 'Save and verify local password file'
    $script:SecurePassword = Read-Host -Prompt 'MySQL password for omniai_user' -AsSecureString
    $passwordPointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($script:SecurePassword)
    try {
        $script:PlainPassword = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($passwordPointer)
    }
    finally {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($passwordPointer)
        $script:SecurePassword.Dispose()
        $script:SecurePassword = $null
    }

    if ([string]::IsNullOrEmpty($script:PlainPassword)) {
        throw 'The password was empty.'
    }
    if ($script:PlainPassword -match '[^\x20-\x7E]') {
        throw 'The password contains characters that cannot be preserved by the required ASCII file encoding.'
    }

    $escapedPassword = $script:PlainPassword.Replace('\', '\\')
    $fileLines = [string[]]@(
        '# Local secrets. This file is ignored by Git. Never commit it.',
        'spring.datasource.password=' + $escapedPassword
    )
    [System.IO.File]::WriteAllLines($propertiesPath, $fileLines, [System.Text.Encoding]::ASCII)

    $savedLines = [System.IO.File]::ReadAllLines($propertiesPath, [System.Text.Encoding]::ASCII)
    if ($savedLines.Length -ne 2 -or
        $savedLines[0] -cne '# Local secrets. This file is ignored by Git. Never commit it.' -or
        -not $savedLines[1].StartsWith('spring.datasource.password=')) {
        throw 'The saved local properties file did not have the required two-line format.'
    }

    $savedPassword = $savedLines[1].Substring('spring.datasource.password='.Length).Replace('\\', '\')
    $stillChangeMe = $savedPassword -ceq 'CHANGE_ME'
    $savedTime = (Get-Item -LiteralPath $propertiesPath).LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss')
    Write-Host "Last saved time: $savedTime"
    Write-Host "Password length: $($savedPassword.Length)"
    Write-Host "Still CHANGE_ME: $stillChangeMe"

    if ([string]::IsNullOrEmpty($savedPassword) -or $stillChangeMe) {
        throw 'The saved password is empty or still CHANGE_ME.'
    }
    Add-Check 'Local password file' 'Pass' 'Saved two ASCII lines; password value was not displayed.'

    $script:Step = 'MySQL database check'
    $mysqlCommand = Get-Command mysql -ErrorAction SilentlyContinue
    if ($null -eq $mysqlCommand) {
        Write-Host 'NOTE: mysql client is not installed; skipping the direct database query and continuing.'
        Add-Check 'MySQL client query' 'Skipped' 'mysql command not found; continued as requested.'
    }
    else {
        $mysqlPath = $mysqlCommand.Source
        if ([string]::IsNullOrEmpty($mysqlPath)) {
            $mysqlPath = $mysqlCommand.Definition
        }

        try {
            $env:MYSQL_PWD = $savedPassword
            $previousErrorActionPreference = $ErrorActionPreference
            $ErrorActionPreference = 'Continue'
            $mysqlOutput = @(
                & $mysqlPath '--user=omniai_user' '--host=localhost' '--protocol=tcp' '--execute=SHOW DATABASES;' 2>&1
            )
            $mysqlExitCode = $LASTEXITCODE
        }
        finally {
            if ($null -ne $previousErrorActionPreference) {
                $ErrorActionPreference = $previousErrorActionPreference
            }
            if ($mysqlPwdWasSet) {
                $env:MYSQL_PWD = $previousMysqlPwd
            }
            else {
                Remove-Item Env:MYSQL_PWD -ErrorAction SilentlyContinue
            }
        }

        foreach ($mysqlLine in $mysqlOutput) {
            Write-Host (Protect-Text -Text $mysqlLine.ToString())
        }
        if ($mysqlExitCode -ne 0) {
            throw "MySQL login or SHOW DATABASES failed with exit code $mysqlExitCode."
        }

        $databaseFound = @(
            $mysqlOutput | Where-Object { $_.ToString().Trim() -ceq 'smartvillage_db' }
        ).Count -gt 0
        Write-Host "smartvillage_db listed: $databaseFound"
        if (-not $databaseFound) {
            throw 'smartvillage_db was not listed by SHOW DATABASES.'
        }
        Add-Check 'MySQL client query' 'Pass' 'Authenticated as omniai_user; SHOW DATABASES listed smartvillage_db.'
    }

    $script:Step = 'Start application and inspect startup log'
    $mavenWrapper = Join-Path $backendRoot 'mvnw.cmd'
    if (-not (Test-Path -LiteralPath $mavenWrapper)) {
        throw 'backend\mvnw.cmd was not found.'
    }

    $targetDirectory = Join-Path $backendRoot 'target'
    New-Item -ItemType Directory -Force -Path $targetDirectory | Out-Null
    $startupLog = Join-Path $targetDirectory 'startup.log'
    [System.IO.File]::WriteAllText($startupLog, '', [System.Text.Encoding]::ASCII)

    $quotedWrapper = "'" + $mavenWrapper.Replace("'", "''") + "'"
    $quotedLog = "'" + $startupLog.Replace("'", "''") + "'"
    $runnerCommand = "& $quotedWrapper spring-boot:run '-Dspring-boot.run.profiles=dev,local' *> $quotedLog"
    $encodedCommand = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($runnerCommand))
    $powershellExe = Join-Path $PSHOME 'powershell.exe'
    $script:AppRootProcess = Start-Process -FilePath $powershellExe `
        -ArgumentList @('-NoLogo', '-NoProfile', '-NonInteractive', '-EncodedCommand', $encodedCommand) `
        -WorkingDirectory $backendRoot -WindowStyle Hidden -PassThru

    $startupState = $null
    $deadline = (Get-Date).AddSeconds(120)
    while ((Get-Date) -lt $deadline) {
        $startupLines = @(Get-StartupLogLines -Path $startupLog)
        $startupText = $startupLines -join "`n"
        if ($startupText -match 'Started BackendApplication') {
            $startupState = 'Started'
            break
        }
        if ($startupText -match 'APPLICATION FAILED TO START|Caused by:') {
            $startupState = 'Failed'
            break
        }

        $script:AppRootProcess.Refresh()
        if ($script:AppRootProcess.HasExited) {
            $startupState = 'Failed'
            break
        }
        Start-Sleep -Seconds 2
    }

    $startupLines = @(Get-StartupLogLines -Path $startupLog)
    Write-Host "Startup log: $startupLog"
    if ($startupState -eq 'Started') {
        Write-Host 'Startup result: Started BackendApplication detected.'
    }
    elseif ($startupState -eq 'Failed') {
        Write-Host 'Startup result: application failed or the Maven process exited.'
    }
    else {
        Write-Host 'Startup result: timed out after 120 seconds.'
    }

    $profilesOk = Write-LogEvidence 'Active profiles dev and local' $startupLines '(?i)profiles? (are )?active.*\bdev\b.*\blocal\b|\bdev\b.*\blocal\b.*profiles?'
    $hikariOk = Write-LogEvidence 'HikariPool-1 - Start completed' $startupLines 'HikariPool-1 - Start completed'
    $hibernateOk = Write-LogEvidence 'Hibernate EntityManagerFactory initialized' $startupLines 'Initialized JPA EntityManagerFactory'
    $tomcatOk = Write-LogEvidence 'Tomcat started on port 8080' $startupLines 'Tomcat started on port 8080'

    Add-Check 'Active profiles' $(if ($profilesOk) { 'Pass' } else { 'Fail' }) 'Checked startup.log for dev and local profiles.'
    Add-Check 'MySQL pool' $(if ($hikariOk) { 'Pass' } else { 'Fail' }) 'Checked startup.log for HikariPool-1 - Start completed.'
    $hibernateErrors = @($startupLines | Where-Object { $_ -match '(?i)\bERROR\b' -and $_ -match '(?i)hibernate|EntityManagerFactory' })
    $hibernatePass = $hibernateOk -and $hibernateErrors.Count -eq 0
    Add-Check 'Hibernate initialization' $(if ($hibernatePass) { 'Pass' } else { 'Fail' }) 'EntityManagerFactory line found and no Hibernate ERROR line was present.'
    Add-Check 'Tomcat port 8080' $(if ($tomcatOk) { 'Pass' } else { 'Fail' }) 'Checked startup.log for Tomcat started on port 8080.'

    Write-Host '--- WARN and ERROR log lines ---'
    $warnErrorLines = @($startupLines | Where-Object { $_ -match '(?i)\bWARN(?:ING)?\b|\bERROR\b' })
    if ($warnErrorLines.Count -eq 0) {
        Write-Host 'No WARN or ERROR lines found.'
    }
    else {
        foreach ($warnErrorLine in $warnErrorLines) {
            $safeLine = Protect-Text -Text $warnErrorLine
            if ($safeLine -match 'Using generated security password') {
                Write-Host "$safeLine -- Expected Spring Security default-user warning; no custom authentication configuration is present."
            }
            elseif ($safeLine -match '(?i)\bERROR\b') {
                Write-Host "$safeLine -- Startup error; inspect the cause line below for the failure reason."
            }
            else {
                Write-Host "$safeLine -- Framework warning; the line identifies the component and condition."
            }
        }
    }

    if ($startupState -ne 'Started') {
        $firstCause = $startupLines | Where-Object { $_ -match 'Caused by:' } | Select-Object -First 1
        if ($null -ne $firstCause) {
            Write-Host "First Caused by: $(Protect-Text -Text $firstCause)"
        }
        else {
            Write-Host 'First Caused by: not present in startup.log.'
        }

        $fullLog = $startupLines -join "`n"
        if ($fullLog -match '(?i)Access denied for user') {
            Write-Host 'Likely cause: wrong password or user missing.'
        }
        elseif ($fullLog -match '(?i)Unknown database') {
            Write-Host 'Likely cause: database missing.'
        }
        elseif ($fullLog -match '(?i)Communications link failure|Connection refused|Could not connect|connect timed out') {
            Write-Host 'Likely cause: MySQL not running or not reachable.'
        }
        else {
            Write-Host 'Likely cause: not identifiable as one of the listed database causes from the captured log.'
        }
        throw 'Spring Boot did not report Started BackendApplication.'
    }

    Add-Check 'Application startup' 'Pass' 'Started BackendApplication was found in startup.log.'
}
catch {
    $script:Failure = Protect-Text -Text $_.Exception.Message
    Write-Host "STOP: $script:Failure"
    Add-Check $script:Step 'Fail' $script:Failure
}
finally {
    if ($null -ne $script:AppRootProcess) {
        try {
            Stop-AppProcessTree -RootProcess $script:AppRootProcess
            $portFree = $false
            for ($attempt = 0; $attempt -lt 15; $attempt++) {
                $listeners = @(Get-NetTCPConnection -State Listen -LocalPort 8080 -ErrorAction SilentlyContinue)
                if ($listeners.Count -eq 0) {
                    $portFree = $true
                    break
                }
                Start-Sleep -Seconds 1
            }

            if ($portFree) {
                Write-Host 'Application process tree stopped; port 8080 is free.'
                Add-Check 'Stop application / free port' 'Pass' 'Tracked app process tree stopped; no listener on port 8080.'
            }
            else {
                $listenerPids = ($listeners | ForEach-Object { $_.OwningProcess }) -join ', '
                Write-Host "Port 8080 is still in use by PID(s): $listenerPids"
                Add-Check 'Stop application / free port' 'Fail' "Port 8080 still has listener PID(s): $listenerPids."
            }
        }
        catch {
            $stopMessage = Protect-Text -Text $_.Exception.Message
            Write-Host "Application cleanup error: $stopMessage"
            Add-Check 'Stop application / free port' 'Fail' $stopMessage
        }
    }
    else {
        Add-Check 'Stop application / free port' 'Skipped' 'Application process was not started.'
    }

    if ($mysqlPwdWasSet) {
        $env:MYSQL_PWD = $previousMysqlPwd
    }
    else {
        Remove-Item Env:MYSQL_PWD -ErrorAction SilentlyContinue
    }
    if ($null -ne $script:SecurePassword) {
        $script:SecurePassword.Dispose()
    }
    $script:SecurePassword = $null
    $script:PlainPassword = $null
    $savedPassword = $null
    $escapedPassword = $null
    $fileLines = $null
    $savedLines = $null
    $mysqlOutput = $null
}

Write-Host ''
Write-Host 'Final summary:'
$script:Checks |
    Format-Table -Property Check, @{Label = 'Pass/Fail'; Expression = { $_.'Pass/Fail' } }, Evidence -Wrap |
    Out-String -Width 200 |
    Write-Host

if ($null -ne $script:Failure -or @($script:Checks | Where-Object { $_.'Pass/Fail' -eq 'Fail' }).Count -gt 0) {
    exit 1
}
