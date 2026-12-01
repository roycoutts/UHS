# Windows PowerShell 5.1
# Clipboard Contention Monitor
# Press Ctrl+C to stop.

if (-not ('ClipboardMonitor.NativeMethods' -as [type])) {

    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

namespace ClipboardMonitor
{
    public static class NativeMethods
    {
        [DllImport("user32.dll")]
        public static extern IntPtr GetOpenClipboardWindow();

        [DllImport("user32.dll")]
        public static extern uint GetWindowThreadProcessId(
            IntPtr hWnd,
            out uint processId
        );
    }
}
"@
}

$LogFolder = "C:\Temp\ClipboardDiagnostics"
$LogFile = Join-Path $LogFolder "ClipboardLocks.csv"

$PollIntervalMs = 100
$WarningThresholdMs = 500
$CriticalThresholdMs = 2000

New-Item -Path $LogFolder `
    -ItemType Directory -Force | Out-Null

$PreviousHandle = [IntPtr]::Zero
$LockTimer = New-Object System.Diagnostics.Stopwatch
$LastReportedLevel = 0

Write-Host ""
Write-Host "Clipboard Contention Monitor" -ForegroundColor Cyan
Write-Host "============================" -ForegroundColor Cyan
Write-Host "Log: $LogFile"
Write-Host "Press Ctrl+C to stop."
Write-Host ""

while ($true) {

    $Handle = [ClipboardMonitor.NativeMethods]::
        GetOpenClipboardWindow()

    if ($Handle -ne [IntPtr]::Zero) {

        if ($Handle -ne $PreviousHandle) {

            $LockTimer.Restart()
            $LastReportedLevel = 0
        }

        $ElapsedMs = $LockTimer.ElapsedMilliseconds

        [uint32]$LockingProcessId = 0

        $ThreadId = [ClipboardMonitor.NativeMethods]::
            GetWindowThreadProcessId(
                $Handle,
                [ref]$LockingProcessId
            )

        $Process = Get-Process -Id $LockingProcessId `
            -ErrorAction SilentlyContinue

        $ProcessName = if ($Process) {
            $Process.ProcessName
        }
        else {
            "Unknown"
        }

        $Level = 0
        $Status = "Normal"
        $Color = "Gray"

        if ($ElapsedMs -ge $CriticalThresholdMs) {
            $Level = 2
            $Status = "CRITICAL"
            $Color = "Red"
        }
        elseif ($ElapsedMs -ge $WarningThresholdMs) {
            $Level = 1
            $Status = "WARNING"
            $Color = "Yellow"
        }

        if ($Level -gt $LastReportedLevel) {

            $Entry = [PSCustomObject]@{
                Timestamp   = Get-Date -Format "yyyy-MM-dd HH:mm:ss.fff"
                Status      = $Status
                ProcessName = $ProcessName
                ProcessId   = $LockingProcessId
                ThreadId    = $ThreadId
                Window      = $Handle.ToInt64()
                DurationMs  = $ElapsedMs
            }

            $Entry | Export-Csv -Path $LogFile `
                -Append -NoTypeInformation

            Write-Host (
                "[{0}] {1}: {2} (PID {3}) - {4} ms" -f
                $Entry.Timestamp,
                $Status,
                $ProcessName,
                $LockingProcessId,
                $ElapsedMs
            ) -ForegroundColor $Color

            $LastReportedLevel = $Level
        }
    }
    else {

        if ($PreviousHandle -ne [IntPtr]::Zero) {

            if ($LastReportedLevel -gt 0) {

                Write-Host (
                    "[{0}] Clipboard released after {1} ms" -f
                    (Get-Date -Format "HH:mm:ss.fff"),
                    $LockTimer.ElapsedMilliseconds
                ) -ForegroundColor Green
            }
        }

        $LockTimer.Reset()
        $LastReportedLevel = 0
    }

    $PreviousHandle = $Handle

    Start-Sleep -Milliseconds $PollIntervalMs
}
