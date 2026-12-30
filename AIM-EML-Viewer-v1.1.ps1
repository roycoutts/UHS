# AIM EML Viewer v1.1
# Windows PowerShell 5.1 / .NET Framework 4.7+ / WPF; no modules, Outlook, or administrator rights required.
# Local files only. Does not execute email HTML, scripts, or remote content.
# A user double-click on a PDF attachment intentionally opens it in the default PDF application.
# Run: powershell.exe -NoProfile -STA -File "C:\Path\AIM-EML-Viewer.ps1"

param([string]$InitialPath)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

if ([Threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA') {
    Write-Error 'WPF requires STA. Run: powershell.exe -NoProfile -STA -File "AIM-EML-Viewer.ps1"'
    return
}
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms, System.Drawing

$script:Latin1 = [Text.Encoding]::GetEncoding('iso-8859-1')
$script:Utf8 = New-Object System.Text.UTF8Encoding($false, $true)
$script:Messages = New-Object System.Collections.ArrayList
$script:Current = $null
$script:SelectedFolder = ''
$script:PreviewFolder = Join-Path ([IO.Path]::GetTempPath()) ('AIM-EML-Viewer\Preview-' + [guid]::NewGuid().ToString('N'))

function Get-MimeHeaderBlock {
    param([string]$Raw)
    $m = [regex]::Match($Raw, '\r?\n\r?\n')
    if (-not $m.Success) { return @{ Headers=@{}; Body=''; Valid=$false } }
    $headerText = $Raw.Substring(0, $m.Index)
    $body = $Raw.Substring($m.Index + $m.Length)
    $headers = @{}
    $unfolded = [regex]::Replace($headerText, '\r?\n[ \t]+', ' ')
    foreach ($line in [regex]::Split($unfolded, '\r?\n')) {
        if ($line -match '^([^:\s]+):[ \t]*(.*)$') {
            $key = $matches[1].ToLowerInvariant()
            if (-not $headers.ContainsKey($key)) { $headers[$key] = $matches[2] }
        }
    }
    return @{ Headers=$headers; Body=$body; Valid=$true }
}
function Get-Header {
    param([hashtable]$Headers, [string]$Name)
    $value = $Headers[$Name.ToLowerInvariant()]
    if ($null -eq $value) { return '' }
    return [string]$value
}
function Decode-HeaderWords {
    param([string]$Value)
    if (-not $Value) { return '' }
    $result = [regex]::Replace($Value, '(?i)=\?([^?]+)\?([bq])\?([^?]*)\?=', {
        param($m)
        try {
            $enc = [Text.Encoding]::GetEncoding($m.Groups[1].Value)
            if ($m.Groups[2].Value -ieq 'B') {
                $bytes = [Convert]::FromBase64String($m.Groups[3].Value)
            } else {
                $s = $m.Groups[3].Value.Replace('_', ' ')
                $bytes = Convert-QuotedPrintable $s
            }
            return $enc.GetString($bytes)
        } catch { return $m.Value }
    })
    return [regex]::Replace($result, '(?<=\S)[ \t]+(?==\?[^?]+\?[bqBQ]\?)', ' ')
}
function Get-MimeParameter {
    param([string]$Header, [string]$Name)
    if (-not $Header) { return '' }
    $escaped = [regex]::Escape($Name)
    # RFC 2231 single extended parameter: filename*=utf-8''name%20here.pdf
    $extended = [regex]::Match($Header, '(?i)(?:^|;)\s*' + $escaped + '\*\s*=\s*(?:"([^"]*)"|([^;\s]*))')
    if ($extended.Success) {
        $v = if ($extended.Groups[1].Success) { $extended.Groups[1].Value } else { $extended.Groups[2].Value }
        if ($v -match "^([^']*)'[^']*'(.*)$") {
            try {
                $enc = [Text.Encoding]::GetEncoding($matches[1])
                $encoded = $matches[2]
                $output = New-Object 'System.Collections.Generic.List[byte]'
                for ($i=0; $i -lt $encoded.Length; $i++) {
                    if ($encoded[$i] -eq '%' -and $i+2 -lt $encoded.Length) {
                        $output.Add([Convert]::ToByte($encoded.Substring($i+1,2),16)); $i += 2
                    } else { $output.Add([byte][char]$encoded[$i]) }
                }
                return $enc.GetString($output.ToArray())
            } catch { return $v }
        }
        return $v
    }
    $normal = [regex]::Match($Header, '(?i)(?:^|;)\s*' + $escaped + '\s*=\s*(?:"((?:\\.|[^"])*)"|([^;\s]+))')
    if ($normal.Success) {
        $v = if ($normal.Groups[1].Success) { $normal.Groups[1].Value -replace '\\(["\\])','$1' } else { $normal.Groups[2].Value }
        return (Decode-HeaderWords $v)
    }
    return ''
}
function Convert-QuotedPrintable {
    param([string]$Value)
    $s = [regex]::Replace($Value, '=\r?\n', '')
    $bytes = New-Object 'System.Collections.Generic.List[byte]'
    for ($i=0; $i -lt $s.Length; $i++) {
        if ($s[$i] -eq '=' -and $i+2 -lt $s.Length -and $s.Substring($i+1,2) -match '^[0-9a-fA-F]{2}$') {
            $bytes.Add([Convert]::ToByte($s.Substring($i+1,2),16)); $i += 2
        } else { $bytes.Add([byte][char]$s[$i]) }
    }
    return ,$bytes.ToArray()
}
function Get-EntityBytes {
    param([string]$Body, [string]$TransferEncoding)
    switch -Regex ($TransferEncoding.Trim().ToLowerInvariant()) {
        '^base64$' {
            $clean = [regex]::Replace($Body, '\s', '')
            if ($clean -notmatch '^[A-Za-z0-9+/]*={0,2}$') { throw 'Invalid Base64 MIME content.' }
            return ,[Convert]::FromBase64String($clean)
        }
        '^quoted-printable$' { return ,(Convert-QuotedPrintable $Body) }
        default { return ,$script:Latin1.GetBytes($Body) }
    }
}
function Get-EntityText {
    param([byte[]]$Bytes, [string]$ContentType)
    $charset = Get-MimeParameter $ContentType 'charset'
    if (-not $charset) { $charset = 'us-ascii' }
    try { return [Text.Encoding]::GetEncoding($charset).GetString($Bytes) }
    catch { return $script:Latin1.GetString($Bytes) }
}
function Convert-HtmlToSafeText {
    param([string]$Html)
    $s = [regex]::Replace($Html, '(?is)<(script|style|head)\b[^>]*>.*?</\1\s*>', '')
    $s = [regex]::Replace($s, '(?i)<\s*br\b[^>]*>|</\s*(p|div|li|tr|h[1-6])\s*>', "`r`n")
    $s = [regex]::Replace($s, '(?s)<[^>]*>', '')
    $s = [Net.WebUtility]::HtmlDecode($s)
    return ([regex]::Replace($s, '(\r?\n){3,}', "`r`n`r`n")).Trim()
}
function Read-MimeEntity {
    param([string]$Raw, $Result, [int]$Depth=0)
    if ($Depth -gt 15) { throw 'Maximum MIME nesting depth (15) exceeded.' }
    $part = Get-MimeHeaderBlock $Raw
    if (-not $part.Valid) { return }
    $h = $part.Headers
    $ct = Get-Header $h 'Content-Type'
    if (-not $ct) { $ct = 'text/plain; charset=us-ascii' }
    $cd = Get-Header $h 'Content-Disposition'
    $te = Get-Header $h 'Content-Transfer-Encoding'
    $media = ($ct -split ';',2)[0].Trim().ToLowerInvariant()
    $name = Get-MimeParameter $cd 'filename'
    if (-not $name) { $name = Get-MimeParameter $ct 'name' }
    $isAttachment = ($cd -match '(?i)^\s*attachment\b') -or (-not [string]::IsNullOrWhiteSpace($name))

    if ($media.StartsWith('multipart/')) {
        $boundary = Get-MimeParameter $ct 'boundary'
        if (-not $boundary) { throw 'Multipart entity has no boundary.' }
        $boundaryPattern = '(?m)^--' + [regex]::Escape($boundary) + '(--)?[ \t]*(?:\r?\n|$)'
        # Use boundary positions instead of splitting through arbitrary encoded content.
        $marks = [regex]::Matches($part.Body, $boundaryPattern)
        for ($i=0; $i -lt $marks.Count; $i++) {
            if ($marks[$i].Groups[1].Success) { break }
            $start = $marks[$i].Index + $marks[$i].Length
            $end = if ($i+1 -lt $marks.Count) { $marks[$i+1].Index } else { $part.Body.Length }
            $child = $part.Body.Substring($start, $end-$start).TrimEnd([char[]]@("`r","`n"))
            if ($child) { Read-MimeEntity $child $Result ($Depth+1) }
        }
        return
    }
    $bytes = Get-EntityBytes $part.Body $te
    if ($isAttachment) {
        if (-not $name) { $name = 'attachment-' + ($Result.Attachments.Count+1) + '.bin' }
        [void]$Result.Attachments.Add([pscustomobject]@{ Name=$name; Type=$media; Size=$bytes.Length; Bytes=$bytes })
    }
    if ($media -eq 'message/rfc822') {
        # Nested forwarded email may itself contain PDF attachments.
        try { Read-MimeEntity ($script:Latin1.GetString($bytes)) $Result ($Depth+1) } catch {
            [void]$Result.Warnings.Add('Embedded email could not be fully parsed: ' + $_.Exception.Message)
        }
        return
    }
    if (-not $isAttachment -and ($media -eq 'text/plain' -or $media -eq 'text/html')) {
        $text = Get-EntityText $bytes $ct
        if ($media -eq 'text/html') {
            if (-not $Result.HtmlBody) { $Result.HtmlBody = Convert-HtmlToSafeText $text }
        } else {
            if (-not $Result.PlainBody) { $Result.PlainBody = $text }
        }
    }
}
function Read-EmlFile {
    param([string]$Path)
    $bytes = [IO.File]::ReadAllBytes($Path)
    # Treat MIME as byte-preserving Latin-1 until each part's charset is decoded.
    $raw = $script:Latin1.GetString($bytes)
    $top = Get-MimeHeaderBlock $raw
    if (-not $top.Valid -or -not $top.Headers.ContainsKey('from')) {
        throw 'Not a recognizable RFC 822 / MIME email (missing message headers).'
    }
    $date = Get-Header $top.Headers 'Date'
    $result = [pscustomobject]@{
        File=$Path
        FileName=[IO.Path]::GetFileName($Path)
        From=(Decode-HeaderWords (Get-Header $top.Headers 'From'))
        To=(Decode-HeaderWords (Get-Header $top.Headers 'To'))
        Subject=(Decode-HeaderWords (Get-Header $top.Headers 'Subject'))
        Date=$date
        PlainBody=''
        HtmlBody=''
        Attachments=(New-Object System.Collections.ArrayList)
        Warnings=(New-Object System.Collections.ArrayList)
        Headers=$top.Headers
        Error=''
    }
    Read-MimeEntity $raw $result
    return $result
}
function New-ErrorMessage {
    param([string]$Path,[string]$Detail)
    return [pscustomobject]@{
        File=$Path; FileName=[IO.Path]::GetFileName($Path); From=''; To=''; Subject='[Could not parse]'; Date='';
        PlainBody=''; HtmlBody=''; Attachments=(New-Object System.Collections.ArrayList);
        Warnings=(New-Object System.Collections.ArrayList); Headers=@{}; Error=$Detail
    }
}
function Get-SafeName {
    param([string]$Name)
    $leaf = [IO.Path]::GetFileName(($Name -replace '[\\/]', '/').Replace('/','\'))
    $leaf = [regex]::Replace($leaf, '[\x00-\x1f<>:"/\\|?*]', '_').Trim(' ','.')
    if ([string]::IsNullOrWhiteSpace($leaf)) { return 'unnamed-attachment.bin' }
    if ($leaf.Length -gt 160) { $leaf=$leaf.Substring(0,160) }
    return $leaf
}
function Get-UniquePath {
    param([string]$Folder,[string]$FileName)
    $name = Get-SafeName $FileName
    $base = [IO.Path]::GetFileNameWithoutExtension($name)
    $ext = [IO.Path]::GetExtension($name)
    $candidate = Join-Path $Folder $name
    $n=1
    while ([IO.File]::Exists($candidate)) {
        $candidate = Join-Path $Folder ("{0} ({1}){2}" -f $base,$n,$ext)
        $n++
    }
    return $candidate
}
function Export-Parts {
    param([object[]]$Emails,[string]$Destination,[switch]$PdfOnly,[switch]$WriteManifest)
    if (-not [IO.Directory]::Exists($Destination)) { [void][IO.Directory]::CreateDirectory($Destination) }
    $rows = New-Object System.Collections.ArrayList
    $saved = 0; $failed = 0
    foreach ($email in $Emails) {
        if ($email.Error) {
            [void]$rows.Add([pscustomobject]@{ EmailFile=$email.FileName; From=$email.From; Date=$email.Date; Subject=$email.Subject;
                Attachment=''; MIMEType=''; Bytes=''; ExtractedPath=''; Status=('PARSE ERROR: '+$email.Error) })
            $failed++; continue
        }
        $found=0
        foreach ($part in $email.Attachments) {
            $isPdf = (($part.Type -eq 'application/pdf') -or ($part.Name -match '(?i)\.pdf$')) -and $part.Bytes.Length -ge 5 -and $script:Latin1.GetString($part.Bytes,0,5) -eq '%PDF-'
            if ($PdfOnly -and -not $isPdf) { continue }
            $found++
            $outFile = ''; $status='Saved'
            try {
                # Add source email name; collision handling ensures files are never overwritten.
                $prefix = [IO.Path]::GetFileNameWithoutExtension($email.FileName)
                $safePrefix = Get-SafeName $prefix
                $outFile = Get-UniquePath $Destination ($safePrefix + '__' + (Get-SafeName $part.Name))
                [IO.File]::WriteAllBytes($outFile, [byte[]]$part.Bytes)
                $saved++
            } catch {
                $status='FAILED: '+$_.Exception.Message; $outFile=''; $failed++
            }
            [void]$rows.Add([pscustomobject]@{ EmailFile=$email.FileName; From=$email.From; Date=$email.Date; Subject=$email.Subject;
                Attachment=$part.Name; MIMEType=$part.Type; Bytes=$part.Size; ExtractedPath=$outFile; Status=$status })
        }
        if ($found -eq 0) {
            [void]$rows.Add([pscustomobject]@{ EmailFile=$email.FileName; From=$email.From; Date=$email.Date; Subject=$email.Subject;
                Attachment=''; MIMEType=''; Bytes=''; ExtractedPath=''; Status='No matching attachments' })
        }
    }
    $manifest=''
    if ($WriteManifest) {
        $manifest = Get-UniquePath $Destination ('AIM-EML-Manifest-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.csv')
        @($rows.ToArray()) | Export-Csv -LiteralPath $manifest -NoTypeInformation -Encoding UTF8
    }
    return [pscustomobject]@{Saved=$saved; Failed=$failed; Manifest=$manifest; Records=$rows.Count}
}
function Select-Folder {
    param([string]$Title='Select folder')
    $d = New-Object System.Windows.Forms.FolderBrowserDialog
    $d.Description=$Title
    if ($script:SelectedFolder -and [IO.Directory]::Exists($script:SelectedFolder)) { $d.SelectedPath=$script:SelectedFolder }
    if ($d.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { return $d.SelectedPath }
    return ''
}

# --- Build WPF window programmatically (no XAML) ---
$window = New-Object System.Windows.Window
$window.Title = 'AIM EML Viewer v1.1'
$window.Width = 1140; $window.Height = 750; $window.MinWidth = 820; $window.MinHeight=550
$window.WindowStartupLocation = 'CenterScreen'
$window.Background = [System.Windows.Media.Brushes]::WhiteSmoke
$root=New-Object System.Windows.Controls.DockPanel
$root.LastChildFill=$true
$window.Content=$root

$toolbar=New-Object System.Windows.Controls.WrapPanel
$toolbar.Margin='10,9,10,5'
[System.Windows.Controls.DockPanel]::SetDock($toolbar, [System.Windows.Controls.Dock]::Top)
[void]$root.Children.Add($toolbar)
function Add-ToolbarButton {
    param([string]$Text)
    $b=New-Object System.Windows.Controls.Button
    $b.Content=$Text; $b.Padding='12,7'; $b.Margin='0,0,8,6'; $b.MinHeight=32
    [void]$toolbar.Children.Add($b)
    return $b
}
$btnOpen=Add-ToolbarButton 'Open .eml / .txt'
$btnFolder=Add-ToolbarButton 'Load folder'
$btnExport=Add-ToolbarButton 'Extract selected attachments'
$btnPdf=Add-ToolbarButton 'Batch extract PDFs + CSV'
$btnAll=Add-ToolbarButton 'Batch extract all + CSV'

$status=New-Object System.Windows.Controls.TextBlock
$status.Text='Ready. Open one email or load a folder.'
$status.TextWrapping='Wrap'; $status.Margin='12,6,12,10'; $status.Foreground=[System.Windows.Media.Brushes]::DimGray
[System.Windows.Controls.DockPanel]::SetDock($status,[System.Windows.Controls.Dock]::Bottom)
[void]$root.Children.Add($status)

$outer=New-Object System.Windows.Controls.Grid
$outer.Margin='10,0,10,4'
[void]$outer.ColumnDefinitions.Add((New-Object System.Windows.Controls.ColumnDefinition -Property @{ Width=([System.Windows.GridLength]::new(360)) }))
[void]$outer.ColumnDefinitions.Add((New-Object System.Windows.Controls.ColumnDefinition -Property @{ Width=([System.Windows.GridLength]::new(1,[System.Windows.GridUnitType]::Star)) }))
[void]$root.Children.Add($outer)

$left=New-Object System.Windows.Controls.DockPanel
$left.Margin='0,0,8,0'
[System.Windows.Controls.Grid]::SetColumn($left,0)
[void]$outer.Children.Add($left)
$leftHead=New-Object System.Windows.Controls.TextBlock
$leftHead.Text='EMAILS'; $leftHead.FontWeight='Bold'; $leftHead.Margin='4,6,4,8'
[System.Windows.Controls.DockPanel]::SetDock($leftHead,[System.Windows.Controls.Dock]::Top)
[void]$left.Children.Add($leftHead)
$messageGrid=New-Object System.Windows.Controls.DataGrid
$messageGrid.AutoGenerateColumns=$false; $messageGrid.IsReadOnly=$true
$messageGrid.SelectionMode='Single'; $messageGrid.GridLinesVisibility='Horizontal'
$messageGrid.CanUserAddRows=$false; $messageGrid.HeadersVisibility='Column'; $messageGrid.RowHeaderWidth=0
foreach ($field in @(@('FileName','File',165),@('Subject','Subject',170),@('Date','Date',165))) {
    $col=New-Object System.Windows.Controls.DataGridTextColumn
    $col.Header=$field[1]; $col.Binding=[System.Windows.Data.Binding]::new([string]$field[0]); $col.Width=[double]$field[2]
    [void]$messageGrid.Columns.Add($col)
}
[void]$left.Children.Add($messageGrid)

$right=New-Object System.Windows.Controls.Grid
[void]$right.RowDefinitions.Add((New-Object System.Windows.Controls.RowDefinition -Property @{ Height=([System.Windows.GridLength]::new(152)) }))
[void]$right.RowDefinitions.Add((New-Object System.Windows.Controls.RowDefinition -Property @{ Height=([System.Windows.GridLength]::new(1,[System.Windows.GridUnitType]::Star)) }))
[void]$right.RowDefinitions.Add((New-Object System.Windows.Controls.RowDefinition -Property @{ Height=([System.Windows.GridLength]::new(155)) }))
[System.Windows.Controls.Grid]::SetColumn($right,1)
[void]$outer.Children.Add($right)

$info=New-Object System.Windows.Controls.TextBox
$info.IsReadOnly=$true; $info.TextWrapping='Wrap'; $info.VerticalScrollBarVisibility='Auto'
$info.FontFamily='Consolas'; $info.FontSize=12; $info.Padding='9'; $info.Background=[System.Windows.Media.Brushes]::White
$info.Text='Select an email to see its headers.'
[System.Windows.Controls.Grid]::SetRow($info,0); [void]$right.Children.Add($info)
$preview=New-Object System.Windows.Controls.TextBox
$preview.IsReadOnly=$true; $preview.TextWrapping='Wrap'; $preview.VerticalScrollBarVisibility='Auto'
$preview.HorizontalScrollBarVisibility='Auto'; $preview.Padding='10'; $preview.Margin='0,8,0,8'
$preview.FontSize=13; $preview.Background=[System.Windows.Media.Brushes]::White
$preview.Text='Message preview (plain text; HTML rendered as text for safety).'
[System.Windows.Controls.Grid]::SetRow($preview,1); [void]$right.Children.Add($preview)
$attachmentGrid=New-Object System.Windows.Controls.DataGrid
$attachmentGrid.AutoGenerateColumns=$false; $attachmentGrid.IsReadOnly=$true; $attachmentGrid.CanUserAddRows=$false
$attachmentGrid.SelectionMode='Extended'; $attachmentGrid.RowHeaderWidth=0
foreach ($field in @(@('Name','Attachment',340),@('Type','MIME type',175),@('Size','Bytes',100))) {
    $col=New-Object System.Windows.Controls.DataGridTextColumn
    $col.Header=$field[1]; $col.Binding=[System.Windows.Data.Binding]::new([string]$field[0]); $col.Width=[double]$field[2]
    [void]$attachmentGrid.Columns.Add($col)
}
[System.Windows.Controls.Grid]::SetRow($attachmentGrid,2); [void]$right.Children.Add($attachmentGrid)

# Explicit user action only: double-click a PDF row to preview in the Windows default PDF viewer.
# Non-PDF attachments are never opened by this handler.
$attachmentGrid.ToolTip = 'Double-click a PDF attachment to open it in your default PDF viewer.'
$attachmentGrid.Add_MouseDoubleClick({
    $part = $attachmentGrid.SelectedItem
    if ($null -eq $part -or $null -eq $script:Current) { return }
    try {
        $pdfSignature = $false
        if ($null -ne $part.Bytes -and $part.Bytes.Length -ge 5) {
            $pdfSignature = ($script:Latin1.GetString([byte[]]$part.Bytes,0,5) -ceq '%PDF-')
        }
        $pdfName = ([string]$part.Name -match '(?i)\.pdf$')
        $pdfType = ([string]$part.Type -ieq 'application/pdf')
        if (-not (($pdfName -or $pdfType) -and $pdfSignature)) {
            $status.Text = 'Preview is available for PDF attachments only. Use Extract selected attachments for other files.'
            return
        }
        if (-not [IO.Directory]::Exists($script:PreviewFolder)) {
            [void][IO.Directory]::CreateDirectory($script:PreviewFolder)
        }
        $fileName = Get-SafeName ([string]$part.Name)
        if (-not $fileName.EndsWith('.pdf',[StringComparison]::OrdinalIgnoreCase)) {
            $fileName += '.pdf'
        }
        $path = Get-UniquePath $script:PreviewFolder $fileName
        [IO.File]::WriteAllBytes($path,[byte[]]$part.Bytes)
        # Open the data file through its registered association, not an executable or shell command.
        Start-Process -FilePath $path -ErrorAction Stop
        $status.Text = 'Opened PDF in default viewer: ' + $fileName + ' (temporary preview copy)'
    } catch {
        $status.Text = 'Could not open PDF: ' + $_.Exception.Message
        [System.Windows.MessageBox]::Show($status.Text,'AIM EML Viewer',
            [System.Windows.MessageBoxButton]::OK,[System.Windows.MessageBoxImage]::Warning) | Out-Null
    }
})


function Update-MessageList {
    $messageGrid.ItemsSource=$null
    $messageGrid.ItemsSource=$script:Messages.ToArray()
    $status.Text = 'Loaded ' + $script:Messages.Count + ' email(s). Select a row to inspect attachments.'
    if ($script:Messages.Count -gt 0) { $messageGrid.SelectedIndex=0 }
}
$messageGrid.Add_SelectionChanged({
    $script:Current=$messageGrid.SelectedItem
    if ($null -eq $script:Current) { return }
    $e=$script:Current
    $info.Text="File: $($e.FileName)`r`nFrom: $($e.From)`r`nTo: $($e.To)`r`nDate: $($e.Date)`r`nSubject: $($e.Subject)`r`nAttachments: $($e.Attachments.Count)"
    if ($e.Error) {
        $preview.Text='ERROR READING EMAIL: ' + $e.Error
    } else {
        $preview.Text= if ($e.PlainBody) { $e.PlainBody } elseif ($e.HtmlBody) { $e.HtmlBody } else { '[No readable message body]' }
        if ($e.Warnings.Count -gt 0) { $preview.Text += "`r`n`r`nWarnings:`r`n" + ($e.Warnings -join "`r`n") }
    }
    $attachmentGrid.ItemsSource=$null
    $attachmentGrid.ItemsSource=$e.Attachments.ToArray()
})
$btnOpen.Add_Click({
    $dlg=New-Object Microsoft.Win32.OpenFileDialog
    $dlg.Title='Select saved email(s)'; $dlg.Filter='Email files (*.eml;*.txt)|*.eml;*.txt|All files (*.*)|*.*'
    $dlg.Multiselect=$true
    if ($dlg.ShowDialog($window) -ne $true) { return }
    $script:Messages.Clear()
    foreach ($p in $dlg.FileNames) {
        try { [void]$script:Messages.Add((Read-EmlFile $p)) }
        catch { [void]$script:Messages.Add((New-ErrorMessage $p $_.Exception.Message)) }
    }
    Update-MessageList
})
$btnFolder.Add_Click({
    $folder=Select-Folder 'Select folder containing downloaded .eml files'
    if (-not $folder) { return }
    $script:SelectedFolder=$folder
    $script:Messages.Clear()
    $files=@(Get-ChildItem -LiteralPath $folder -Filter '*.eml' -File | Sort-Object Name)
    foreach ($f in $files) {
        try { [void]$script:Messages.Add((Read-EmlFile $f.FullName)) }
        catch { [void]$script:Messages.Add((New-ErrorMessage $f.FullName $_.Exception.Message)) }
    }
    Update-MessageList
    if ($files.Count -eq 0) { $status.Text='No .eml files found. For a renamed .txt email, use Open .eml / .txt.' }
})
$btnExport.Add_Click({
    if (-not $script:Current) { $status.Text='Select an email first.'; return }
    $parts=@($attachmentGrid.SelectedItems)
    if ($parts.Count -eq 0) { $parts=@($script:Current.Attachments.ToArray()) }
    if ($parts.Count -eq 0) { $status.Text='This email has no attachments.'; return }
    $folder=Select-Folder 'Select where to save attachments'
    if (-not $folder) { return }
    $saved=0; $failed=0
    foreach ($part in $parts) {
        try {
            $path=Get-UniquePath $folder $part.Name
            [IO.File]::WriteAllBytes($path,[byte[]]$part.Bytes)
            $saved++
        } catch { $failed++; $status.Text='Extraction error: ' + $_.Exception.Message }
    }
    $status.Text="Saved $saved attachment(s) to $folder. Failed: $failed. No existing files overwritten."
})
$btnPdf.Add_Click({
    if ($script:Messages.Count -eq 0) { $status.Text='Load emails first.'; return }
    $folder=Select-Folder 'Select output folder for PDFs and CSV manifest'
    if (-not $folder) { return }
    try {
        $r=Export-Parts -Emails @($script:Messages.ToArray()) -Destination $folder -PdfOnly -WriteManifest
        $status.Text="PDF extraction: $($r.Saved) saved, $($r.Failed) failed. CSV: $($r.Manifest)"
        [System.Windows.MessageBox]::Show("Saved: $($r.Saved)`nErrors: $($r.Failed)`nManifest: $($r.Manifest)",'AIM EML Viewer') | Out-Null
    } catch { $status.Text='Batch extraction error: '+$_.Exception.Message }
})
$btnAll.Add_Click({
    if ($script:Messages.Count -eq 0) { $status.Text='Load emails first.'; return }
    $folder=Select-Folder 'Select output folder for attachments and CSV manifest'
    if (-not $folder) { return }
    try {
        $r=Export-Parts -Emails @($script:Messages.ToArray()) -Destination $folder -WriteManifest
        $status.Text="All attachments: $($r.Saved) saved, $($r.Failed) failed. CSV: $($r.Manifest)"
        [System.Windows.MessageBox]::Show("Saved: $($r.Saved)`nErrors: $($r.Failed)`nManifest: $($r.Manifest)",'AIM EML Viewer') | Out-Null
    } catch { $status.Text='Batch extraction error: '+$_.Exception.Message }
})

if ($InitialPath -and (Test-Path -LiteralPath $InitialPath)) {
    if (Test-Path -LiteralPath $InitialPath -PathType Container) {
        $script:SelectedFolder=(Resolve-Path -LiteralPath $InitialPath).Path
        foreach ($f in @(Get-ChildItem -LiteralPath $InitialPath -Filter '*.eml' -File)) {
            try { [void]$script:Messages.Add((Read-EmlFile $f.FullName)) }
            catch { [void]$script:Messages.Add((New-ErrorMessage $f.FullName $_.Exception.Message)) }
        }
    } else {
        try { [void]$script:Messages.Add((Read-EmlFile $InitialPath)) }
        catch { [void]$script:Messages.Add((New-ErrorMessage $InitialPath $_.Exception.Message)) }
    }
    Update-MessageList
}
[void]$window.ShowDialog()
