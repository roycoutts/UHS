#requires -Version 5.1
<#
.SYNOPSIS
  Standalone mouse-coordinate proof of concept for a remote/custom Copy Everything icon.
.DESCRIPTION
  Calibrates the Copy Everything icon relative to the containing top-level window,
  previews the click location, and clicks ONLY with explicit confirmation.
  Uses clipboard retries, a per-click marker, and best-effort in-memory backup
  and restoration of original text. Only the numeric ID is printed; full
  security profiles are not logged or saved. Does not touch Clinical Task Workbench.
.NOTES
  Run: powershell.exe -NoProfile -STA -File .\Test-ProfileCopyCoordinates.ps1
  Measured icon: 12x14, bottom right ~376x193 relative to outer window;
  estimated CENTER is (370,186). Prefer cursor calibration to validate this.
  This can restore original plain text but cannot guarantee preservation of rich
  clipboard formats. Verify the intended application before each click.
  Use against an authorized profile only.
#>
[CmdletBinding()]
param([switch]$SelfTest)
$ErrorActionPreference = 'Stop'

if ([System.Threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA') {
    Write-Host 'Relaunching in STA mode.' -ForegroundColor Yellow
    Start-Process -FilePath (Join-Path $PSHOME 'powershell.exe') -ArgumentList @(
        '-NoProfile', '-STA', '-File', ('"{0}"' -f $PSCommandPath))
    return
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;
namespace ProfileClickPOC {
    public static class Native {
        [StructLayout(LayoutKind.Sequential)]
        public struct POINT { public int X; public int Y; }
        [StructLayout(LayoutKind.Sequential)]
        public struct RECT { public int Left, Top, Right, Bottom; }
        [DllImport("user32.dll")] [return: MarshalAs(UnmanagedType.Bool)]
        public static extern bool SetProcessDPIAware();
        [DllImport("user32.dll")] [return: MarshalAs(UnmanagedType.Bool)]
        public static extern bool GetCursorPos(out POINT point);
        [DllImport("user32.dll")] [return: MarshalAs(UnmanagedType.Bool)]
        public static extern bool SetCursorPos(int x, int y);
        [DllImport("user32.dll")] public static extern IntPtr WindowFromPoint(POINT point);
        [DllImport("user32.dll")] public static extern IntPtr GetAncestor(IntPtr hwnd, uint flags);
        [DllImport("user32.dll")] [return: MarshalAs(UnmanagedType.Bool)]
        public static extern bool GetWindowRect(IntPtr hwnd, out RECT rect);
        [DllImport("user32.dll")] [return: MarshalAs(UnmanagedType.Bool)]
        public static extern bool IsWindow(IntPtr hwnd);
        [DllImport("user32.dll")] [return: MarshalAs(UnmanagedType.Bool)]
        public static extern bool IsWindowVisible(IntPtr hwnd);
        [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint pid);
        [DllImport("user32.dll")] public static extern int GetWindowTextLength(IntPtr hwnd);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        public static extern int GetWindowText(IntPtr hwnd, StringBuilder text, int count);
        [DllImport("user32.dll")] public static extern void mouse_event(uint flags, uint dx, uint dy, uint data, UIntPtr extraInfo);
        [DllImport("user32.dll")] public static extern uint GetClipboardSequenceNumber();
    }
}
'@ -ErrorAction Stop

# Ensure cursor and window coordinates are in the same desktop pixel space.
try { [void][ProfileClickPOC.Native]::SetProcessDPIAware() } catch { }

function Get-MousePoint {
    $p = New-Object ProfileClickPOC.Native+POINT
    if (-not [ProfileClickPOC.Native]::GetCursorPos([ref]$p)) { throw 'Cannot read mouse coordinates.' }
    return $p
}
function Get-RootAtPoint {
    param($Point)
    $hit = [ProfileClickPOC.Native]::WindowFromPoint($Point)
    if ($hit -eq [IntPtr]::Zero) { throw 'No window was found under the mouse.' }
    $root = [ProfileClickPOC.Native]::GetAncestor($hit, 2) # GA_ROOT
    if ($root -eq [IntPtr]::Zero) { throw 'Unable to find top-level window.' }
    return $root
}
function Get-WindowRectangle {
    param([IntPtr]$Window)
    $rect = New-Object ProfileClickPOC.Native+RECT
    if (-not [ProfileClickPOC.Native]::GetWindowRect($Window,[ref]$rect)) { throw 'Unable to read target window geometry.' }
    return $rect
}
function Get-WindowFingerprint {
    param([IntPtr]$Window)
    [uint32]$pid = 0
    [void][ProfileClickPOC.Native]::GetWindowThreadProcessId($Window,[ref]$pid)
    $len = [ProfileClickPOC.Native]::GetWindowTextLength($Window)
    $sb = New-Object System.Text.StringBuilder ($len + 1)
    [void][ProfileClickPOC.Native]::GetWindowText($Window,$sb,$sb.Capacity)
    return [pscustomobject]@{ Pid=$pid; Title=$sb.ToString() }
}
function Get-ProfileID {
    param([string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return $null }
    $matchesFound = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($line in ($Text -split '\r?\n')) {
        $cells = $line -split '\t'
        for ($i=0; $i -lt ($cells.Length - 1); $i++) {
            if ($cells[$i].Trim() -ceq 'ID:') {
                $value = $cells[$i + 1].Trim()
                if ($value -cmatch '^\d+$') { [void]$matchesFound.Add($value) }
            }
        }
    }
    if ($matchesFound.Count -eq 1) { foreach ($id in $matchesFound) { return $id } }
    # Ambiguity is reported by caller without exposing copied profile contents.
    return $null
}
# Keep all clipboard content in memory. Never print it, persist it, or include
# caught exception messages that may contain profile text.
function Read-ClipboardSnapshot {
    param([int]$MaxAttempts=8,[int]$RetryMilliseconds=90)
    $lastError = ''
    for ($i=1; $i -le $MaxAttempts; $i++) {
        try {
            $obj = [System.Windows.Forms.Clipboard]::GetDataObject()
            $formats = if ($null -eq $obj) { @() } else { @($obj.GetFormats()) }
            $hasText = [System.Windows.Forms.Clipboard]::ContainsText()
            $value = if ($hasText) { [System.Windows.Forms.Clipboard]::GetText() } else { '' }
            return [pscustomobject]@{
                Success=$true; HasText=$hasText; Text=$value
                Formats=$formats; Attempts=$i; ErrorType=''
            }
        } catch {
            $lastError = $_.Exception.GetType().Name
            if ($i -lt $MaxAttempts) { Start-Sleep -Milliseconds $RetryMilliseconds }
        }
    }
    return [pscustomobject]@{
        Success=$false; HasText=$false; Text=''; Formats=@()
        Attempts=$MaxAttempts; ErrorType=$lastError
    }
}
function Write-ClipboardText {
    param([AllowEmptyString()][string]$Value,[int]$MaxAttempts=8)
    $lastError=''
    for ($i=1; $i -le $MaxAttempts; $i++) {
        try {
            # SetDataObject supports an empty marker and persists after script exit.
            [System.Windows.Forms.Clipboard]::SetDataObject($Value,$true,8,90)
            return [pscustomobject]@{Success=$true;Attempts=$i;ErrorType=''}
        } catch {
            $lastError=$_.Exception.GetType().Name
            if ($i -lt $MaxAttempts) { Start-Sleep -Milliseconds 90 }
        }
    }
    return [pscustomobject]@{Success=$false;Attempts=$MaxAttempts;ErrorType=$lastError}
}
function Clear-ClipboardWithRetry {
    param([int]$MaxAttempts=8)
    $lastError=''
    for($i=1;$i -le $MaxAttempts;$i++) {
        try {
            [System.Windows.Forms.Clipboard]::Clear()
            return [pscustomobject]@{Success=$true;Attempts=$i;ErrorType=''}
        } catch {
            $lastError=$_.Exception.GetType().Name
            if ($i -lt $MaxAttempts) { Start-Sleep -Milliseconds 90 }
        }
    }
    return [pscustomobject]@{Success=$false;Attempts=$MaxAttempts;ErrorType=$lastError}
}
function Restore-OriginalClipboard {
    param($Original)
    if ($null -eq $Original -or -not $Original.Success) {
        return [pscustomobject]@{Success=$false;Reason='No usable original clipboard snapshot.'}
    }
    if ($Original.HasText) {
        $result=Write-ClipboardText -Value $Original.Text
    } else {
        $result=Clear-ClipboardWithRetry
    }
    if (-not $result.Success) {
        return [pscustomobject]@{Success=$false;Reason=('Clipboard restore failed ({0}, {1} attempts).' -f $result.ErrorType,$result.Attempts)}
    }
    $verification=Read-ClipboardSnapshot
    if (-not $verification.Success) {
        return [pscustomobject]@{Success=$false;Reason='Restoration attempted, but verification was blocked by clipboard contention.'}
    }
    $ok = if ($Original.HasText) {
        $verification.HasText -and $verification.Text -ceq $Original.Text
    } else { -not $verification.HasText }
    return [pscustomobject]@{Success=$ok;Reason=$(if ($ok) {'Original plain text restored (rich formats not guaranteed).'} else {'Restoration verification did not match original plain text.'})}
}
function Wait-ForFreshID {
    param([Parameter(Mandatory=$true)][string]$Marker,[uint32]$MarkerSequence,
          [int]$MaxWaitMilliseconds=6500,[int]$PollMilliseconds=125)
    $timer=[Diagnostics.Stopwatch]::StartNew()
    $reads=0; $contention=0; $invalid=0; $sawFresh=$false
    while($timer.ElapsedMilliseconds -lt $MaxWaitMilliseconds) {
        Start-Sleep -Milliseconds $PollMilliseconds
        $snapshot=Read-ClipboardSnapshot -MaxAttempts 3 -RetryMilliseconds 65
        $reads++
        if (-not $snapshot.Success) { $contention++; continue }
        $sequence=[ProfileClickPOC.Native]::GetClipboardSequenceNumber()
        if ($sequence -eq $MarkerSequence -or -not $snapshot.HasText -or $snapshot.Text -ceq $Marker) { continue }
        $sawFresh=$true
        $id=Get-ProfileID -Text $snapshot.Text
        if ($null -ne $id) {
            return [pscustomobject]@{Success=$true;ID=$id;Reads=$reads;Contention=$contention;Invalid=$invalid;Reason='Fresh clipboard update with exactly one tab-delimited numeric ID.'}
        }
        $invalid++
    }
    $reason = if ($sawFresh) { 'Clipboard changed, but no unambiguous ID field was found.' }
              elseif ($contention -gt 0) { 'Clipboard never returned a valid fresh profile (read contention occurred).' }
              else { 'No new profile was copied after the click (timeout).' }
    return [pscustomobject]@{Success=$false;ID=$null;Reads=$reads;Contention=$contention;Invalid=$invalid;Reason=$reason}
}
function Test-ClipboardIDExtraction {
    $a=Get-ProfileID -Text ("Name:	Example User	ID:	5631`r`nStatus:	Active")
    $b=Get-ProfileID -Text ("ID:	5631`r`nID:	9999")
    $c=Get-ProfileID -Text ("Name:	Example User	ID:	not-an-id")
    if ($a -cne '5631' -or $null -ne $b -or $null -ne $c) { throw 'ID extraction self-test failed.' }
    Write-Host 'PASS: Valid tab-delimited ID, ambiguous IDs rejected, invalid IDs rejected.' -ForegroundColor Green
}
function Get-ClickPoint {
    if ($null -eq $script:TargetHandle) { throw 'Calibrate first (option 1).' }
    if (-not [ProfileClickPOC.Native]::IsWindow($script:TargetHandle) -or
        -not [ProfileClickPOC.Native]::IsWindowVisible($script:TargetHandle)) {
        throw 'Original target window no longer exists or is hidden; recalibrate.'
    }
    $fingerprint = Get-WindowFingerprint $script:TargetHandle
    if ($fingerprint.Pid -ne $script:TargetPid -or $fingerprint.Title -cne $script:TargetTitle) {
        throw 'Target window identity changed. Recalibrate before clicking.'
    }
    $r = Get-WindowRectangle $script:TargetHandle
    $x = $r.Left + $script:OffsetX
    $y = $r.Top + $script:OffsetY
    if ($x -lt $r.Left -or $x -ge $r.Right -or $y -lt $r.Top -or $y -ge $r.Bottom) {
        throw 'Click point is outside the target window. Recalibrate.'
    }
    $p = New-Object ProfileClickPOC.Native+POINT
    $p.X = $x; $p.Y = $y
    $hitRoot = Get-RootAtPoint -Point $p
    if ($hitRoot -ne $script:TargetHandle) {
        throw 'Another window appears over the target point. Do not click; uncover the icon and retry.'
    }
    return [pscustomobject]@{X=$x;Y=$y;Rect=$r}
}

$script:TargetHandle = $null
$script:TargetPid = 0
$script:TargetTitle = ''
$script:OffsetX = 0
$script:OffsetY = 0
Write-Host ''
Write-Host 'Profile Copy Everything - coordinate proof of concept' -ForegroundColor Cyan
Write-Host 'Standalone only. Nothing is committed or changed in Clinical Task Workbench.'
Write-Host 'Measurements: icon 12x14; expected bottom-right 376x193; center approx 370x186.'
Write-Host 'Use option 1 to calibrate precisely before clicking.' -ForegroundColor Yellow
if ($SelfTest) { Test-ClipboardIDExtraction; return }

while ($true) {
    Write-Host ''
    Write-Host '[1] Calibrate: hover center of icon + Enter'
    Write-Host '[2] Preview exact click coordinates'
    Write-Host '[3] Click Copy Everything and extract ID (confirmation required)'
    Write-Host '[4] Extract ID from existing clipboard (no click)'
    Write-Host '[Q] Quit'
    $choice = (Read-Host 'Choose').Trim()
    if ($choice -match '^(q|quit|exit)$') { break }
    try {
        switch ($choice) {
            '1' {
                Write-Host 'Position the mouse at the CENTER of Copy Everything, without clicking.'
                [void](Read-Host 'Press Enter when positioned')
                $p = Get-MousePoint
                $h = Get-RootAtPoint -Point $p
                $r = Get-WindowRectangle $h
                $fp = Get-WindowFingerprint $h
                $script:TargetHandle = $h
                $script:TargetPid = $fp.Pid
                $script:TargetTitle = $fp.Title # stored in memory for identity check, never displayed/saved
                $script:OffsetX = $p.X - $r.Left
                $script:OffsetY = $p.Y - $r.Top
                Write-Host ('Calibrated icon center: relative to outer window = ({0}, {1}) pixels' -f $script:OffsetX,$script:OffsetY) -ForegroundColor Green
                Write-Host ('Top-level window size: {0} x {1} pixels (PID {2}).' -f ($r.Right-$r.Left),($r.Bottom-$r.Top),$fp.Pid)
                Write-Host ('Difference from measured (370,186): X={0}, Y={1}.' -f ($script:OffsetX-370),($script:OffsetY-186))
                Write-Host 'The calibrated offsets will follow the window if moved.'
            }
            '2' {
                $pt = Get-ClickPoint
                Write-Host ('Preview: screen ({0},{1}), window-relative ({2},{3}); NO CLICK performed.' -f $pt.X,$pt.Y,$script:OffsetX,$script:OffsetY) -ForegroundColor Cyan
                Write-Host 'Verify that these offsets match the icon center (about 370,186).'
            }
            '3' {
                $pt = Get-ClickPoint
                Write-Host ('Target point: screen ({0},{1}), relative ({2},{3}).' -f $pt.X,$pt.Y,$script:OffsetX,$script:OffsetY)
                Write-Host 'WARNING: This will click the target application and temporarily replace clipboard content.' -ForegroundColor Yellow
                if ((Read-Host 'Type CLICK to confirm') -cne 'CLICK') { Write-Host 'Cancelled.'; break }

                $original=Read-ClipboardSnapshot
                if (-not $original.Success) { throw ('Cannot safely snapshot clipboard after {0} attempts ({1}). No click performed.' -f $original.Attempts,$original.ErrorType) }
                # The clipboard can contain HTML, image or app-specific formats.
                # Original text is captured in memory, but those formats are NOT preserved.
                $plainFormats=@('Text','UnicodeText','OEMText','Locale','System.String')
                $otherFormats=@($original.Formats | Where-Object { $_ -notin $plainFormats })
                if ($otherFormats.Count -gt 0) {
                    Write-Host 'WARNING: Clipboard contains additional formats. Only plain text can be restored; rich/application formats may be lost.' -ForegroundColor Yellow
                    if ((Read-Host 'Type TEXT to allow text-only restore, or Enter to cancel') -cne 'TEXT') {
                        Write-Host 'CANCELLED: Original clipboard left intact.' -ForegroundColor Yellow
                        break
                    }
                }
                $marker='CTW-POC-MARKER-' + [guid]::NewGuid().ToString('N')
                $marked=$false; $captured=$null; $restore=$null; $captureError=''
                $mouseBefore=Get-MousePoint
                try {
                    # A clipboard write can succeed before reporting a transient error.
                    # Arrange restoration before the first write attempt.
                    $marked=$true
                    $set=Write-ClipboardText -Value $marker
                    if (-not $set.Success) { throw ('Unable to set fresh clipboard marker ({0}). No click performed.' -f $set.ErrorType) }
                    $markedSnapshot=Read-ClipboardSnapshot
                    if (-not $markedSnapshot.Success -or -not $markedSnapshot.HasText -or $markedSnapshot.Text -cne $marker) {
                        throw 'Clipboard marker could not be verified. No click performed.'
                    }
                    $markerSequence=[ProfileClickPOC.Native]::GetClipboardSequenceNumber()
                    if ($markerSequence -eq 0) { throw 'Cannot verify clipboard sequence number. No click performed.' }
                    $pt=Get-ClickPoint
                    if (-not [ProfileClickPOC.Native]::SetCursorPos($pt.X,$pt.Y)) { throw 'Could not move mouse. No click performed.' }
                    Start-Sleep -Milliseconds 120
                    $pt=Get-ClickPoint
                    [ProfileClickPOC.Native]::mouse_event(0x0002,0,0,0,[UIntPtr]::Zero)
                    try { Start-Sleep -Milliseconds 65 }
                    finally { [ProfileClickPOC.Native]::mouse_event(0x0004,0,0,0,[UIntPtr]::Zero) }
                    $captured=Wait-ForFreshID -Marker $marker -MarkerSequence $markerSequence
                }
                catch {
                    $captureError=$_.Exception.GetType().Name + ': ' + $_.Exception.Message
                }
                finally {
                    # Restore cursor and original clipboard, even if a click or read failed.
                    [void][ProfileClickPOC.Native]::SetCursorPos($mouseBefore.X,$mouseBefore.Y)
                    if ($marked) { $restore=Restore-OriginalClipboard -Original $original }
                }
                if ($captureError) { Write-Host ('Capture error: ' + $captureError) -ForegroundColor Yellow }
                if ($null -ne $captured) {
                    Write-Host ('Capture diagnostics: {0} poll(s), {1} clipboard contention read(s), {2} invalid fresh read(s).' -f $captured.Reads,$captured.Contention,$captured.Invalid)
                    if ($captured.Success) { Write-Host ('Captured ID: {0}' -f $captured.ID) -ForegroundColor Green }
                    else { Write-Host ('Capture failed: {0}' -f $captured.Reason) -ForegroundColor Yellow }
                }
                if ($null -ne $restore) {
                    if ($restore.Success) { Write-Host 'Clipboard: original plain text restored and verified.' -ForegroundColor Green }
                    else { Write-Warning ('Clipboard: ' + $restore.Reason + ' The copied security profile might still be present; clear it manually if necessary.') }
                }
                if ($null -ne $captured -and $captured.Success -and $null -ne $restore -and $restore.Success) {
                    Write-Host 'FINAL STATUS: SUCCESS - fresh ID captured and clipboard text restored.' -ForegroundColor Green
                } else {
                    Write-Host 'FINAL STATUS: CHECK REQUIRED - capture or clipboard restoration was not fully verified.' -ForegroundColor Yellow
                }
            }
            '4' {
                $snapshot=Read-ClipboardSnapshot
                if (-not $snapshot.Success) { Write-Warning ('Clipboard busy after {0} attempts ({1}).' -f $snapshot.Attempts,$snapshot.ErrorType); break }
                $id=if($snapshot.HasText){Get-ProfileID -Text $snapshot.Text}else{$null}
                if ($null -ne $id) { Write-Host ('Found ID: {0} (existing clipboard; NOT verified fresh)' -f $id) -ForegroundColor Green }
                else { Write-Warning 'No unambiguous tab-delimited numeric ID: found.' }
            }
            default { Write-Host 'Choose 1, 2, 3, 4 or Q.' }
        }
    }
    catch { Write-Host ('Test stopped safely: ' + $_.Exception.Message) -ForegroundColor Yellow }
}
