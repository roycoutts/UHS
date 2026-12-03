
#Requires -Version 5.1
#Requires -RunAsAdministrator

param (
    [string]$ServiceName = "YourServiceName",
    [int]$TimeoutSeconds = 120
)

$ErrorActionPreference = 'Stop'

$StopDuration  = $null
$StartDuration = $null
$Timeout       = [TimeSpan]::FromSeconds($TimeoutSeconds)

try {
    $Service = Get-Service -Name $ServiceName -ErrorAction Stop
    $Service.Refresh()

    Write-Host "`n============================================" -ForegroundColor Cyan
    Write-Host " SERVICE RESTART PERFORMANCE TEST" -ForegroundColor Cyan
    Write-Host "============================================" -ForegroundColor Cyan
    Write-Host "Computer     : $env:COMPUTERNAME"
    Write-Host "Service Name : $($Service.Name)"
    Write-Host "Display Name : $($Service.DisplayName)"
    Write-Host "Initial State: $($Service.Status)"
    Write-Host "Timeout      : $TimeoutSeconds seconds"
    Write-Host "============================================" -ForegroundColor Cyan

    if ($Service.Status -ne 'Running') {
        throw "Service must be Running before beginning the test."
    }

    $TestStarted = Get-Date
    $TotalTimer = [System.Diagnostics.Stopwatch]::StartNew()

    # ----------------------------------------
    # STOP SERVICE
    # ----------------------------------------

    Write-Host "`nStopping service..." -ForegroundColor Yellow

    $StopTimer = [System.Diagnostics.Stopwatch]::StartNew()

    $Service.Stop()

    $Service.WaitForStatus(
        [System.ServiceProcess.ServiceControllerStatus]::Stopped,
        $Timeout
    )

    $StopTimer.Stop()
    $StopDuration = $StopTimer.Elapsed.TotalSeconds

    $Service.Refresh()

    Write-Host "Status       : $($Service.Status)" -ForegroundColor Green
    Write-Host ("Stop Duration: {0:N3} seconds" -f $StopDuration) -ForegroundColor Green

    # ----------------------------------------
    # START SERVICE
    # ----------------------------------------

    Write-Host "`nStarting service..." -ForegroundColor Yellow

    $StartTimer = [System.Diagnostics.Stopwatch]::StartNew()

    $Service.Start()

    $Service.WaitForStatus(
        [System.ServiceProcess.ServiceControllerStatus]::Running,
        $Timeout
    )

    $StartTimer.Stop()
    $TotalTimer.Stop()

    $StartDuration = $StartTimer.Elapsed.TotalSeconds
    $TotalDuration = $TotalTimer.Elapsed.TotalSeconds

    $Service.Refresh()

    Write-Host "Status        : $($Service.Status)" -ForegroundColor Green
    Write-Host ("Start Duration: {0:N3} seconds" -f $StartDuration) -ForegroundColor Green

    # ----------------------------------------
    # RESULTS
    # ----------------------------------------

    $Results = [PSCustomObject]@{
        ComputerName       = $env:COMPUTERNAME
        ServiceName        = $Service.Name
        DisplayName        = $Service.DisplayName
        TestStarted        = $TestStarted
        TestCompleted      = Get-Date
        StopSeconds        = [Math]::Round($StopDuration, 3)
        StartSeconds       = [Math]::Round($StartDuration, 3)
        TotalSeconds       = [Math]::Round($TotalDuration, 3)
        StopMilliseconds   = [Math]::Round($StopDuration * 1000, 0)
        StartMilliseconds  = [Math]::Round($StartDuration * 1000, 0)
        FinalStatus        = $Service.Status.ToString()
        Result             = 'SUCCESS'
    }

    Write-Host "`n============================================" -ForegroundColor Cyan
    Write-Host " RESTART PERFORMANCE SUMMARY" -ForegroundColor Cyan
    Write-Host "============================================" -ForegroundColor Cyan

    $Results

}
catch {
    Write-Host "`nERROR: $($_.Exception.Message)" -ForegroundColor Red

    if ($Service) {
        $Service.Refresh()
        Write-Host "Current service status: $($Service.Status)" -ForegroundColor Yellow
    }

    Write-Host "Verify the service status before leaving the system." -ForegroundColor Yellow
}



## Running script
.\Measure-ServiceRestart.ps1 -ServiceName "Spooler"

.\Measure-ServiceRestart.ps1 -ServiceName "Spooler" -TimeoutSeconds 300

.\Measure-ServiceRestart.ps1 -ServiceName "Spooler" |
    Export-Csv -Path "C:\Temp\ServiceRestartPerformance.csv" `
               -NoTypeInformation -Append
