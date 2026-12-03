#requires -Version 5.1
# Crystal Reports Runner WPF v1.0.1 - Windows PowerShell x86 / STA
if ([Environment]::Is64BitProcess -or [Threading.Thread]::CurrentThread.ApartmentState -ne 'STA' -or $PSVersionTable.PSEdition -ne 'Desktop') {
    $exe = if ([Environment]::Is64BitOperatingSystem) { "$env:WINDIR\SysWOW64\WindowsPowerShell\v1.0.1\powershell.exe" } else { "$env:WINDIR\System32\WindowsPowerShell\v1.0.1\powershell.exe" }
    Start-Process -FilePath $exe -ArgumentList "-NoProfile -STA -File `"$PSCommandPath`"" -ErrorAction Stop
    return
}
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
$root = '\\wmhfilesrv\GROUPSHARES\Ancillary Systems\3rd Party Applications\Mosaiq\UHS RAD ONC MONTHLY REPORTS'
[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Title="Crystal Reports Runner | v1.0.1" Width="1200" Height="850" MinWidth="800" MinHeight="620" WindowStartupLocation="CenterScreen" Background="#F1F5F9" FontFamily="Segoe UI" FontSize="13">
<Window.Resources>
<Style TargetType="Button"><Setter Property="Padding" Value="12,6"/><Setter Property="Margin" Value="4"/></Style>
<Style TargetType="TextBox"><Setter Property="Padding" Value="5"/><Setter Property="Margin" Value="4"/></Style>
<Style TargetType="ComboBox"><Setter Property="Margin" Value="4"/><Setter Property="MinWidth" Value="65"/></Style>
<Style TargetType="GroupBox"><Setter Property="Margin" Value="0,4,0,4"/><Setter Property="Padding" Value="8"/></Style>
</Window.Resources>
<DockPanel Margin="16">
<Border DockPanel.Dock="Top" Background="#17324D" Padding="16" CornerRadius="6"><StackPanel><TextBlock Text="Radiation Oncology | Monthly Reports" Foreground="White" FontSize="23" FontWeight="SemiBold"/><TextBlock x:Name="Runtime" Foreground="#B9D7EB" Margin="0,5,0,0"/></StackPanel></Border>
<StackPanel DockPanel.Dock="Bottom"><ProgressBar x:Name="Progress" Height="14" Minimum="0" Maximum="8"/><TextBlock x:Name="Status" Text="Ready" Margin="0,5"/><TextBox x:Name="Activity" Height="115" IsReadOnly="True" AcceptsReturn="True" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Auto" FontFamily="Consolas" FontSize="11"/><WrapPanel HorizontalAlignment="Right"><Button x:Name="CopyDiagnostics" Content="Copy diagnostics"/><Button x:Name="OpenOutput" Content="Open output folder"/><Button x:Name="Preview" Content="Refresh preview"/><Button x:Name="Run" Content="Run selected reports" Background="#C7E5F7" FontWeight="Bold"/></WrapPanel></StackPanel>
<ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel x:Name="Inputs">
<GroupBox Header="01 | Reporting period"><WrapPanel><TextBlock Text="Month" VerticalAlignment="Center"/><ComboBox x:Name="Month" Width="120"/><TextBlock Text="Year" VerticalAlignment="Center"/><ComboBox x:Name="Year"/><TextBlock Text="Holidays off" VerticalAlignment="Center"/><ComboBox x:Name="Holidays"/><TextBlock Text="Weekends worked" VerticalAlignment="Center"/><ComboBox x:Name="Weekends"/><TextBlock x:Name="Correction" VerticalAlignment="Center" FontWeight="Bold" Margin="12,0"/></WrapPanel></GroupBox>
<GroupBox Header="02 | Files and database connection"><Grid><Grid.ColumnDefinitions><ColumnDefinition Width="125"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions><Grid.RowDefinitions><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/></Grid.RowDefinitions>
<TextBlock Text="Report folder" VerticalAlignment="Center"/><TextBox x:Name="ReportFolder" Grid.Column="1"/>
<TextBlock Text="Assembly folder" Grid.Row="1" VerticalAlignment="Center"/><TextBox x:Name="AssemblyFolder" Grid.Row="1" Grid.Column="1"/>
<TextBlock Text="Output folder" Grid.Row="2" VerticalAlignment="Center"/><TextBox x:Name="OutputFolder" Grid.Row="2" Grid.Column="1"/>
<TextBlock Text="Database login" Grid.Row="3" VerticalAlignment="Center"/><WrapPanel Grid.Row="3" Grid.Column="1"><TextBlock Text="DSN" VerticalAlignment="Center"/><TextBox x:Name="Dsn" Width="110"/><TextBlock Text="User" VerticalAlignment="Center"/><TextBox x:Name="DbUser" Width="150"/><TextBlock Text="Password" VerticalAlignment="Center"/><PasswordBox x:Name="DbPassword" Width="150" Margin="4" Padding="5"/><TextBlock Text="Crystal server" VerticalAlignment="Center"/><TextBox x:Name="DbServer" Width="130"/><TextBlock Text="Database" VerticalAlignment="Center"/><TextBox x:Name="DbName" Width="110"/><Button x:Name="TestOdbc" Content="Test ODBC"/><Button x:Name="TestCrystal" Content="Test Crystal (highlighted report)"/><TextBlock x:Name="ConnectionStatus" Text="Not tested" VerticalAlignment="Center" Margin="8,0"/></WrapPanel></Grid></GroupBox>
<GroupBox Header="03 | Select reports and verify parameters"><StackPanel><WrapPanel><Button x:Name="All" Content="Select all"/><Button x:Name="None" Content="Select none"/></WrapPanel><DataGrid x:Name="Reports" AutoGenerateColumns="False" CanUserAddRows="False" CanUserDeleteRows="False" Height="260" HorizontalScrollBarVisibility="Auto" VerticalScrollBarVisibility="Auto" SelectionMode="Single"><DataGrid.Columns><DataGridCheckBoxColumn Header="Run" Binding="{Binding Selected, Mode=TwoWay, UpdateSourceTrigger=PropertyChanged}" Width="45"/><DataGridTextColumn Header="Report" Binding="{Binding Name}" IsReadOnly="True" Width="210"/><DataGridTextColumn Header="Start" Binding="{Binding Start}" IsReadOnly="True" Width="100"/><DataGridTextColumn Header="End" Binding="{Binding End}" IsReadOnly="True" Width="100"/><DataGridTextColumn Header="Machine" Binding="{Binding Machine}" IsReadOnly="True" Width="90"/><DataGridTextColumn Header="Correction" Binding="{Binding Correction}" IsReadOnly="True" Width="80"/><DataGridTextColumn Header="Format" Binding="{Binding Format}" IsReadOnly="True" Width="90"/><DataGridTextColumn Header="Status" Binding="{Binding Status}" IsReadOnly="True" Width="110"/><DataGridTextColumn Header="Source file" Binding="{Binding File}" IsReadOnly="True" Width="320"/></DataGrid.Columns></DataGrid><TextBlock Text="Blank fields are not passed to Crystal Reports. Monthly reports use the original start-date-only contract." TextWrapping="Wrap" Margin="4"/></StackPanel></GroupBox>
</StackPanel></ScrollViewer></DockPanel></Window>
'@
$reader = New-Object System.Xml.XmlNodeReader $xaml
$window = [Windows.Markup.XamlReader]::Load($reader)
$ui = @{}
foreach ($n in 'Runtime','Month','Year','Holidays','Weekends','Correction','ReportFolder','AssemblyFolder','OutputFolder','Dsn','DbUser','DbPassword','DbServer','DbName','TestOdbc','TestCrystal','ConnectionStatus','CopyDiagnostics','Reports','All','None','Inputs','Progress','Status','Activity','OpenOutput','Preview','Run') { $ui[$n] = $window.FindName($n) }
$ui.Runtime.Text = "Windows PowerShell $($PSVersionTable.PSVersion) | x86 (32-bit) | STA | $env:COMPUTERNAME"
$ui.ReportFolder.Text = Join-Path $root 'CRYSTAL REPORTS'
$ui.AssemblyFolder.Text = Join-Path $ui.ReportFolder.Text 'Assembly'
$ui.OutputFolder.Text = Join-Path $root 'MONTHLY DATA'
$ui.Dsn.Text = 'MOSAIQ'
$ui.DbServer.Text = 'MOSAIQ'
$ui.DbName.Text = 'MOSAIQ'
$period = (Get-Date -Day 1).AddMonths(-1)
$ui.Month.ItemsSource = @(1..12); $ui.Month.SelectedItem = $period.Month
$ui.Year.ItemsSource = @(2020..([Math]::Max(2035,(Get-Date).Year+2))); $ui.Year.SelectedItem = $period.Year
$ui.Holidays.ItemsSource = @(0..5); $ui.Holidays.SelectedIndex = 0
$ui.Weekends.ItemsSource = @(0..5); $ui.Weekends.SelectedIndex = 0
$defs = @(
    @('Yearly Patient and Treatment Count','Yearly_Patient_and_Treatment_Count','Y','','Excel'),
    @('SRS Patient and Treatment Count','SRS_Patient_and_Treatment_Count','Y','','Excel'),
    @('SIMS CT Count Summary','SIMS_1_Prod_Month_CT_Count_Summary','M','Simulator','Excel'),
    @('PATTY + TrueBeam','1_Prod_Month_Tx_Count_Summary_(PATTY_TrueBeam)','M','PATTY+TB','Excel'),
    @('PATTY','1_Prod_Month_Tx_Count_Summary_(PATTY)','M','PATTY','Excel'),
    @('TrueBeam','1_Prod_Month_Tx_Count_Summary_(TrueBeam)','M','TrueBeam','Excel'),
    @('Diagnosis Analysis - Previous Year','3_Prod_Diag_Tx_Count_Diag_Analysis','P','','ExcelRecord'),
    @('Diagnosis Analysis - Current Year','3_Prod_Diag_Tx_Count_Diag_Analysis','Y','','ExcelRecord')
)
$rows = @(foreach ($d in $defs) { [pscustomobject]@{Selected=$true; Name=$d[0]; Base=$d[1]; Kind=$d[2]; Machine=$d[3]; Format=$d[4]; Start=''; End=''; Correction=''; File=''; Status='Ready'} })
$ui.Reports.ItemsSource = $rows
$ui.Reports.SelectedIndex = 0
function Update-Preview {
    [void]$ui.Reports.CommitEdit([System.Windows.Controls.DataGridEditingUnit]::Cell,$true)
    [void]$ui.Reports.CommitEdit([System.Windows.Controls.DataGridEditingUnit]::Row,$true)
    $year = [int]$ui.Year.SelectedItem; $month = [int]$ui.Month.SelectedItem
    $start = [datetime]::new($year,$month,1); $end = $start.AddMonths(1).AddDays(-1)
    $corr = [int]$ui.Weekends.SelectedItem - [int]$ui.Holidays.SelectedItem
    $ui.Correction.Text = "Correction days: $corr"
    foreach ($r in $rows) {
        $y = $year; if ($r.Kind -eq 'P') { $y-- }
        $r.Start = if ($r.Kind -eq 'M') { $start.ToString('yyyy-MM-dd') } else { [datetime]::new($y,1,1).ToString('yyyy-MM-dd') }
        $r.End = if ($r.Kind -eq 'M') { '' } else { [datetime]::new($y,$month,[datetime]::DaysInMonth($y,$month)).ToString('yyyy-MM-dd') }
        $r.Correction = if ($r.Machine -and $r.Machine -ne 'Simulator') { [string]$corr } else { '' }
        $r.File = '{0}_({1}).rpt' -f $r.Base,$y
    }
    $ui.Reports.Items.Refresh()
}
foreach ($n in 'Month','Year','Holidays','Weekends') { $ui[$n].Add_SelectionChanged({ Update-Preview }) }
$ui.Preview.Add_Click({ Update-Preview })
$ui.All.Add_Click({ Update-Preview; foreach ($r in $rows) {$r.Selected=$true}; $ui.Reports.Items.Refresh() })
$ui.None.Add_Click({ Update-Preview; foreach ($r in $rows) {$r.Selected=$false}; $ui.Reports.Items.Refresh() })
$ui.OpenOutput.Add_Click({ try { Invoke-Item -LiteralPath $ui.OutputFolder.Text } catch { [void][Windows.MessageBox]::Show('Output folder unavailable.') } })
Update-Preview
# Worker lives in an x86 STA runspace. It never accesses WPF controls.
$worker = {
    param($cfg,$jobs,$queue,$mode)
    $ErrorActionPreference='Stop'
    function Safe([string]$message) {
        if ($cfg.Password) { $message=$message.Replace($cfg.Password,'[REDACTED]') }
        $message -replace '(?i)(password|pwd)\s*=\s*[^;\r\n]+','$1=[REDACTED]'
    }
    function Describe-Error($record) {
        $ex=$record.Exception
        while ($ex) {
            Log 'ERROR' ($ex.GetType().FullName + ': ' + $ex.Message)
            if ($ex -is [System.Data.Odbc.OdbcException]) { foreach ($oe in $ex.Errors) { Log 'ERROR' ("SQLSTATE=$($oe.SQLState); Native=$($oe.NativeError); $($oe.Message)") } }
            $ex=$ex.InnerException
        }
    }
    function Test-Odbc {
        $c=New-Object System.Data.Odbc.OdbcConnection
        $b=New-Object System.Data.Odbc.OdbcConnectionStringBuilder
        try {
            $b['DSN']=$cfg.Dsn; $b['UID']=$cfg.User; $b['PWD']=$cfg.Password
            $c.ConnectionString=$b.ConnectionString
            $sw=[Diagnostics.Stopwatch]::StartNew(); $c.Open(); $sw.Stop()
            Log 'INFO' "ODBC PASS: Server=$($c.DataSource); Database=$($c.Database); Driver=$($c.Driver); Version=$($c.ServerVersion); $($sw.ElapsedMilliseconds) ms"
            if ($c.Database -ne $cfg.Database) { throw 'ODBC connected to a different database than configured. Verify DSN and database.' }
        } finally { $c.Dispose(); $b.Clear() }
    }
    function Log($level,$message) {
        $message=Safe $message
        $entry = [pscustomobject]@{Timestamp=(Get-Date -Format 'yyyy-MM-dd HH:mm:ss');Level=$level;Message=$message;User=$env:USERNAME;Computer=$env:COMPUTERNAME}
        $queue.Enqueue([pscustomobject]@{Kind='Log';Message="[$($entry.Timestamp)] [$level] $message"})
        $line = ($entry | ConvertTo-Json -Compress) + [Environment]::NewLine
        $bytes = [Text.UTF8Encoding]::new($false).GetBytes($line)
        for ($i=0;$i -lt 5;$i++) {
            $stream=$null
            try {
                $stream=[IO.File]::Open((Join-Path $cfg.Output 'script_log.wpf.jsonl'),[IO.FileMode]::Append,[IO.FileAccess]::Write,[IO.FileShare]::Read)
                $stream.Write($bytes,0,$bytes.Length); $stream.Flush(); return
            } catch { if ($i -eq 4) { $queue.Enqueue([pscustomobject]@{Kind='Log';Message='WARNING: Shared log write failed; see GUI activity.'}) } else { Start-Sleep -Milliseconds 200 } }
            finally { if ($stream) {$stream.Dispose()} }
        }
    }
    function Apply-Table($table,[string]$scope) {
        $layout=$table.LogOnInfo; $conn=$layout.ConnectionInfo
        Log 'INFO' "$scope | Table=$($table.Name); Saved server=$($conn.ServerName); Saved database=$($conn.DatabaseName)"
        $conn.LogonProperties.Set('DSN',$cfg.Dsn)
        $conn.LogonProperties.Set('UseDSNProperties','True')
        $conn.ServerName=$cfg.Server; $conn.DatabaseName=$cfg.Database
        $conn.UserID=$cfg.User; $conn.Password=$cfg.Password
        $table.ApplyLogOnInfo($layout)
    }
    function Test-Table($table,[string]$scope) {
        try {
            $ok=$table.TestConnectivity()
            if ($ok) { Log 'INFO' "$scope | $($table.Name): PASS" } else { Log 'ERROR' "$scope | $($table.Name): FAIL" }
            return [bool]$ok
        } catch { Log 'ERROR' "$scope | $($table.Name): FAIL"; Describe-Error $_; return $false }
    }
    try {
        Log 'INFO' "Mode=$mode; PowerShell=$($PSVersionTable.PSVersion); Architecture=$([IntPtr]::Size*8)-bit; STA=$([Threading.Thread]::CurrentThread.ApartmentState); DSN=$($cfg.Dsn); Crystal server=$($cfg.Server); Database=$($cfg.Database)"
        Test-Odbc
        if ($mode -eq 'RUN') { $queue.Enqueue([pscustomobject]@{Kind='Result';Status='ODBC passed'}) }
        if ($mode -eq 'ODBC') { $queue.Enqueue([pscustomobject]@{Kind='Result';Status='ODBC passed'}); return }
        Add-Type -Path (Join-Path $cfg.Assembly 'CrystalDecisions.Shared.dll')
        Add-Type -Path (Join-Path $cfg.Assembly 'CrystalDecisions.CrystalReports.Engine.dll')
        foreach ($asm in [AppDomain]::CurrentDomain.GetAssemblies()) { if ($asm.GetName().Name -like 'CrystalDecisions*') { Log 'INFO' ("Assembly: "+$asm.FullName) } }
        $stamp=Get-Date -Format 'yyyyMMdd-HHmmss-fff'
        foreach ($job in $jobs) {
            $report=$null; $temp=$null; $state='Failed'
            $queue.Enqueue([pscustomobject]@{Kind='State';Name=$job.Name;Status='Running'})
            try {
                Log 'INFO' "Starting $($job.File): Start=$($job.Start); End=$($job.End); Machine=$($job.Machine); Correction=$($job.Correction)"
                $report=New-Object CrystalDecisions.CrystalReports.Engine.ReportDocument
                $report.Load((Join-Path $cfg.Report $job.File))
                # Match the original script: parameters first, then two table-logon passes.
                $report.SetParameterValue('Report_Start_Date',$job.Start)
                if ($job.End) {$report.SetParameterValue('Report_End_Date',$job.End)}
                if ($job.Machine) {$report.SetParameterValue('Machine_Name',$job.Machine)}
                if ($job.Correction -ne '') {$report.SetParameterValue('Enter_Correction_Days',[int]$job.Correction)}
                for ($pass=1; $pass -le 2; $pass++) {
                    Log 'INFO' "Applying original table logon pass $pass"
                    # Enumerate Crystal collections explicitly rather than wrapping them in arrays.
                    foreach ($table in $report.Database.Tables) { Apply-Table $table 'Main report' }
                    foreach ($sub in $report.Subreports) {
                        foreach ($table in $sub.Database.Tables) { Apply-Table $table ("Subreport: "+$sub.Name) }
                    }
                }
                if ($mode -eq 'CRYSTAL') {
                    $failures=0; $count=0
                    foreach ($table in $report.Database.Tables) { $count++; if (!(Test-Table $table 'Main report')) {$failures++} }
                    foreach ($sub in $report.Subreports) { foreach ($table in $sub.Database.Tables) { $count++; if (!(Test-Table $table ("Subreport: "+$sub.Name))) {$failures++} } }
                    if ($count -eq 0) {throw 'No database tables found to test.'}
                    if ($failures) {throw "$failures of $count Crystal table connection tests failed."}
                    $state='Logon passed'; Log 'INFO' "Crystal table logon PASS ($count tables); no export performed."
                    continue
                }
                $out=Join-Path $cfg.Output ($stamp+'-'+[IO.Path]::GetFileNameWithoutExtension($job.File)+'.xls')
                $temp=Join-Path $cfg.Output ('.partial-'+[guid]::NewGuid().ToString('N')+'.xls')
                $fmt=[CrystalDecisions.Shared.ExportFormatType][Enum]::Parse([CrystalDecisions.Shared.ExportFormatType],$job.Format)
                $report.ExportToDisk($fmt,$temp)
                [IO.File]::Move($temp,$out)
                $state='Completed'; Log 'INFO' "Exported $out"
            } catch { Log 'ERROR' ("Report failed: "+$job.Name); Describe-Error $_ }
            finally {
                if ($report) { try {$report.Close()} catch {}; try {$report.Dispose()} catch {} }
                if ($temp -and [IO.File]::Exists($temp)) {try {[IO.File]::Delete($temp)} catch {}}
                $queue.Enqueue([pscustomobject]@{Kind='State';Name=$job.Name;Status=$state})
            }
        }
        Log 'INFO' 'Operation finished.'
    } catch { Log 'ERROR' 'Operation failed.'; Describe-Error $_; $queue.Enqueue([pscustomobject]@{Kind='Result';Status='Failed'}); throw 'Operation failed; see sanitized activity.' }
}
$script:active=$null
$timer=New-Object Windows.Threading.DispatcherTimer
$timer.Interval=[TimeSpan]::FromMilliseconds(250)
$timer.Add_Tick({
    if (-not $script:active) {return}
    $a=$script:active; $msg=$null
    while ($a.Queue.TryDequeue([ref]$msg)) {
        if ($msg.Kind -eq 'Log') {$ui.Activity.AppendText($msg.Message+[Environment]::NewLine); $ui.Activity.ScrollToEnd()}
        elseif ($msg.Kind -eq 'Result') {$ui.ConnectionStatus.Text=$msg.Status}
        else { $r=$rows | Where-Object Name -eq $msg.Name; $r.Status=$msg.Status; $ui.Reports.Items.Refresh(); if ($msg.Status -ne 'Running') {$ui.Progress.Value++}; $ui.Status.Text="$($msg.Name): $($msg.Status)" }
    }
    if ($a.Handle.IsCompleted -and $a.Queue.IsEmpty) {
        try { $null=$a.PS.EndInvoke($a.Handle) } catch { $ui.Activity.AppendText("Batch stopped. Check preceding log messages.`r`n") }
        if ($a.Mode -ne 'ODBC') { foreach ($r in $rows) {if ($r.Status -in 'Queued','Running') {$r.Status='Not completed'}} }
        $ui.Reports.Items.Refresh()
        $ok=@($rows | Where-Object Status -eq 'Completed').Count; $bad=@($rows | Where-Object {$_.Status -in 'Failed','Not completed'}).Count
        if ($a.Mode -eq 'RUN') { $ui.Status.Text="Finished: $ok completed, $bad failed or not completed." }
        elseif ($a.Mode -eq 'CRYSTAL') { $ui.ConnectionStatus.Text=if (@($rows | Where-Object Status -eq 'Logon passed').Count) {'Crystal logon passed'} else {'Crystal logon failed'}; $ui.Status.Text=$ui.ConnectionStatus.Text }
        else { $ui.Status.Text=$ui.ConnectionStatus.Text }
        $a.Config.Password='' 
        $a.PS.Dispose(); $a.Space.Dispose(); $script:active=$null; $timer.Stop()
        $ui.Inputs.IsEnabled=$true; $ui.Run.IsEnabled=$true; $ui.Preview.IsEnabled=$true
    }
})
function Start-Operation([string]$mode) {
    $space=$null; $ps=$null
    try {
        Update-Preview
        $jobs=@()
        if ($mode -eq 'RUN') { $jobs=@($rows | Where-Object Selected | ForEach-Object { $_.PSObject.Copy() }) }
        elseif ($mode -eq 'CRYSTAL') { if (!$ui.Reports.SelectedItem) {throw 'Highlight a report first.'}; $jobs=@($ui.Reports.SelectedItem.PSObject.Copy()) }
        if ($mode -ne 'ODBC' -and !$jobs.Count) {throw 'Select at least one report.'}
        $cfg=@{Report=$ui.ReportFolder.Text.Trim(); Assembly=$ui.AssemblyFolder.Text.Trim(); Output=$ui.OutputFolder.Text.Trim(); Dsn=$ui.Dsn.Text.Trim(); Server=$ui.DbServer.Text.Trim(); Database=$ui.DbName.Text.Trim(); User=$ui.DbUser.Text.Trim(); Password=$ui.DbPassword.Password}
        if (!$cfg.User -or !$cfg.Password -or !$cfg.Dsn -or !$cfg.Server -or !$cfg.Database) {throw 'Enter DSN, server, database, username and password.'}
        if ($mode -ne 'ODBC') {
        foreach ($p in @($cfg.Report,$cfg.Assembly,$cfg.Output)) {if (!(Test-Path -LiteralPath $p -PathType Container)) {throw "Folder not found: $p"}}
        foreach ($dll in 'CrystalDecisions.Shared.dll','CrystalDecisions.CrystalReports.Engine.dll') {if (!(Test-Path -LiteralPath (Join-Path $cfg.Assembly $dll) -PathType Leaf)) {throw "Missing assembly: $dll"}}
        foreach ($j in $jobs) {if (!(Test-Path -LiteralPath (Join-Path $cfg.Report $j.File) -PathType Leaf)) {throw "Missing report: $($j.File)"}}
        }
        if ($mode -eq 'RUN' -and [Windows.MessageBox]::Show("Run $($jobs.Count) selected reports and export to the selected output folder?",'Confirm export','YesNo','Question') -ne 'Yes') {return}
        if ($mode -ne 'ODBC') { foreach ($r in $rows) {$r.Status=if ($r.Name -in $jobs.Name) {'Queued'} else {'Skipped'}} }
        $ui.ConnectionStatus.Text='Testing...' 
        $ui.Reports.Items.Refresh(); $ui.Progress.Maximum=[Math]::Max(1,$jobs.Count); $ui.Progress.Value=0
        $space=[runspacefactory]::CreateRunspace(); $space.ApartmentState='STA'; $space.ThreadOptions='ReuseThread'; $space.Open()
        $ps=[powershell]::Create(); $ps.Runspace=$space
        $q=New-Object 'System.Collections.Concurrent.ConcurrentQueue[object]'
        [void]$ps.AddScript($worker.ToString()).AddArgument($cfg).AddArgument($jobs).AddArgument($q).AddArgument($mode)
        $ui.Inputs.IsEnabled=$false; $ui.Run.IsEnabled=$false; $ui.Preview.IsEnabled=$false
        $handle=$ps.BeginInvoke(); $script:active=@{PS=$ps;Space=$space;Handle=$handle;Queue=$q;Mode=$mode;Config=$cfg}; $timer.Start()
    } catch { if ($ps) {$ps.Dispose()}; if ($space) {$space.Dispose()}; $ui.ConnectionStatus.Text='Not completed'; $ui.Inputs.IsEnabled=$true; $ui.Run.IsEnabled=$true; $ui.Preview.IsEnabled=$true; [void][Windows.MessageBox]::Show($_.Exception.Message,'Cannot start') }
 }
$ui.Run.Add_Click({Start-Operation 'RUN'})
$ui.TestOdbc.Add_Click({Start-Operation 'ODBC'})
$ui.TestCrystal.Add_Click({Start-Operation 'CRYSTAL'})
$ui.CopyDiagnostics.Add_Click({try {[Windows.Clipboard]::SetText($ui.Activity.Text)} catch {[void][Windows.MessageBox]::Show('Clipboard unavailable. Select and copy activity manually.')}})
foreach ($n in 'Dsn','DbServer','DbName','DbUser','ReportFolder','AssemblyFolder') { $ui[$n].Add_TextChanged({$ui.ConnectionStatus.Text='Not tested (settings changed)'}) }
$ui.DbPassword.Add_PasswordChanged({$ui.ConnectionStatus.Text='Not tested (credentials changed)'})
$window.Add_Closing({param($sender,$e) if ($script:active) {$e.Cancel=$true; [void][Windows.MessageBox]::Show('A report batch is active. Close the window after it finishes.')}})
[void]$window.ShowDialog()
