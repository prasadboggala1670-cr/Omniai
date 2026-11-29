$ErrorActionPreference = 'Stop'

$script:MysqlPath = 'C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe'
$script:RootPassword = $null
$script:SecureRootPassword = $null
$script:AppPassword = $null
$script:AppRootProcess = $null
$script:Failure = $null
$script:PreviousMysqlPwdWasSet = Test-Path Env:MYSQL_PWD
$script:PreviousMysqlPwd = [Environment]::GetEnvironmentVariable('MYSQL_PWD', 'Process')

$repoRoot = Split-Path -Parent $PSScriptRoot
$backendRoot = Join-Path $repoRoot 'backend'
$propertiesPath = Join-Path $backendRoot 'src\main\resources\application-local.properties'

function Restore-MysqlPassword {
    if ($script:PreviousMysqlPwdWasSet) {
        $env:MYSQL_PWD = $script:PreviousMysqlPwd
    }
    else {
        Remove-Item Env:MYSQL_PWD -ErrorAction SilentlyContinue
    }
}

function Protect-Text {
    param([AllowNull()][string]$Text)

    if ($null -eq $Text) {
        return ''
    }
    if (-not [string]::IsNullOrEmpty($script:RootPassword)) {
        $Text = $Text.Replace($script:RootPassword, '[REDACTED]')
    }
    if (-not [string]::IsNullOrEmpty($script:AppPassword)) {
        $Text = $Text.Replace($script:AppPassword, '[REDACTED]')
    }
    return $Text
}

function Invoke-MySql {
    param(
        [Parameter(Mandatory = $true)][string]$Arguments,
        [AllowNull()][string]$InputSql
    )

    $startInfo = New-Object System.Diagnostics.ProcessStartInfo
    $startInfo.FileName = $script:MysqlPath
    $startInfo.Arguments = $Arguments
    $startInfo.UseShellExecute = $false
    $startInfo.CreateNoWindow = $true
    $startInfo.RedirectStandardInput = $true
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $true

    $process = New-Object System.Diagnostics.Process
    $process.StartInfo = $startInfo
    try {
        if (-not $process.Start()) {
            throw 'Could not start the MySQL client.'
        }

        $stdoutTask = $process.StandardOutput.ReadToEndAsync()
        $stderrTask = $process.StandardError.ReadToEndAsync()
        if (-not [string]::IsNullOrEmpty($InputSql)) {
            $process.StandardInput.Write($InputSql)
        }
        $process.StandardInput.Close()
        $process.WaitForExit()

        return [pscustomobject]@{
            ExitCode = $process.ExitCode
            StdOut   = $stdoutTask.Result
            StdErr   = $stderrTask.Result
        }
    }
    finally {
        $InputSql = $null
        $stdoutTask = $null
        $stderrTask = $null
        $process.Dispose()
    }
}

function New-RandomPassword {
    $alphabet = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789'
    $random = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    $password = New-Object System.Text.StringBuilder
    $bytes = New-Object byte[] 1
    try {
        while ($password.Length -lt 24) {
            $random.GetBytes($bytes)
            if ($bytes[0] -lt 248) {
                [void]$password.Append($alphabet[[int]$bytes[0] % $alphabet.Length])
            }
        }
        $result = $password.ToString()
        [void]$password.Clear()
        return $result
    }
    finally {
        $random.Dispose()
        [Array]::Clear($bytes, 0, $bytes.Length)
        $result = $null
    }
}

function Get-ProcessTreeIds {
    param([int]$RootId)

    $processes = @(Get-CimInstance Win32_Process)
    $ids = @($RootId)
    do {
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
    } while ($children.Count -gt 0)

    return $ids
}

function Stop-AppProcessTree {
    param([System.Diagnostics.Process]$RootProcess)

    if ($null -eq $RootProcess) {
        return
    }
    $processIds = @(Get-ProcessTreeIds -RootId $RootProcess.Id)
    [Array]::Reverse($processIds)
    foreach ($processId in $processIds) {
        Stop-Process -Id $processId -Force -ErrorAction SilentlyContinue
    }
}

try {
    if (-not (Test-Path -LiteralPath $script:MysqlPath -PathType Leaf)) {
        throw 'The configured MySQL client was not found.'
    }
    if (-not (Test-Path -LiteralPath $propertiesPath -PathType Leaf)) {
        throw 'backend\src\main\resources\application-local.properties was not found.'
    }

    $script:SecureRootPassword = Read-Host -Prompt 'MySQL root password' -AsSecureString
    $passwordPointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($script:SecureRootPassword)
    try {
        $script:RootPassword = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($passwordPointer)
    }
    finally {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($passwordPointer)
        $script:SecureRootPassword.Dispose()
        $script:SecureRootPassword = $null
    }

    $env:MYSQL_PWD = $script:RootPassword
    try {
        $rootResult = Invoke-MySql -Arguments '-u root --protocol=tcp -e "SELECT 1;"'
    }
    finally {
        Restore-MysqlPassword
    }
    if ($rootResult.ExitCode -ne 0) {
        throw 'Wrong root password'
    }
    Write-Host 'Root login: PASS'

    $script:AppPassword = New-RandomPassword
    $setupSql = @"
CREATE DATABASE IF NOT EXISTS smartvillage_db CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS 'omniai_user'@'localhost' IDENTIFIED BY '$($script:AppPassword)';
ALTER USER 'omniai_user'@'localhost' IDENTIFIED BY '$($script:AppPassword)';
GRANT SELECT, INSERT, UPDATE, DELETE, CREATE, ALTER, INDEX, REFERENCES, DROP ON smartvillage_db.* TO 'omniai_user'@'localhost';
FLUSH PRIVILEGES;
"@

    $env:MYSQL_PWD = $script:RootPassword
    try {
        $setupResult = Invoke-MySql -Arguments '--user=root --protocol=tcp --batch' -InputSql $setupSql
    }
    finally {
        Restore-MysqlPassword
    }
    if ($setupResult.ExitCode -ne 0) {
        $setupError = Protect-Text -Text $setupResult.StdErr.Trim()
        if (-not [string]::IsNullOrWhiteSpace($setupError)) {
            Write-Host "MySQL setup error: $setupError"
        }
        throw "Failed to configure the database and omniai_user (mysql exit code $($setupResult.ExitCode))."
    }
    Write-Host 'Database, user, and scoped grants: PASS'

    $propertiesLines = [string[]]@(
        '# Local secrets. This file is ignored by Git. Never commit it.',
        'spring.datasource.password=' + $script:AppPassword
    )
    [System.IO.File]::WriteAllLines($propertiesPath, $propertiesLines, [System.Text.Encoding]::ASCII)
    $savedLines = [System.IO.File]::ReadAllLines($propertiesPath, [System.Text.Encoding]::ASCII)
    if ($savedLines.Length -ne 2 -or
        $savedLines[0] -cne '# Local secrets. This file is ignored by Git. Never commit it.' -or
        $savedLines[1] -cne ('spring.datasource.password=' + $script:AppPassword)) {
        throw 'The local properties file did not match the required two-line format.'
    }
    Write-Host "Password length: $($script:AppPassword.Length)"
    Write-Host 'Still CHANGE_ME: False'

    $env:MYSQL_PWD = $script:AppPassword
    try {
        $userResult = Invoke-MySql -Arguments '--user=omniai_user --host=localhost --protocol=tcp --batch --skip-column-names -e "SHOW DATABASES;"'
    }
    finally {
        Restore-MysqlPassword
    }
    if ($userResult.ExitCode -ne 0) {
        $userError = Protect-Text -Text $userResult.StdErr.Trim()
        if (-not [string]::IsNullOrWhiteSpace($userError)) {
            Write-Host "omniai_user login error: $userError"
        }
        throw "omniai_user login or SHOW DATABASES failed (mysql exit code $($userResult.ExitCode))."
    }
    $databaseFound = @(
        $userResult.StdOut -split '\r?\n' | ForEach-Object { $_.Trim() } |
            Where-Object { $_ -ceq 'smartvillage_db' }
    ).Count -gt 0
    if (-not $databaseFound) {
        throw 'SHOW DATABASES did not list smartvillage_db for omniai_user.'
    }
    Write-Host 'smartvillage_db listed for omniai_user: True'

    $mavenWrapper = Join-Path $backendRoot 'mvnw.cmd'
    if (-not (Test-Path -LiteralPath $mavenWrapper -PathType Leaf)) {
        throw 'backend\mvnw.cmd was not found.'
    }
    $targetDirectory = Join-Path $backendRoot 'target'
    New-Item -ItemType Directory -Force -Path $targetDirectory | Out-Null
    $startupLog = Join-Path $targetDirectory 'startup.log'
    [System.IO.File]::WriteAllText($startupLog, '', [System.Text.Encoding]::UTF8)

    $quotedWrapper = "'" + $mavenWrapper.Replace("'", "''") + "'"
    $quotedLog = "'" + $startupLog.Replace("'", "''") + "'"
    $runnerCommand = "& $quotedWrapper spring-boot:run '-Dspring-boot.run.profiles=dev,local' 2>&1 | ForEach-Object { `$line = [string]`$_; if (`$line -match '(?i)password') { `$line = '[REDACTED password-related log line]' }; Add-Content -LiteralPath $quotedLog -Value `$line -Encoding UTF8 }"
    $encodedCommand = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($runnerCommand))
    $powershellExe = (Get-Process -Id $PID).Path
    $script:AppRootProcess = Start-Process -FilePath $powershellExe `
        -ArgumentList @('-NoLogo', '-NoProfile', '-NonInteractive', '-EncodedCommand', $encodedCommand) `
        -WorkingDirectory $backendRoot -WindowStyle Hidden -PassThru

    $startupState = $null
    $deadline = (Get-Date).AddSeconds(120)
    while ((Get-Date) -lt $deadline) {
        $startupLines = @(Get-Content -LiteralPath $startupLog -ErrorAction SilentlyContinue)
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

    if ($startupState -ne 'Started') {
        throw "Spring Boot did not report Started BackendApplication within 120 seconds. Check $startupLog."
    }
    Write-Host "Application startup detected; stopping the process tree. Output is in $startupLog."
}
catch {
    $script:Failure = Protect-Text -Text $_.Exception.Message
    Write-Host "STOP: $script:Failure"
}
finally {
    Remove-Item Env:MYSQL_PWD -ErrorAction SilentlyContinue
    try {
        if ($null -ne $script:AppRootProcess) {
            Stop-AppProcessTree -RootProcess $script:AppRootProcess
        }
    }
    catch {
        Write-Host 'Cleanup error: could not stop the application process tree.'
        if ($null -eq $script:Failure) {
            $script:Failure = 'Stopping the application process tree failed.'
        }
    }

    try {
        $portFree = $false
        for ($attempt = 0; $attempt -lt 15; $attempt++) {
            $listeners = @(Get-NetTCPConnection -State Listen -LocalPort 8080 -ErrorAction Stop)
            if ($listeners.Count -eq 0) {
                $portFree = $true
                break
            }
            Start-Sleep -Seconds 1
        }

        if ($portFree) {
            Write-Host 'Port 8080 is free after application cleanup.'
        }
        else {
            $listenerPids = ($listeners | ForEach-Object { $_.OwningProcess }) -join ', '
            Write-Host "Port 8080 is still in use by PID(s): $listenerPids"
            if ($null -eq $script:Failure) {
                $script:Failure = 'Port 8080 is still in use after stopping the application process tree.'
            }
        }
    }
    catch {
        Write-Host 'Cleanup error: could not verify whether port 8080 is free.'
        if ($null -eq $script:Failure) {
            $script:Failure = 'Port 8080 verification failed.'
        }
    }

    if ($null -ne $script:SecureRootPassword) {
        $script:SecureRootPassword.Dispose()
    }
    $script:SecureRootPassword = $null
    $script:RootPassword = $null
    $script:AppPassword = $null
    $script:PreviousMysqlPwd = $null
    $passwordPointer = $null
    $setupSql = $null
    $propertiesLines = $null
    $savedLines = $null
    $setupResult = $null
    $userResult = $null
    $rootResult = $null
    $setupError = $null
    $userError = $null
    if ($null -ne $script:AppRootProcess) {
        $script:AppRootProcess.Dispose()
    }
}

if ($null -ne $script:Failure) {
    exit 1
}
