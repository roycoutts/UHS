& "$env:WINDIR\SysWOW64\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -STA


$Credential = Get-Credential -Message "Enter MOSAIQ database credentials"

$Connection = New-Object System.Data.Odbc.OdbcConnection

$Builder = New-Object System.Data.Odbc.OdbcConnectionStringBuilder
$Builder['DSN'] = 'MOSAIQ'
$Builder['UID'] = $Credential.UserName
$Builder['PWD'] = $Credential.GetNetworkCredential().Password

$Connection.ConnectionString = $Builder.ConnectionString
$Connection.ConnectionTimeout = 10

try {
    Write-Host "PowerShell Architecture: $([IntPtr]::Size * 8)-bit"
    Write-Host "Testing MOSAIQ ODBC connection..."

    $Connection.Open()

    Write-Host "PASS: Database connection successful." -ForegroundColor Green
    Write-Host "Database: $($Connection.Database)"
    Write-Host "Server: $($Connection.DataSource)"
    Write-Host "Driver: $($Connection.Driver)"
}
catch {
    Write-Host "FAIL: Database connection failed." -ForegroundColor Red
    Write-Host $_.Exception.Message -ForegroundColor Yellow
}
finally {
    $Connection.Dispose()
    $Builder.Clear()
    Remove-Variable Credential -ErrorAction SilentlyContinue
}


