#requires -Version 5.1
<#
.SYNOPSIS
  Standalone mouse-coordinate proof of concept for a remote/custom Copy Everything icon.
.DESCRIPTION
  Calibrates the Copy Everything icon relative to the containing top-level window,
  previews the click location, and clicks ONLY with explicit confirmation.
  Parses only the tab-separated ID label from clipboard text; does not print or save
  other copied profile fields. Does not touch Clinical Task Workbench or GitHub.
.NOTES
  Run: powershell.exe -NoProfile -STA -File .\Test-ProfileCopyCoordinates.ps1
  Measured icon: 12x14, bottom right ~376x193 relative to outer window;
  estimated CENTER is (370,186). Prefer cursor calibration to validate this.
  Copy action replaces clipboard contents. Use against an authorized profile only.
#>
[CmdletBinding()]
param()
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
    if ($matchesFound.Count -gt 1) { Write-Warning 'Multiple different ID values found; no selection made.' }
    return $null
}
function Read-ClipboardID {
    try {
        if (-not [System.Windows.Forms.Clipboard]::ContainsText()) { return $null }
        return Get-ProfileID -Text ([System.Windows.Forms.Clipboard]::GetText())
    }
    catch {
        Write-Warning ('Could not read clipboard: {0}' -f $_.Exception.GetType().Name)
        return $null
    }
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
                Write-Host 'WARNING: This will click the target application and replace clipboard content.' -ForegroundColor Yellow
                if ((Read-Host 'Type CLICK to confirm') -cne 'CLICK') { Write-Host 'Cancelled.'; break }
                # Stale clipboard contents must never count as success.
                [System.Windows.Forms.Clipboard]::Clear()
                if (-not [ProfileClickPOC.Native]::SetCursorPos($pt.X,$pt.Y)) { throw 'Could not move mouse.' }
                Start-Sleep -Milliseconds 120
                # Check again in case another window appeared after moving.
                $validPt = Get-ClickPoint
                [ProfileClickPOC.Native]::mouse_event(0x0002,0,0,0,[UIntPtr]::Zero) # left down
                Start-Sleep -Milliseconds 65
                [ProfileClickPOC.Native]::mouse_event(0x0004,0,0,0,[UIntPtr]::Zero) # left up
                $id = $null
                for ($attempt=0; $attempt -lt 20; $attempt++) {
                    Start-Sleep -Milliseconds 150
                    $id = Read-ClipboardID
                    if ($null -ne $id) { break }
                }
                if ($null -ne $id) { Write-Host ('Captured ID: {0}' -f $id) -ForegroundColor Green }
                else { Write-Warning 'No valid ID copied. Possible miss, delayed clipboard, or application restriction.' }
            }
            '4' {
                $id = Read-ClipboardID
                if ($null -ne $id) { Write-Host ('Found ID: {0}' -f $id) -ForegroundColor Green }
                else { Write-Warning 'No unambiguous tab-delimited ID: found.' }
            }
            default { Write-Host 'Choose 1, 2, 3, 4 or Q.' }
        }
    }
    catch { Write-Host ('Test stopped safely: ' + $_.Exception.Message) -ForegroundColor Yellow }
}
