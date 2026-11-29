$ErrorActionPreference = 'Stop'

$script:Checks = New-Object 'System.Collections.Generic.List[object]'
$script:Failure = $null
$script:Service = $null
$script:MySqlRunnerProcess = $null
$script:NewRootPassword = $null
$script:FirstSecurePassword = $null
$script:SecondSecurePassword = $null
$script:InitFilePath = $null
$script:MySqlLogPath = $null

function Add-Check {
    param(
        [string]$Name,
        [string]$Status
    )

    $script:Checks.Add([pscustomobject]@{
        Check       = $Name
        'Pass/Fail' = $Status
    })
}

function ConvertTo-PlainText {
    param([Security.SecureString]$SecurePassword)

    $pointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($SecurePassword)
    try {
        return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($pointer)
    }
    finally {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer)
        $pointer = [IntPtr]::Zero
    }
}

function Restrict-FileToCurrentUser {
    param([string]$Path)

    $currentSid = [Security.Principal.WindowsIdentity]::GetCurrent().User
    $acl = Get-Acl -LiteralPath $Path
    $acl.SetAccessRuleProtection($true, $false)
    $acl.SetOwner($currentSid)
    $rule = New-Object System.Security.AccessControl.FileSystemAccessRule(
        $currentSid,
        [System.Security.AccessControl.FileSystemRights]::FullControl,
        [System.Security.AccessControl.AccessControlType]::Allow
    )
    $acl.SetAccessRule($rule)
    Set-Acl -LiteralPath $Path -AclObject $acl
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

function Stop-ProcessTree {
    param([System.Diagnostics.Process]$RootProcess)

    if ($null -eq $RootProcess) {
        return $true
    }
    $processIds = @(Get-ProcessTreeIds -RootId $RootProcess.Id)
    [Array]::Reverse($processIds)
    foreach ($processId in $processIds) {
        Stop-Process -Id $processId -Force -ErrorAction SilentlyContinue
    }
    for ($attempt = 0; $attempt -lt 15; $attempt++) {
        $running = @(
            $processIds |
                ForEach-Object { Get-Process -Id $_ -ErrorAction SilentlyContinue }
        )
        if ($running.Count -eq 0) {
            return $true
        }
        Start-Sleep -Seconds 1
    }
    return $false
}

function Find-MySqlService {
    $services = @(
        Get-Service |
            Where-Object {
                $_.Name -match '^MySQL\d*$' -or
                $_.DisplayName -match '^MySQL Server'
            } |
            Sort-Object @{ Expression = { if ($_.Name -eq 'MySQL80') { 0 } else { 1 } } }, Name
    )
    if ($services.Count -gt 0) {
        return $services[0]
    }
    return $null
}

function Find-MySqlFile {
    param(
        [string]$PreferredPath,
        [string]$SearchRoot,
        [string]$FileName
    )

    if (Test-Path -LiteralPath $PreferredPath -PathType Leaf) {
        return $PreferredPath
    }
    if (Test-Path -LiteralPath $SearchRoot -PathType Container) {
        $match = Get-ChildItem -LiteralPath $SearchRoot -Filter $FileName -File -Recurse -ErrorAction SilentlyContinue |
            Select-Object -First 1
        if ($null -ne $match) {
            return $match.FullName
        }
    }
    return $null
}

function Start-TemporaryMySql {
    param(
        [string]$ServerPath,
        [string]$DefaultsFile,
        [string]$InitFile,
        [string]$LogFile
    )

    $quotedServer = "'" + $ServerPath.Replace("'", "''") + "'"
    $quotedDefaults = '"' + $DefaultsFile.Replace('"', '""') + '"'
    $quotedInit = '"' + $InitFile.Replace('"', '""') + '"'
    $quotedLog = "'" + $LogFile.Replace("'", "''") + "'"
    $runnerCommand = "& $quotedServer --defaults-file=$quotedDefaults --init-file=$quotedInit --console 2>&1 | ForEach-Object { `$line = [string]`$_; if (`$line -match '(?i)password|ALTER USER|IDENTIFIED BY') { `$line = '[REDACTED sensitive MySQL output]' }; Add-Content -LiteralPath $quotedLog -Value `$line -Encoding UTF8 }"
    $encodedCommand = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($runnerCommand))
    $powershellExe = (Get-Process -Id $PID).Path
    return Start-Process -FilePath $powershellExe `
        -ArgumentList @('-NoLogo', '-NoProfile', '-NonInteractive', '-EncodedCommand', $encodedCommand) `
        -WorkingDirectory (Split-Path -Parent $ServerPath) -WindowStyle Hidden -PassThru
}

try {
    $step = 'Administrator check'
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'Run VS Code as Administrator'
    }
    Add-Check 'PowerShell running as Administrator' 'Pass'

    $step = 'MySQL service and files'
    $script:Service = Find-MySqlService
    if ($null -eq $script:Service) {
        throw 'MySQL Windows service was not found.'
    }

    $myIniPath = Find-MySqlFile `
        -PreferredPath 'C:\ProgramData\MySQL\MySQL Server 8.0\my.ini' `
        -SearchRoot 'C:\ProgramData\MySQL' `
        -FileName 'my.ini'
    $mysqldPath = Find-MySqlFile `
        -PreferredPath 'C:\Program Files\MySQL\MySQL Server 8.0\bin\mysqld.exe' `
        -SearchRoot 'C:\Program Files\MySQL' `
        -FileName 'mysqld.exe'
    if ($null -eq $myIniPath) {
        throw 'my.ini was not found.'
    }
    if ($null -eq $mysqldPath) {
        throw 'mysqld.exe was not found.'
    }
    $mysqlPath = Join-Path (Split-Path -Parent $mysqldPath) 'mysql.exe'
    if (-not (Test-Path -LiteralPath $mysqlPath -PathType Leaf)) {
        throw 'mysql.exe was not found beside mysqld.exe.'
    }
    Add-Check 'MySQL service, my.ini, and executables found' 'Pass'

    $step = 'New root password confirmation'
    $script:FirstSecurePassword = Read-Host -Prompt 'New MySQL root password' -AsSecureString
    $script:SecondSecurePassword = Read-Host -Prompt 'Confirm new MySQL root password' -AsSecureString
    $firstPassword = ConvertTo-PlainText -SecurePassword $script:FirstSecurePassword
    $secondPassword = ConvertTo-PlainText -SecurePassword $script:SecondSecurePassword
    if (-not [string]::Equals($firstPassword, $secondPassword, [StringComparison]::Ordinal)) {
        throw 'The new root passwords did not match.'
    }
    if ([string]::IsNullOrEmpty($firstPassword)) {
        throw 'The new root password cannot be empty.'
    }
    if ($firstPassword -match '[\x00-\x1F]') {
        throw 'The new root password cannot contain control characters.'
    }
    $script:NewRootPassword = $firstPassword
    $firstPassword = $null
    $secondPassword = $null
    Add-Check 'New root password confirmed' 'Pass'

    $step = 'Restricted temporary init file'
    $tempDirectory = [System.IO.Path]::GetTempPath()
    $fileToken = [Guid]::NewGuid().ToString('N')
    $script:InitFilePath = Join-Path $tempDirectory "omniai-root-reset-$fileToken.sql"
    $script:MySqlLogPath = Join-Path $tempDirectory "omniai-root-reset-$fileToken.log"
    [System.IO.File]::WriteAllText($script:InitFilePath, '', [System.Text.UTF8Encoding]::new($false))
    Restrict-FileToCurrentUser -Path $script:InitFilePath
    [System.IO.File]::WriteAllText($script:MySqlLogPath, '', [System.Text.UTF8Encoding]::new($false))
    Restrict-FileToCurrentUser -Path $script:MySqlLogPath

    $escapedPassword = $script:NewRootPassword.Replace('\', '\\').Replace("'", "\'")
    $initSql = "ALTER USER 'root'@'localhost' IDENTIFIED BY '$escapedPassword';"
    [System.IO.File]::WriteAllText(
        $script:InitFilePath,
        $initSql + [Environment]::NewLine,
        [System.Text.UTF8Encoding]::new($false)
    )
    $escapedPassword = $null
    $initSql = $null
    Add-Check 'Temporary init file restricted to current user' 'Pass'

    $step = 'Temporary MySQL startup'
    $script:Service.Refresh()
    if ($script:Service.Status -ne [System.ServiceProcess.ServiceControllerStatus]::Stopped) {
        Stop-Service -Name $script:Service.Name -ErrorAction Stop
        $script:Service.WaitForStatus(
            [System.ServiceProcess.ServiceControllerStatus]::Stopped,
            [TimeSpan]::FromSeconds(30)
        )
    }

    $script:MySqlRunnerProcess = Start-TemporaryMySql `
        -ServerPath $mysqldPath `
        -DefaultsFile $myIniPath `
        -InitFile $script:InitFilePath `
        -LogFile $script:MySqlLogPath

    $ready = $false
    $deadline = (Get-Date).AddSeconds(60)
    while ((Get-Date) -lt $deadline) {
        $logText = [System.IO.File]::ReadAllText($script:MySqlLogPath)
        if ($logText -match '(?i)ready for connections') {
            $ready = $true
            break
        }
        $script:MySqlRunnerProcess.Refresh()
        if ($script:MySqlRunnerProcess.HasExited) {
            break
        }
        Start-Sleep -Seconds 1
    }
    if (-not $ready) {
        throw 'Temporary mysqld did not become ready for connections within 60 seconds.'
    }
    Add-Check 'Temporary mysqld ready for connections' 'Pass'

    $step = 'New root password login test'
    $env:MYSQL_PWD = $script:NewRootPassword
    try {
        $oldErrorActionPreference = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        $mysqlOutput = @(& $mysqlPath -u root --protocol=tcp -e 'SELECT 1;' 2>&1)
        $mysqlExitCode = $LASTEXITCODE
        $ErrorActionPreference = $oldErrorActionPreference
    }
    finally {
        Remove-Item Env:MYSQL_PWD -ErrorAction SilentlyContinue
        if ($null -ne $oldErrorActionPreference) {
            $ErrorActionPreference = $oldErrorActionPreference
        }
    }
    if ($mysqlExitCode -ne 0 -or -not (@($mysqlOutput | ForEach-Object { $_.ToString().Trim() }) -contains '1')) {
        throw 'Root login test with the new password failed.'
    }
    $mysqlOutput = $null
    Add-Check 'New root password verified with SELECT 1' 'Pass'
}
catch {
    $script:Failure = $_.Exception.Message
    Add-Check $step 'Fail'
    Write-Host "STOP: $script:Failure"
}
finally {
    Remove-Item Env:MYSQL_PWD -ErrorAction SilentlyContinue

    try {
        if ($null -ne $script:MySqlRunnerProcess) {
            if (Stop-ProcessTree -RootProcess $script:MySqlRunnerProcess) {
                Add-Check 'Temporary mysqld stopped' 'Pass'
            }
            else {
                Add-Check 'Temporary mysqld stopped' 'Fail'
                if ($null -eq $script:Failure) {
                    $script:Failure = 'Temporary mysqld could not be stopped.'
                }
            }
        }
        else {
            Add-Check 'Temporary mysqld stopped' 'Pass'
        }
    }
    catch {
        Add-Check 'Temporary mysqld stopped' 'Fail'
        if ($null -eq $script:Failure) {
            $script:Failure = 'Temporary mysqld cleanup failed.'
        }
    }

    foreach ($temporaryPath in @($script:InitFilePath, $script:MySqlLogPath)) {
        if (-not [string]::IsNullOrEmpty($temporaryPath) -and
            (Test-Path -LiteralPath $temporaryPath)) {
            try {
                Remove-Item -LiteralPath $temporaryPath -Force -ErrorAction Stop
            }
            catch {
                if ($null -eq $script:Failure) {
                    $script:Failure = 'A temporary MySQL file could not be deleted.'
                }
            }
        }
    }
    $initFileDeleted = [string]::IsNullOrEmpty($script:InitFilePath) -or
        -not (Test-Path -LiteralPath $script:InitFilePath)
    $logFileDeleted = [string]::IsNullOrEmpty($script:MySqlLogPath) -or
        -not (Test-Path -LiteralPath $script:MySqlLogPath)
    if ($initFileDeleted -and $logFileDeleted) {
        Add-Check 'Temporary init file and log deleted' 'Pass'
    }
    else {
        Add-Check 'Temporary init file and log deleted' 'Fail'
    }

    $script:NewRootPassword = $null
    $firstPassword = $null
    $secondPassword = $null
    $escapedPassword = $null
    $initSql = $null
    $mysqlOutput = $null
    $mysqlExitCode = $null
    $oldErrorActionPreference = $null
    if ($null -ne $script:FirstSecurePassword) {
        $script:FirstSecurePassword.Dispose()
    }
    if ($null -ne $script:SecondSecurePassword) {
        $script:SecondSecurePassword.Dispose()
    }
    $script:FirstSecurePassword = $null
    $script:SecondSecurePassword = $null
    $passwordStateCleared = -not (Test-Path Env:MYSQL_PWD) -and
        $null -eq $script:NewRootPassword -and
        $null -eq $script:FirstSecurePassword -and
        $null -eq $script:SecondSecurePassword -and
        $null -eq $firstPassword -and
        $null -eq $secondPassword -and
        $null -eq $escapedPassword -and
        $null -eq $initSql
    if (-not $passwordStateCleared) {
        Add-Check 'MYSQL_PWD and password variables cleared' 'Fail'
        if ($null -eq $script:Failure) {
            $script:Failure = 'MYSQL_PWD or a password variable could not be cleared.'
        }
    }
    else {
        Add-Check 'MYSQL_PWD and password variables cleared' 'Pass'
    }

    try {
        if ($null -ne $script:Service) {
            $script:Service.Refresh()
            if ($script:Service.Status -ne [System.ServiceProcess.ServiceControllerStatus]::Running) {
                Start-Service -Name $script:Service.Name -ErrorAction Stop
                $script:Service.WaitForStatus(
                    [System.ServiceProcess.ServiceControllerStatus]::Running,
                    [TimeSpan]::FromSeconds(60)
                )
            }
            $script:Service.Refresh()
            if ($script:Service.Status -ne [System.ServiceProcess.ServiceControllerStatus]::Running) {
                throw 'MySQL service is not Running after restart.'
            }
            Add-Check 'MySQL Windows service Running' 'Pass'
        }
    }
    catch {
        Add-Check 'MySQL Windows service Running' 'Fail'
        if ($null -eq $script:Failure) {
            $script:Failure = 'MySQL Windows service could not be restarted or confirmed Running.'
        }
    }

    if ($null -ne $script:MySqlRunnerProcess) {
        $script:MySqlRunnerProcess.Dispose()
    }
}

Write-Host ''
Write-Host 'Summary:'
$script:Checks |
    Format-Table -Property Check, @{ Label = 'Pass/Fail'; Expression = { $_.'Pass/Fail' } } -AutoSize |
    Out-String |
    Write-Host

if ($null -ne $script:Failure -or @($script:Checks | Where-Object { $_.'Pass/Fail' -eq 'Fail' }).Count -gt 0) {
    exit 1
}
