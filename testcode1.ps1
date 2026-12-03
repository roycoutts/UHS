#region Helper Function: Wait-FileUnlock
    function Wait-FileUnlock {
        param (
            [Parameter(Mandatory=$true)]
            [string]$Path,
        
            [int]$TimeoutSeconds = 1,
            [int]$RetryDelaySeconds = 5
        )

        $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()

        # Create the file if it does not exist so we can check locks on it
        if (-not (Test-Path -Path $Path)) {
            $null = New-Item -ItemType File -Path $Path -Force
            return
        }

        while ($stopwatch.Elapsed.TotalSeconds -lt $TimeoutSeconds) {
            try {
                # Try to open the file with no sharing allowed
                $stream = [System.IO.File]::Open($Path, 'Open', 'ReadWrite', 'None')
                if ($stream) {
                    $stream.Close()
                    $stream.Dispose()
                    return # File is accessible and free!
                }
            }
            catch {
                # File is locked; wait and try again
                Start-Sleep -Seconds $RetryDelaySeconds
            }
        }
    
        throw "Timeout: The file '$Path' remained locked for more than $TimeoutSeconds seconds."
    }
#endregion Helper Function: Wait-FileUnlock

#region Helper Function: Write-Log
<#
    function Write-Log {
        [CmdletBinding()]
        param(
            [Parameter(Mandatory=$true)]
            [ValidateSet('Info', 'Warning', 'Error', 'Debug')]
            [string]$Level,
            [Parameter(Mandatory=$true)]
            [string]$Message,
            [string]$LogFile = "\\wmhfilesrv\GROUPSHARES\Ancillary Systems\3rd Party Applications\Mosaiq\UHS RAD ONC MONTHLY REPORTS\MONTHLY DATA\script_log.json"
        )

        # Create structured object with metadata
        $logEntry = [PSCustomObject]@{
            Timestamp = (Get-Date -Format "yyyy-MM-dd HH:mm:ss")
            Level     = $Level.ToUpper()
            Message   = $Message
            User      = $env:USERNAME
            Computer  = $env:COMPUTERNAME
        }

        # Output to JSON file and console
        #$logEntry | ConvertTo-Json -Compress | Out-File -FilePath $LogFile -Append -Encoding utf8

        $jsonData = $ReportStatus | ConvertTo-Json -Compress
        $maxAttempts = 5
        $attempt = 0
        $writeSuccess = $false

        while (-not $writeSuccess -and $attempt -lt $maxAttempts) {
            try {
                $attempt++
                # Attempt to append to the file
                $jsonData | Out-File -FilePath $LogFile -Append -Encoding utf8 -ErrorAction Stop
                $writeSuccess = $true
            }
            catch [System.IO.IOException] {
                if ($attempt -ge $maxAttempts) {
                    Write-Error "Failed to write to log after $maxAttempts attempts due to file lock."
                    throw $_
                }
                Start-Sleep -Milliseconds 200
            }
        }



        $color = switch ($Level) { 'Info' {'White'}; 'Warning' {'Yellow'}; 'Error' {'Red'}; 'Debug' {'Gray'} }
        Write-Host "[$($logEntry.Timestamp)] [$($logEntry.Level)] $Message" -ForegroundColor $color
    }
#>

function Write-Log {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)]
        [ValidateSet('Info', 'Warning', 'Error', 'Debug')]
        [string]$Level,
        [Parameter(Mandatory=$true)]
        [string]$Message,
        [string]$LogFile = "\\wmhfilesrv\GROUPSHARES\Ancillary Systems\3rd Party Applications\Mosaiq\UHS RAD ONC MONTHLY REPORTS\MONTHLY DATA\script_log.json"
    )

    # 1. Create the structured log object
    $logEntry = [PSCustomObject]@{
        Timestamp = (Get-Date -Format "yyyy-MM-dd HH:mm:ss")
        Level     = $Level.ToUpper()
        Message   = $Message
        User      = $env:USERNAME
        Computer  = $env:COMPUTERNAME
    }

    $maxAttempts = 5
    $attempt = 0
    $writeSuccess = $false

    # 2. Safely read, append, and rewrite the JSON array
    while (-not $writeSuccess -and $attempt -lt $maxAttempts) {
        try {
            $attempt++
            
            # Initialize or read existing logs
            $logDataset = @()
            if (Test-Path -Path $LogFile) {
                $fileContent = Get-Content -Raw -Path $LogFile -ErrorAction Stop
                if (-not [string]::IsNullOrWhiteSpace($fileContent)) {
                    # Convert existing JSON back to a PowerShell array
                    $logDataset = ConvertFrom-Json -InputObject $fileContent -ErrorAction Stop
                    # Ensure it stays an array even if it only has 1 item
                    if ($logDataset -isnot [array]) { $logDataset = @($logDataset) }
                }
            }

            # Append the new log entry to the dataset array
            $logDataset += $logEntry

            # Convert the entire updated array back to JSON and overwrite the file
            $logDataset | ConvertTo-Json -Compress -Depth 10 | Out-File -FilePath $LogFile -Encoding utf8 -ErrorAction Stop
            $writeSuccess = $true
        }
        catch {
            if ($attempt -ge $maxAttempts) {
                Write-Error "Failed to write to log after $maxAttempts attempts. Error: $_"
                throw $_
            }
            Start-Sleep -Milliseconds 200
        }
    }

    # 3. Console Output
    $color = switch ($Level) { 'Info' {'White'}; 'Warning' {'Yellow'}; 'Error' {'Red'}; 'Debug' {'Gray'} }
    Write-Host "[$($logEntry.Timestamp)] [$($logEntry.Level)] $Message" -ForegroundColor $color
}

#endregion Helper Function: Write-Log

#region Script Housekeeping

    # Example Usage
    Write-Log -Level Info -Message "Script started."

    # Check if the current process path matches the 32-bit (SysWOW64) PowerShell path
    $expectedPath = "$env:SystemRoot\syswow64\WindowsPowerShell\v1.0\powershell.exe"
    Write-Log -Level Info -Message "Verify Script Launch is 32-bit Compatible"

    if ($PSHOME -notlike "*SysWOW64*") {
        Write-Log -Level Warning -Message  "Restarting script in 32-bit mode..."
    
        # Launch the 32-bit process with the current script's file path and arguments
        Start-Process -FilePath $expectedPath -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
        Write-Log -Level Info -Message "Start-Process -FilePath $($expectedPath) -NoProfile -ExecutionPolicy Bypass -File $($PSCommandPath)"

        # Exit the current 64-bit session
        exit
    }
    Write-Log -Level Info -Message "Running in 32-bit mode: $($PSHOME)"

#endregion Script Housekeeping

#region Load Paths and Assemblies

    # LOAD PATHS TO CRYSTAL REPORTS
    $PathRpt1 = "\\wmhfilesrv\GROUPSHARES\Ancillary Systems\3rd Party Applications\Mosaiq\UHS RAD ONC MONTHLY REPORTS\CRYSTAL REPORTS\Yearly_Patient_and_Treatment_Count_(2026).rpt"
    $PathRpt2 = "\\wmhfilesrv\GROUPSHARES\Ancillary Systems\3rd Party Applications\Mosaiq\UHS RAD ONC MONTHLY REPORTS\CRYSTAL REPORTS\SRS_Patient_and_Treatment_Count_(2026).rpt"
    $PathRpt3 = "\\wmhfilesrv\GROUPSHARES\Ancillary Systems\3rd Party Applications\Mosaiq\UHS RAD ONC MONTHLY REPORTS\CRYSTAL REPORTS\SIMS_1_Prod_Month_CT_Count_Summary_(2026).rpt"
    $PathRpt4 = "\\wmhfilesrv\GROUPSHARES\Ancillary Systems\3rd Party Applications\Mosaiq\UHS RAD ONC MONTHLY REPORTS\CRYSTAL REPORTS\1_Prod_Month_Tx_Count_Summary_(PATTY_TrueBeam)_(2026).rpt"
    $PathRpt5 = "\\wmhfilesrv\GROUPSHARES\Ancillary Systems\3rd Party Applications\Mosaiq\UHS RAD ONC MONTHLY REPORTS\CRYSTAL REPORTS\1_Prod_Month_Tx_Count_Summary_(PATTY)_(2026).rpt"
    $PathRpt6 = "\\wmhfilesrv\GROUPSHARES\Ancillary Systems\3rd Party Applications\Mosaiq\UHS RAD ONC MONTHLY REPORTS\CRYSTAL REPORTS\1_Prod_Month_Tx_Count_Summary_(TrueBeam)_(2026).rpt"
    $PathRpt7 = "\\wmhfilesrv\GROUPSHARES\Ancillary Systems\3rd Party Applications\Mosaiq\UHS RAD ONC MONTHLY REPORTS\CRYSTAL REPORTS\3_Prod_Diag_Tx_Count_Diag_Analysis_(2025).rpt"
    $PathRpt8 = "\\wmhfilesrv\GROUPSHARES\Ancillary Systems\3rd Party Applications\Mosaiq\UHS RAD ONC MONTHLY REPORTS\CRYSTAL REPORTS\3_Prod_Diag_Tx_Count_Diag_Analysis_(2026).rpt"
    $PathRpt9 = "\\wmhfilesrv\GROUPSHARES\Ancillary Systems\3rd Party Applications\Mosaiq\UHS RAD ONC MONTHLY REPORTS\CRYSTAL REPORTS\SIMS_by_Dx_(2026).SQL"
    Write-Log -Level Info -Message "Loading Crystal Reports Paths:`n$($PathRpt1)`n$($PathRpt2)`n$($PathRpt3)`n$($PathRpt4)`n$($PathRpt5)`n$($PathRpt6)`n$($PathRpt7)`n$($PathRpt8)`n$($PathRpt9)"

    # LOAD PATHS TO ASSEMBLIES
    $PathAss1 = "\\wmhfilesrv\GROUPSHARES\Ancillary Systems\3rd Party Applications\Mosaiq\UHS RAD ONC MONTHLY REPORTS\CRYSTAL REPORTS\Assembly\CrystalDecisions.CrystalReports.Engine.dll"
    $PathAss2 = "\\wmhfilesrv\GROUPSHARES\Ancillary Systems\3rd Party Applications\Mosaiq\UHS RAD ONC MONTHLY REPORTS\CRYSTAL REPORTS\Assembly\CrystalDecisions.Shared.dll"
    Write-Log -Level Info -Message "Loading Assembly Paths:`n$($PathAss1)`n$($PathAss2)"

    # LOAD ASSEMBLIES - CrystalDecisions CrystalReports
    Add-Type -Path $PathAss1
    Add-Type -Path $PathAss2
    Write-Log -Level Info -Message "Loading Assemblies:`n$($PathAss1)`n$($PathAss2)"

#endregion Load Paths and Assemblies

#region Date Helper

    # DATE HELPER FUNCTIONS
    function Get-FirstDayOfYear             { return (Get-Date -Day 1 -Month 1).ToString("yyyy-MM-dd") }
    function Get-FirstDayOfYearPreviousYear { return (Get-Date -Day 1 -Month 1).AddYears(-1).ToString("yyyy-MM-dd") }
    function Get-EndOfMonth                 { return (Get-Date -Day 1).AddDays(-1).ToString("yyyy-MM-dd") }
    function Get-EndOfMonthPreviousYear     { return (Get-Date -Day 1).AddYears(-1).AddDays(-1).ToString("yyyy-MM-dd") }
    function Get-BeginOfMonth               { return (Get-Date -Day 1).AddMonths(-1).ToString("yyyy-MM-dd") }
    function Get-BeginOfMonthPreviousYear   { return (Get-Date -Day 1).AddYears(-1).AddMonths(-1).ToString("yyyy-MM-dd") }
    Write-Log -Level Info -Message "First Day of Year              :$(Get-FirstDayOfYear)"
    Write-Log -Level Info -Message "First Day of Year Previous Year:$(Get-FirstDayOfYearPreviousYear)"
    Write-Log -Level Info -Message "End of Month                   :$(Get-EndOfMonth)"
    Write-Log -Level Info -Message "End of Month Previous Year     :$(Get-EndOfMonthPreviousYear)"
    Write-Log -Level Info -Message "Begin of Month                 :$(Get-BeginOfMonth)"
    Write-Log -Level Info -Message "Begin of Month Previous Year   :$(Get-BeginOfMonthPreviousYear)"

#endregion Date Helper

#region Select Value

    function Select-Value {
        param (
            [ValidateSet("Holidays_Off", "Weekends_Worked", "PASSWORD")]
            [string]$CorrectionDaysType
        )
        Write-Log -Level Info -Message "Select-Value"
        Add-Type -AssemblyName System.Windows.Forms
        Add-Type -AssemblyName System.Drawing

        # Create the Form
        $form = New-Object System.Windows.Forms.Form
        $form.Text = "Select Value - $($CorrectionDaysType)"
        $form.Size = New-Object System.Drawing.Size(350,250)
        $form.StartPosition = "CenterScreen"
        $form.FormBorderStyle = "FixedDialog"
        $form.MaximizeBox = $false

        # Create the Number Picker (NumericUpDown)
        $numPicker = New-Object System.Windows.Forms.NumericUpDown
        $numPicker.Location = New-Object System.Drawing.Point(85,20)
        $numPicker.Minimum = 0
        $numPicker.Maximum = 5
        $numPicker.Value = 0
        $form.Controls.Add($numPicker)

        # Create Password Field
        $txtPass = New-Object System.Windows.Forms.TextBox
        $txtPass.Location = New-Object System.Drawing.Point(20,20)
        $txtPass.Size = New-Object System.Drawing.Size(100,20)
        $txtPass.UseSystemPasswordChar = $true
        $txtPass.Visible = $false
        $form.Controls.Add($txtPass)

        # OK Button
        $okButton = New-Object System.Windows.Forms.Button
        $okButton.Location = New-Object System.Drawing.Point(30,70)
        $okButton.Size = New-Object System.Drawing.Size(75,23)
        $okButton.Text = "OK"
        $okButton.DialogResult = [System.Windows.Forms.DialogResult]::OK
        $form.AcceptButton = $okButton
        $form.Controls.Add($okButton)

        # Cancel Button
        $cancelButton = New-Object System.Windows.Forms.Button
        $cancelButton.Location = New-Object System.Drawing.Point(120,70)
        $cancelButton.Size = New-Object System.Drawing.Size(75,23)
        $cancelButton.Text = "Cancel"
        $cancelButton.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
        $form.CancelButton = $cancelButton
        $form.Controls.Add($cancelButton)

        if ($CorrectionDaysType -eq "PASSWORD") { $numPicker.Visible = $false  ;$txtPass.Visible = $true} else { $txtPass.Visible = $false ; $numPicker.Visible = $true}

        # Show the window and capture result
        $result = $form.ShowDialog()

        if ($result -eq [System.Windows.Forms.DialogResult]::OK) {
            if ($txtPass.Visible) {$txtPass}
            $selectedValue = $numPicker.Value
            Write-Host "You selected: $selectedValue" -ForegroundColor Green
        } else {
            Write-Host "Action Canceled" -ForegroundColor Red
        }
        return $selectedValue
    }

#endregion Select Value

#region Load Report

    # LOAD REPORT HELPER
    function Load-Report {
        param (
            [string]$ReportPath
        )
        Write-Log -Level Info -Message "Load-Report: $($ReportPath)"
        # Initialize and load the report
        $report = New-Object CrystalDecisions.CrystalReports.Engine.ReportDocument
        $report.Load($ReportPath)
        return $report
    }

#endregion Load Report

#region LOGON INFO

    # SET LOGON INFO HELPER
    function Set-LogonInfo {
        param (
            $report
        )
        Write-Log -Level Info -Message "Set-LogonInfo"
        foreach ($table in $report.Database.Tables) {
            Write-Log -Level Info -Message "Looping through Database.Tables in Report"
            $layout = $table.LogOnInfo
            $connInfo = $layout.ConnectionInfo
    
            # Use .Set instead of .Add for the LogonProperties collection
            $connInfo.LogonProperties.Set("DSN", "MOSAIQ")
            $connInfo.LogonProperties.Set("UseDSNProperties", "True")
    
            # Set the main properties
            $connInfo.ServerName   = "MOSAIQ"
            $connInfo.DatabaseName = "MOSAIQ"
            $connInfo.UserID       = "mosaiquser"
            $connInfo.Password     = "M0sa1quseR"
    
            # Apply to the table
            $table.ApplyLogOnInfo($layout)
        }

        # DO THE SAME FOR SUBREPORTS
        foreach ($subreport in $report.Subreports) {
            Write-Log -Level Info -Message "Looping through Subreports in Report"
            foreach ($subTable in $subreport.Database.Tables) {
                Write-Log -Level Info -Message "Looping through Database.Tables in Subreport"
                $subLayout = $subTable.LogOnInfo
                $subConn = $subLayout.ConnectionInfo
                $subConn.LogonProperties.Set("DSN", "MOSAIQ")
                $subConn.LogonProperties.Set("UseDSNProperties", "True")
                $subConn.ServerName   = "MOSAIQ"
                $subConn.DatabaseName = "MOSAIQ"
                $subConn.UserID       = "mosaiquser"
                $subConn.Password     = "M0sa1quseR"
                $subTable.ApplyLogOnInfo($subLayout)
            }
        }
        return $report
    }

#endregion LOGON INFO

#region CONNECTION INFO

    # SET CONNECTION INFO HELPER
    function Set-ConnectionInfo {
        param (
            $report
        )
        Write-Log -Level Info -Message "Set-ConnectionInfo"
        foreach ($table in $report.Database.Tables) {
            Write-Log -Level Info -Message "Looping through Database.Tables in Report"
            $layout = $table.LogOnInfo
            $connInfo = $layout.ConnectionInfo
    
            # Use .Set instead of .Add for the LogonProperties collection
            $connInfo.LogonProperties.Set("DSN", "MOSAIQ")
            $connInfo.LogonProperties.Set("UseDSNProperties", "True")
    
            # Set the main properties
            $connInfo.ServerName   = "MOSAIQ"
            $connInfo.DatabaseName = "MOSAIQ"
            $connInfo.UserID       = "mosaiquser"
            $connInfo.Password     = "M0sa1quseR"
    
            # Apply to the table
            $table.ApplyLogOnInfo($layout)
        }

        # DO THE SAME FOR SUBREPORTS
        foreach ($subreport in $report.Subreports) {
            Write-Log -Level Info -Message "Looping through Subreports in Report"
            foreach ($subTable in $subreport.Database.Tables) {
                Write-Log -Level Info -Message "Looping through Database.Tables in Subreport"
                $subLayout = $subTable.LogOnInfo
                $subConn = $subLayout.ConnectionInfo
                $subConn.LogonProperties.Set("DSN", "MOSAIQ")
                $subConn.LogonProperties.Set("UseDSNProperties", "True")
                $subConn.ServerName   = "MOSAIQ"
                $subConn.DatabaseName = "MOSAIQ"
                $subConn.UserID       = "mosaiquser"
                $subConn.Password     = "M0sa1quseR"
                $subTable.ApplyLogOnInfo($subLayout)
            }
        }
        return $report
    }

#endregion CONNECTION INFO

#region Correction Days Prompt

    # Prompt for days not worked during the week (Subtract)
    $Holidays_Off    = Select-Value -CorrectionDaysType Holidays_Off
    Write-Log -Level Info -Message "Holidays Off: $($Holidays_Off)"

    # Prompt for days worked during the weekend (Add)
    $Weekends_Worked = Select-Value -CorrectionDaysType Weekends_Worked
    Write-Log -Level Info -Message "Weekends Worked: $($Weekends_Worked)"

    # Compute Correction Days
    $Correction_Days = ( [int]$Weekends_Worked - [int]$Holidays_Off )
    Write-Log -Level Info -Message "Weekends Worked [ $($Weekends_Worked) ]  minus(-)  Holidays Off [ $($Holidays_Off) ]  equals(=)  Correction Days [ $($Correction_Days) ]"

#endregion Correction Days Prompt

#region SET PARAMS

    # SET PARAMETERS
    $LoadRpt1 = Load-Report -ReportPath $PathRpt1 # Yearly_Patient_and_Treatment_Count_(2026).rpt             | 
    $LoadRpt1.SetParameterValue("Report_Start_Date",     (Get-FirstDayOfYear))
    $LoadRpt1.SetParameterValue("Report_End_Date",       (Get-EndOfMonth))
    Write-Log -Level Info -Message "Yearly_Patient_and_Treatment_Count_(2026).rpt"
    Write-Log -Level Info -Message "  Report_Start_Date: $(Get-FirstDayOfYear)"
    Write-Log -Level Info -Message "  Report_End_Date  : $(Get-EndOfMonth)"

    $LoadRpt2 = Load-Report -ReportPath $PathRpt2 # SRS_Patient_and_Treatment_Count_(2026).rpt                | Report_Start_Date, Report_End_Date
    $LoadRpt2.SetParameterValue("Report_Start_Date",     (Get-FirstDayOfYear))
    $LoadRpt2.SetParameterValue("Report_End_Date",       (Get-EndOfMonth))
    Write-Log -Level Info -Message "SRS_Patient_and_Treatment_Count_(2026).rpt"
    Write-Log -Level Info -Message "  Report_Start_Date: $(Get-FirstDayOfYear)"
    Write-Log -Level Info -Message "  Report_End_Date  : $(Get-EndOfMonth)"

    $LoadRpt3 = Load-Report -ReportPath $PathRpt3 # SIMS_1_Prod_Month_CT_Count_Summary_(2026).rpt             | Machine_Name, Report_Start_Date
    $LoadRpt3.SetParameterValue("Machine_Name",          "Simulator")
    $LoadRpt3.SetParameterValue("Report_Start_Date",     (Get-BeginOfMonth))
    Write-Log -Level Info -Message "SIMS_1_Prod_Month_CT_Count_Summary_(2026).rpt"
    Write-Log -Level Info -Message "  Machine_Name     : Simulator"
    Write-Log -Level Info -Message "  Report_Start_Date: $(Get-BeginOfMonth)"

    $LoadRpt4 = Load-Report -ReportPath $PathRpt4 # 1_Prod_Month_Tx_Count_Summary_(PATTY_TrueBeam)_(2026).rpt | Machine_Name, Report_Start_Date, Enter_Correction_Days
    $LoadRpt4.SetParameterValue("Machine_Name",          "PATTY+TB")
    $LoadRpt4.SetParameterValue("Report_Start_Date",     (Get-BeginOfMonth))
    $LoadRpt4.SetParameterValue("Enter_Correction_Days", $Correction_Days)
    Write-Log -Level Info -Message "1_Prod_Month_Tx_Count_Summary_(PATTY_TrueBeam)_(2026).rpt"
    Write-Log -Level Info -Message "  Machine_Name         : PATTY+TB"
    Write-Log -Level Info -Message "  Report_Start_Date    : $(Get-BeginOfMonth)"
    Write-Log -Level Info -Message "  Enter_Correction_Days: $($Correction_Days)"

    $LoadRpt5 = Load-Report -ReportPath $PathRpt5 # 1_Prod_Month_Tx_Count_Summary_(PATTY)_(2026).rpt          | Machine_Name, Report_Start_Date, Enter_Correction_Days
    $LoadRpt5.SetParameterValue("Machine_Name",          "PATTY")
    $LoadRpt5.SetParameterValue("Report_Start_Date",     (Get-BeginOfMonth))
    $LoadRpt5.SetParameterValue("Enter_Correction_Days", $Correction_Days)
    Write-Log -Level Info -Message "1_Prod_Month_Tx_Count_Summary_(PATTY)_(2026).rpt"
    Write-Log -Level Info -Message "  Machine_Name         : PATTY"
    Write-Log -Level Info -Message "  Report_Start_Date    : $(Get-BeginOfMonth)"
    Write-Log -Level Info -Message "  Enter_Correction_Days: $($Correction_Days)"

    $LoadRpt6 = Load-Report -ReportPath $PathRpt6 # 1_Prod_Month_Tx_Count_Summary_(TrueBeam)_(2026).rpt       | Machine_Name, Report_Start_Date, Enter_Correction_Days
    $LoadRpt6.SetParameterValue("Machine_Name",          "TrueBeam")
    $LoadRpt6.SetParameterValue("Report_Start_Date",     (Get-BeginOfMonth))
    $LoadRpt6.SetParameterValue("Enter_Correction_Days", $Correction_Days)
    Write-Log -Level Info -Message "1_Prod_Month_Tx_Count_Summary_(TrueBeam)_(2026).rpt"
    Write-Log -Level Info -Message "  Machine_Name         : TrueBeam"
    Write-Log -Level Info -Message "  Report_Start_Date    : $(Get-BeginOfMonth)"
    Write-Log -Level Info -Message "  Enter_Correction_Days: $($Correction_Days)"

    $LoadRpt7 = Load-Report -ReportPath $PathRpt7 # 3_Prod_Diag_Tx_Count_Diag_Analysis_(2025).rpt             | Report_Start_Date, Report_End_Date
    $LoadRpt7.SetParameterValue("Report_Start_Date",     (Get-FirstDayOfYearPreviousYear))
    $LoadRpt7.SetParameterValue("Report_End_Date",       (Get-EndOfMonthPreviousYear))
    Write-Log -Level Info -Message "3_Prod_Diag_Tx_Count_Diag_Analysis_(2025).rpt"
    Write-Log -Level Info -Message "  Report_Start_Date: $(Get-FirstDayOfYearPreviousYear)"
    Write-Log -Level Info -Message "  Report_End_Date  : $(Get-EndOfMonthPreviousYear)"

    $LoadRpt8 = Load-Report -ReportPath $PathRpt8 # 3_Prod_Diag_Tx_Count_Diag_Analysis_(2026).rpt             | Report_Start_Date, Report_End_Date
    $LoadRpt8.SetParameterValue("Report_Start_Date",     (Get-FirstDayOfYear))
    $LoadRpt8.SetParameterValue("Report_End_Date",       (Get-EndOfMonth))
    Write-Log -Level Info -Message "3_Prod_Diag_Tx_Count_Diag_Analysis_(2026).rpt"
    Write-Log -Level Info -Message "  Report_Start_Date: $(Get-FirstDayOfYear)"
    Write-Log -Level Info -Message "  Report_End_Date  : $(Get-EndOfMonth)"

#endregion SET PARAMS

#region SET LOGON INFO

    # SET LOGON INFO
    Write-Log -Level Info -Message "SET LOGON INFO"
    $LogonRpt1 = Set-LogonInfo -report $LoadRpt1
    $LogonRpt2 = Set-LogonInfo -report $LoadRpt2
    $LogonRpt3 = Set-LogonInfo -report $LoadRpt3
    $LogonRpt4 = Set-LogonInfo -report $LoadRpt4
    $LogonRpt5 = Set-LogonInfo -report $LoadRpt5
    $LogonRpt6 = Set-LogonInfo -report $LoadRpt6
    $LogonRpt7 = Set-LogonInfo -report $LoadRpt7
    $LogonRpt8 = Set-LogonInfo -report $LoadRpt8

#endregion SET LOGON INFO

#region SET CONNECTION INFO

    # SET CONNECTION INFO
    Write-Log -Level Info -Message "SET CONNECTION INFO"
    $ConnRpt1 = Set-ConnectionInfo -report $LogonRpt1
    $ConnRpt2 = Set-ConnectionInfo -report $LogonRpt2
    $ConnRpt3 = Set-ConnectionInfo -report $LogonRpt3
    $ConnRpt4 = Set-ConnectionInfo -report $LogonRpt4
    $ConnRpt5 = Set-ConnectionInfo -report $LogonRpt5
    $ConnRpt6 = Set-ConnectionInfo -report $LogonRpt6
    $ConnRpt7 = Set-ConnectionInfo -report $LogonRpt7
    $ConnRpt8 = Set-ConnectionInfo -report $LogonRpt8

#endregion SET CONNECTION INFO

#region SET EXPORT FORMAT TYPES

    # EXPORT FORMAT TYPES
    Write-Log -Level Info -Message "SET EXPORT FORMAT TYPES"
    $CSV         = [CrystalDecisions.Shared.ExportFormatType]::CharacterSeparatedValues
    $RPT         = [CrystalDecisions.Shared.ExportFormatType]::CrystalReport
    $RTFE        = [CrystalDecisions.Shared.ExportFormatType]::EditableRTF
    $XLS         = [CrystalDecisions.Shared.ExportFormatType]::Excel
    $XLSdataonly = [CrystalDecisions.Shared.ExportFormatType]::ExcelRecord
    $XLSX        = [CrystalDecisions.Shared.ExportFormatType]::ExcelWorkbook
    $HTML32      = [CrystalDecisions.Shared.ExportFormatType]::HTML32
    $HTML40      = [CrystalDecisions.Shared.ExportFormatType]::HTML40
    $NOFMT       = [CrystalDecisions.Shared.ExportFormatType]::NoFormat
    $PDF         = [CrystalDecisions.Shared.ExportFormatType]::PortableDocFormat
    $RTF         = [CrystalDecisions.Shared.ExportFormatType]::RichText
    $RPTR        = [CrystalDecisions.Shared.ExportFormatType]::RPTR
    $TABTXT      = [CrystalDecisions.Shared.ExportFormatType]::TabSeperatedText
    $TXT         = [CrystalDecisions.Shared.ExportFormatType]::Text
    $DOC         = [CrystalDecisions.Shared.ExportFormatType]::WordForWindows
    $XML         = [CrystalDecisions.Shared.ExportFormatType]::Xml

#endregion SET EXPORT FORMAT TYPES

#region CREATE OUTPUT FILENAMES

    # CREATE OUTPUT FILENAMES
    $MonthlyDataOut = "\\wmhfilesrv\GROUPSHARES\Ancillary Systems\3rd Party Applications\Mosaiq\UHS RAD ONC MONTHLY REPORTS\MONTHLY DATA\"
    $TS             = (Get-Date).ToString("yyyyMMdd-HHmm")
    $OutRpt1        = "$($MonthlyDataOut)$($TS)-Yearly_Patient_and_Treatment_Count_(2026).xls"
    $OutRpt2        = "$($MonthlyDataOut)$($TS)-SRS_Patient_and_Treatment_Count_(2026).xls"
    $OutRpt3        = "$($MonthlyDataOut)$($TS)-SIMS_1_Prod_Month_CT_Count_Summary_(2026).xls"
    $OutRpt4        = "$($MonthlyDataOut)$($TS)-1_Prod_Month_Tx_Count_Summary_(PATTY_TrueBeam)_(2026).xls"
    $OutRpt5        = "$($MonthlyDataOut)$($TS)-1_Prod_Month_Tx_Count_Summary_(PATTY)_(2026).xls"
    $OutRpt6        = "$($MonthlyDataOut)$($TS)-1_Prod_Month_Tx_Count_Summary_(TrueBeam)_(2026).xls"
    $OutRpt7        = "$($MonthlyDataOut)$($TS)-3_Prod_Diag_Tx_Count_Diag_Analysis_(2025).xls"
    $OutRpt8        = "$($MonthlyDataOut)$($TS)-3_Prod_Diag_Tx_Count_Diag_Analysis_(2026).xls"
    Write-Log -Level Info -Message "CREATE OUTPUT FILENAMES`n$($OutRpt1)`n$($OutRpt2)`n$($OutRpt3)`n$($OutRpt4)`n$($OutRpt5)`n$($OutRpt6)`n$($OutRpt7)`n$($OutRpt8)"

#endregion CREATE OUTPUT FILENAMES

#region EXPORT REPORTS

    # EXPORT REPORTS
    Write-Log -Level Info -Message "EXPORT REPORTS"
    $ConnRpt1.ExportToDisk($XLS, $OutRpt1)
    $ConnRpt2.ExportToDisk($XLS, $OutRpt2)
    $ConnRpt3.ExportToDisk($XLS, $OutRpt3)
    $ConnRpt4.ExportToDisk($XLS, $OutRpt4)
    $ConnRpt5.ExportToDisk($XLS, $OutRpt5)
    $ConnRpt6.ExportToDisk($XLS, $OutRpt6)
    $ConnRpt7.ExportToDisk($XLSdataonly, $OutRpt7)
    $ConnRpt8.ExportToDisk($XLSdataonly, $OutRpt8)

#endregion EXPORT REPORTS



$LogFile = "\\wmhfilesrv\GROUPSHARES\Ancillary Systems\3rd Party Applications\Mosaiq\UHS RAD ONC MONTHLY REPORTS\MONTHLY DATA\script_log.json"
$Content = Get-Content -Path $LogFile
$JSON = $Content | ConvertFrom-Json
$JSON | Out-GridView -PassThru




