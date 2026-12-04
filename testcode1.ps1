
#Requires -Version 5.1
#Requires -RunAsAdministrator

$ErrorActionPreference = 'Stop'

$ServiceName = "EtherFax.Eris"
$LogFolder   = "C:\Temp\ServiceRestartPerformance"

$LogFile = Join-Path $LogFolder `
    "${env:COMPUTERNAME}_${ServiceName}_History.json"

# ============================================
# HELPER: NORMALIZE DATE VALUES
# ============================================

function ConvertTo-CleanDate {
    param ($Value)

    if ($null -eq $Value) {
        return $null
    }

    # Remove legacy PowerShell object wrappers
    if ($Value.PSObject.Properties['value']) {
        $Value = $Value.value
    }

    if ($Value -is [DateTime]) {
        return $Value.ToString("o")
    }

    if ($Value -is [DateTimeOffset]) {
        return $Value.ToString("o")
    }

    $DateString = [string]$Value

    # Convert legacy Microsoft JSON dates
    if ($DateString -match '^/Date\((-?\d+)([+-]\d{4})?\)/$') {

        return [DateTimeOffset]::FromUnixTimeMilliseconds(
            [long]$Matches[1]
        ).ToLocalTime().ToString("o")
    }

    return $DateString
}

# ============================================
# HELPER: RECOVER AND NORMALIZE JSON RECORDS
# ============================================

function ConvertTo-CleanRecord {
    param ($InputRecord)

    foreach ($Item in @($InputRecord)) {

        if ($null -eq $Item) {
            continue
        }

        # Valid service restart record
        if ($Item.PSObject.Properties['ServiceName']) {

            [PSCustomObject][ordered]@{
                ComputerName      = $Item.ComputerName
                ServiceName       = $Item.ServiceName
                DisplayName       = $Item.DisplayName
                TestStarted       = ConvertTo-CleanDate $Item.TestStarted
                TestCompleted     = ConvertTo-CleanDate $Item.TestCompleted
                StopSeconds       = $Item.StopSeconds
                StartSeconds      = $Item.StartSeconds
                TotalSeconds      = $Item.TotalSeconds
                StopMilliseconds  = $Item.StopMilliseconds
                StartMilliseconds = $Item.StartMilliseconds
                FinalStatus       = $Item.FinalStatus
                Result            = $Item.Result
            }

            continue
        }

        # Recover nested PowerShell array wrappers
        if ($Item.PSObject.Properties['value']) {
            ConvertTo-CleanRecord -InputRecord $Item.value
            continue
        }

        if ($Item -is [array]) {
            ConvertTo-CleanRecord -InputRecord $Item
            continue
        }

        throw "Unrecognized record in JSON history."
    }
}

# ============================================
# INITIALIZE
# ============================================

if (-not (Test-Path -LiteralPath $LogFolder)) {
    New-Item -Path $LogFolder `
        -ItemType Directory -Force | Out-Null
}

$History = New-Object 'System.Collections.Generic.List[object]'

# ============================================
# LOAD AND REPAIR EXISTING HISTORY
# ============================================

if (Test-Path -LiteralPath $LogFile) {

    $Content = Get-Content -LiteralPath $LogFile -Raw

    if (-not [string]::IsNullOrWhiteSpace($Content)) {

        $ExistingData = ConvertFrom-Json `
            -InputObject $Content -ErrorAction Stop

        $RecoveredRecords = @(
            ConvertTo-CleanRecord -InputRecord $ExistingData
        )

        foreach ($Record in $RecoveredRecords) {
            $History.Add($Record)
        }

        Write-Host "Loaded $($History.Count) historical records." `
            -ForegroundColor Cyan
    }

    # Preserve the original history before modifying it
    Copy-Item -LiteralPath $LogFile `
        -Destination "$LogFile.bak" -Force
}

# ============================================
# EXECUTE SERVICE RESTART TEST
# ============================================

$Result = & "$PSScriptRoot\Measure-ServiceRestart.ps1" `
    -ServiceName $ServiceName

if ($null -eq $Result) {
    Write-Warning "No test results returned. History not modified."
    return
}

# ============================================
# APPEND CLEAN RECORD
# ============================================

foreach ($Record in @(ConvertTo-CleanRecord $Result)) {
    $History.Add($Record)
}

# ============================================
# SERIALIZE CLEAN ARRAY
# ============================================

$CleanArray = $History.ToArray()

$Json = ConvertTo-Json `
    -InputObject $CleanArray `
    -Depth 5

$TempFile = "$LogFile.tmp"

Set-Content -LiteralPath $TempFile `
    -Value $Json -Encoding UTF8

Move-Item -LiteralPath $TempFile `
    -Destination $LogFile -Force

# ============================================
# DISPLAY RESULTS
# ============================================

Write-Host "`nJSON history saved successfully." `
    -ForegroundColor Green

Write-Host "File    : $LogFile"
Write-Host "Records : $($History.Count)"

$History | Format-Table `
    TestStarted,
    StopSeconds,
    StartSeconds,
    TotalSeconds,
    FinalStatus,
    Result -AutoSize
