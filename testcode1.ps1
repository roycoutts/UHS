
# Verify 32-bit PowerShell
Write-Host "============================================" -ForegroundColor Cyan
Write-Host " MOSAIQ ODBC Connection Diagnostics" -ForegroundColor Cyan
Write-Host "============================================" -ForegroundColor Cyan

Write-Host "PowerShell Version : $($PSVersionTable.PSVersion)"
Write-Host "Architecture       : $([IntPtr]::Size * 8)-bit"
Write-Host "Process ID         : $PID"
Write-Host "Threading Mode     : $([Threading.Thread]::CurrentThread.ApartmentState)"
Write-Host "Computer           : $env:COMPUTERNAME"
Write-Host "Session            : $env:SESSIONNAME"

if ([Environment]::Is64BitProcess) {
    Write-Host "FAIL: This is a 64-bit PowerShell process." -ForegroundColor Red
    return
}

Write-Host ""
Write-Host "Enter MOSAIQ database credentials:" -ForegroundColor Cyan

# Console-based credential entry
$Username = Read-Host -Prompt "Username"
$Password = Read-Host -Prompt "Password" -AsSecureString

$Credential = New-Object System.Management.Automation.PSCredential(
    $Username,
    $Password
)

$Connection = New-Object System.Data.Odbc.OdbcConnection
$Builder = New-Object System.Data.Odbc.OdbcConnectionStringBuilder

try {
    $Builder['DSN'] = 'MOSAIQ'
    $Builder['UID'] = $Credential.UserName
    $Builder['PWD'] = $Credential.GetNetworkCredential().Password

    $Connection.ConnectionString = $Builder.ConnectionString

    Write-Host ""
    Write-Host "Testing MOSAIQ ODBC connection..." -ForegroundColor Cyan

    $Stopwatch = [System.Diagnostics.Stopwatch]::StartNew()

    $Connection.Open()

    $Stopwatch.Stop()

    Write-Host ""
    Write-Host "PASS: Database connection successful." -ForegroundColor Green
    Write-Host "Database        : $($Connection.Database)"
    Write-Host "Server          : $($Connection.DataSource)"
    Write-Host "Driver          : $($Connection.Driver)"
    Write-Host "Server Version  : $($Connection.ServerVersion)"
    Write-Host "Connection State: $($Connection.State)"
    Write-Host "Elapsed Time    : $($Stopwatch.ElapsedMilliseconds) ms"
}
catch {
    Write-Host ""
    Write-Host "FAIL: Database connection failed." -ForegroundColor Red

    $Exception = $_.Exception

    while ($null -ne $Exception) {
        Write-Host "Exception Type: $($Exception.GetType().FullName)" -ForegroundColor Yellow
        Write-Host "Message       : $($Exception.Message)" -ForegroundColor Yellow

        if ($Exception -is [System.Data.Odbc.OdbcException]) {
            foreach ($OdbcError in $Exception.Errors) {
                Write-Host "SQL State     : $($OdbcError.SQLState)"
                Write-Host "Native Error  : $($OdbcError.NativeError)"
                Write-Host "ODBC Message  : $($OdbcError.Message)"
            }
        }

        $Exception = $Exception.InnerException
    }
}
finally {
    $Connection.Close()
    $Connection.Dispose()
    $Builder.Clear()

    Remove-Variable Credential, Password, Username, Builder, Connection `
        -ErrorAction SilentlyContinue
}

Write-Host ""
Write-Host "Diagnostics completed." -ForegroundColor Cyan
