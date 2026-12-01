#requires -Version 5.1
<#
.SYNOPSIS
    Standalone Windows PowerShell 5.1 UI Automation probe for a profile toolbar Copy control.
.DESCRIPTION
    No Workbench files, GitHub repositories, or application data are modified.
    Move the mouse over the Copy Everything icon, then press Enter in this console
    to inspect the element under the cursor and its UIA ancestor chain.
    Optional InvokePattern / LegacyIAccessible default-action tests require
    explicit menu selection. Only the ID is printed from clipboard text.
.NOTES
    Run: powershell.exe -NoProfile -STA -File .\Test-ProfileCopyControl.ps1
    The target application and PowerShell should normally run at the same
    Windows integrity level. Run neither as administrator unless necessary.
#>
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'

if ([System.Threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA') {
    Write-Host 'Restarting this standalone probe in STA mode...' -ForegroundColor Yellow
    $exe = Join-Path $PSHOME 'powershell.exe'
    Start-Process -FilePath $exe -ArgumentList @('-NoProfile', '-STA', '-File', ('"{0}"' -f $PSCommandPath))
    return
}

try {
    Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, WindowsBase -ErrorAction Stop
    Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
    if (-not ('ProfileCopyProbe.NativeMouse' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace ProfileCopyProbe {
    public static class NativeMouse {
        [StructLayout(LayoutKind.Sequential)]
        public struct POINT { public int X; public int Y; }
        [DllImport("user32.dll")]
        [return: MarshalAs(UnmanagedType.Bool)]
        public static extern bool GetCursorPos(out POINT p);
    }
}
'@ -ErrorAction Stop
    }
} catch {
    Write-Host ('Unable to load Windows UI Automation: ' + $_.Exception.Message) -ForegroundColor Red
    return
}

function Get-CursorAutomationElement {
    $point = New-Object ProfileCopyProbe.NativeMouse+POINT
    if (-not [ProfileCopyProbe.NativeMouse]::GetCursorPos([ref]$point)) {
        throw 'GetCursorPos failed.'
    }
    $location = [System.Windows.Point]::new([double]$point.X, [double]$point.Y)
    [System.Windows.Automation.AutomationElement]::FromPoint($location)
}

function Get-ElementTypeName {
    param([System.Windows.Automation.AutomationElement]$Element)
    try { return [string]$Element.Current.ControlType.ProgrammaticName.Replace('ControlType.', '') }
    catch { return '?' }
}

function Get-ElementPreviewName {
    param([System.Windows.Automation.AutomationElement]$Element)
    $typeName = Get-ElementTypeName -Element $Element
    # Profiles contain sensitive information. Don't echo text/document/value data.
    if ($typeName -notin @('Button','MenuItem','ToolBar','Pane','Group','Hyperlink')) {
        return '[suppressed]'
    }
    try {
        $name = [string]$Element.Current.Name
        if ([string]::IsNullOrWhiteSpace($name)) { return '[empty]' }
        if ($name.Length -gt 100) { return $name.Substring(0,100) + '...' }
        return $name
    } catch { return '[unavailable]' }
}

function Get-PatternNames {
    param([System.Windows.Automation.AutomationElement]$Element)
    try {
        $names = @($Element.GetSupportedPatterns() | ForEach-Object {
            [string]$_.ProgrammaticName.Replace('Pattern','').Replace('Identifiers.','')
        })
        if ($names.Count -eq 0) { return '(none)' }
        return ($names -join ', ')
    } catch { return '(not accessible)' }
}

function Get-ElementChain {
    param([System.Windows.Automation.AutomationElement]$StartingElement)
    $walker = [System.Windows.Automation.TreeWalker]::ControlViewWalker
    $results = New-Object 'System.Collections.Generic.List[System.Windows.Automation.AutomationElement]'
    $element = $StartingElement
    for ($i = 0; $i -lt 12 -and $null -ne $element; $i++) {
        $results.Add($element)
        try {
            if ((Get-ElementTypeName -Element $element) -eq 'Window') { break }
            $element = $walker.GetParent($element)
        } catch { break }
    }
    return $results.ToArray()
}

function Read-ProfileID {
    param([string]$ClipboardText)
    if ([string]::IsNullOrWhiteSpace($ClipboardText)) { return $null }
    # Match the literal tab-separated label/value pair, independent of line number.
    # Example: Name:<TAB>Example User<TAB>ID:<TAB>5631
    $ids = New-Object 'System.Collections.Generic.List[string]'
    foreach ($line in ($ClipboardText -split '\r?\n')) {
        $columns = $line -split '\t'
        for ($i = 0; $i -lt ($columns.Count - 1); $i++) {
            if ($columns[$i].Trim() -ceq 'ID:') {
                $value = $columns[$i + 1].Trim()
                if ($value -cmatch '^[0-9]+$') { $ids.Add($value) }
            }
        }
    }
    $unique = @($ids | Select-Object -Unique)
    if ($unique.Count -eq 1) { return $unique[0] }
    if ($unique.Count -gt 1) {
        Write-Host 'More than one distinct ID found; refusing to select one automatically.' -ForegroundColor Yellow
    }
    return $null
}

function Get-ClipboardTextSafe {
    try {
        if ([System.Windows.Forms.Clipboard]::ContainsText()) {
            return [System.Windows.Forms.Clipboard]::GetText()
        }
    } catch {
        Write-Host ('Clipboard read failed: ' + $_.Exception.Message) -ForegroundColor Yellow
    }
    return $null
}

function Show-NearbyButtons {
    param([System.Windows.Automation.AutomationElement]$Element)
    $root = $Element
    $walker = [System.Windows.Automation.TreeWalker]::ControlViewWalker
    for ($i = 0; $i -lt 12 -and $null -ne $root; $i++) {
        if ((Get-ElementTypeName -Element $root) -eq 'Window') { break }
        try { $parent = $walker.GetParent($root) } catch { break }
        if ($null -eq $parent) { break }
        $root = $parent
    }
    $condition = [System.Windows.Automation.PropertyCondition]::new(
        [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
        [System.Windows.Automation.ControlType]::Button)
    try { $buttons = $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, $condition) }
    catch {
        Write-Host ('Could not enumerate buttons: ' + $_.Exception.Message) -ForegroundColor Yellow
        return
    }
    Write-Host ('Accessible buttons under target window: {0}' -f $buttons.Count) -ForegroundColor Cyan
    $limit = [Math]::Min($buttons.Count, 50)
    for ($i = 0; $i -lt $limit; $i++) {
        $button = $buttons.Item($i)
        $autoId = try { [string]$button.Current.AutomationId } catch { '' }
        Write-Host ('  [{0,2}] {1} | AutomationId={2} | Patterns={3}' -f
            $i,(Get-ElementPreviewName $button),$autoId,(Get-PatternNames $button))
    }
    if ($buttons.Count -gt $limit) { Write-Host '(Remaining buttons omitted.)' }
}

$script:InspectedElements = @()
Write-Host ''
Write-Host 'Profile Copy Control - standalone UI Automation proof of concept' -ForegroundColor Cyan
Write-Host 'No Workbench changes. Profile clipboard contents are never displayed or logged.'
Write-Host 'Move the mouse over Copy Everything; do not click it until ready.'

while ($true) {
    Write-Host ''
    Write-Host '[1] Inspect control under mouse  [2] Invoke selected control  [3] Read ID from clipboard  [4] List target-window buttons  [Q] Quit'
    $action = (Read-Host 'Choose').Trim()
    if ($action -match '^(q|quit|exit)$') { break }
    switch ($action) {
        '1' {
            Write-Host 'Move the mouse over the Copy Everything icon, then press Enter here.'
            [void](Read-Host 'Press Enter when positioned')
            try {
                $element = Get-CursorAutomationElement
                $script:InspectedElements = @(Get-ElementChain -StartingElement $element)
                Write-Host 'UI Automation ancestor chain (0 = under mouse):' -ForegroundColor Cyan
                for ($i = 0; $i -lt $script:InspectedElements.Count; $i++) {
                    $item = $script:InspectedElements[$i]
                    $typeName = Get-ElementTypeName $item
                    $id = try { [string]$item.Current.AutomationId } catch { '' }
                    Write-Host (' [{0,2}] Type={1}; Name={2}; AutomationId={3}; Patterns={4}' -f
                        $i,$typeName,(Get-ElementPreviewName $item),$id,(Get-PatternNames $item))
                }
                Write-Host 'Tip: The icon may appear as a Button, Image, Pane, or unnamed control.'
            } catch { Write-Host ('Inspection failed: ' + $_.Exception.Message) -ForegroundColor Red }
        }
        '2' {
            if ($script:InspectedElements.Count -eq 0) {
                Write-Host 'Inspect the target control first using option 1.' -ForegroundColor Yellow
                continue
            }
            $indexText = (Read-Host 'Ancestor index to invoke (usually 0 or 1)').Trim()
            $index = 0
            if (-not [int]::TryParse($indexText, [ref]$index) -or $index -lt 0 -or $index -ge $script:InspectedElements.Count) {
                Write-Host 'Invalid index.' -ForegroundColor Yellow
                continue
            }
            $target = $script:InspectedElements[$index]
            $typeName = Get-ElementTypeName $target
            Write-Host ('Selected: {0}, {1}' -f $typeName,(Get-ElementPreviewName $target))
            if ($typeName -notin @('Button','MenuItem','Hyperlink','Image')) {
                Write-Host 'This does not look like a clickable control. Select its Button/MenuItem ancestor instead.' -ForegroundColor Yellow
                continue
            }
            if ((Read-Host 'Invoke this control now? Type YES to proceed') -cne 'YES') {
                Write-Host 'Cancelled; no action invoked.'
                continue
            }
            $before = Get-ClipboardTextSafe
            $invoked = $false
            try {
                $pattern = $null
                if ($target.TryGetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern,[ref]$pattern)) {
                    ([System.Windows.Automation.InvokePattern]$pattern).Invoke()
                    $invoked = $true
                    Write-Host 'UI Automation InvokePattern executed.' -ForegroundColor Green
                } elseif ($target.TryGetCurrentPattern([System.Windows.Automation.LegacyIAccessiblePattern]::Pattern,[ref]$pattern)) {
                    ([System.Windows.Automation.LegacyIAccessiblePattern]$pattern).DoDefaultAction()
                    $invoked = $true
                    Write-Host 'LegacyIAccessible default action executed.' -ForegroundColor Green
                } else {
                    Write-Host 'No InvokePattern or LegacyIAccessiblePattern available; no click was sent.' -ForegroundColor Yellow
                }
            } catch { Write-Host ('Automation action failed: ' + $_.Exception.Message) -ForegroundColor Red }
            if ($invoked) {
                Start-Sleep -Milliseconds 350
                $after = Get-ClipboardTextSafe
                if ($null -ne $after -and $after -cne $before) {
                    $userId = Read-ProfileID -ClipboardText $after
                    if ($null -ne $userId) { Write-Host ('SUCCESS - extracted ID: {0}' -f $userId) -ForegroundColor Green }
                    else { Write-Host 'Clipboard changed, but no unique tab-delimited ID field was found.' -ForegroundColor Yellow }
                } else {
                    Write-Host 'Clipboard did not change. The action may have failed or copied identical content.' -ForegroundColor Yellow
                }
            }
        }
        '3' {
            Write-Host 'Reading existing clipboard (only an ID will be printed).'
            $id = Read-ProfileID -ClipboardText (Get-ClipboardTextSafe)
            if ($null -ne $id) { Write-Host ('Found ID: {0}' -f $id) -ForegroundColor Green }
            else { Write-Host 'No unique tab-delimited ID field found.' -ForegroundColor Yellow }
        }
        '4' {
            if ($script:InspectedElements.Count -eq 0) {
                Write-Host 'Inspect the target control first using option 1.' -ForegroundColor Yellow
                continue
            }
            Show-NearbyButtons -Element $script:InspectedElements[0]
        }
        default { Write-Host 'Unknown choice.' -ForegroundColor Yellow }
    }
}
Write-Host 'Probe exited. Clipboard contents were not cleared, saved, or logged.'
