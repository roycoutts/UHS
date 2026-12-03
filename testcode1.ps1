
PS C:\scripts\Clinical-Task-Workbench> powershell.exe -NoProfile -STA -File .\Tests\Test-Clavier.ps1
PASS: Clavier mapping, shortcut, extra NPI tab, optional blanks, /quit, INI backup and safety checks.

PS C:\scripts\Clinical-Task-Workbench> powershell.exe -NoProfile -STA -File .\Tests\Test-WpfEditTransaction.ps1
PASS: Both grid views implement IEditableCollectionView
PASS: No edit transaction initially
PASS: Normal presentation refresh updates progress
PASS: User view has an active EditItem transaction
PASS: Real WPF view reproduces the original unguarded Refresh error
PASS: Guard defers refresh and leaves edit open
PASS: User edit transaction committed
PASS: Pending refresh completes after user edit commit
PASS: User view has active AddNew transaction
PASS: Guard defers refresh during AddNew
PASS: Refresh resumes after AddNew cancellation
PASS: Cancelled synthetic row is not retained
PASS: Task-grid edit is detected
PASS: Task-grid edit defers refresh
PASS: Task view refresh resumes after edit commit
WPF edit-transaction regression: 15 checks passed.

PS C:\scripts\Clinical-Task-Workbench> powershell.exe -NoProfile -STA -File .\Test-ClinicalTaskWorkbench.ps1
Testing workbench: C:\scripts\Clinical-Task-Workbench\Clinical_Task_Workbench.ps1
PASS: PowerShell parse errors: 0
PASS: First-run prompt safely handles an unshown WPF owner
PASS: Add Tasks standalone dialog restores original window state and retains task processing
PASS: Standalone Add Task prompt is centered and TopMost without minimized WPF Owner
PASS: Favorites handler retains task identity and launcher function scope
PASS: Manage Favorites handler avoids isolated closure scope
PASS: Clinical Locations module deployed
PASS: Clinical location operations delegated to module
PASS: DoctorMaster module deployed
PASS: DoctorMaster import and index delegated to module
PASS: EMOLST module deployed
PASS: EMOLST mapping, validation and summary delegated to module
PASS: Clavier module deployed
PASS: Clavier config, /load, and /quit delegated to module
PASS: Summary completion and task removal retain disarm safeguards
PASS: Workflow Assistant module deployed
PASS: Selected-task assistant panel uses shared advice module
PASS: Assistant cannot automatically trigger existing batch workflows
PASS: Batch Operations module deployed
PASS: Batch Operations UI delegates planning to shared module
PASS: Batch changes are selected-only, confirmed and rechecked
PASS: Exclusive location rules module deployed
PASS: Location switching requires confirmation and EMOLST rejects dual assignment
PASS: Add Users keeps main minimized across task prompts and restores it on all exits
PASS: Multiple-match AD picker remains accessible over minimized main window
PASS: AD lookup errors avoid minimized-window ownership
PASS: Deferred first-dialog activation and keyboard focus helper exists
PASS: Add Tasks and Add Users use deferred initial text focus
PASS: Add SSO uses deferred initial text focus
PASS: Add SSO minimizes once per sequence and restores on completion, Cancel and X
PASS: SSO dialog is centered TopMost with clipboard indicator and original validation
PASS: EPIC ID capture module deployed
PASS: Workbench imports EPIC capture module
PASS: EPIC capture button, result indicator, SSO autofill and validation wired
PASS: Workbench has one final ShowDialog and no duplicated file tail
PASS: EMOLST scripting dialog preserves existing Clavier behavior and explicit status save
PASS: EMOLST armed banner reads workbench state without isolated closure and shows dialog-owned errors
PASS: Clavier invocation supports active-dialog message ownership
PASS: EMOLST context menu routes to scripting window
PASS: EMOLST dialog exposes read-only Clavier runtime identity verification
PASS: EMOLST Status Save uses guarded presentation refresh instead of direct Users.Items.Refresh
PASS: EMOLST scripting commits pending Status edit before opening modal
PASS: EditItem and AddNew transaction detection protects CollectionView refresh
PASS: Presentation defers view refresh during active edit transactions
PASS: RowEditEnding schedules pending refresh after WPF commit
PASS: One EMOLST Script context menu item supports review-only access
PASS: EMOLST dialog title displays task, username and SSO
PASS: Embedded XAML sections valid (13 found)
PASS: Function present: Write-WorkbenchAudit
PASS: Function present: Protect-CsvCell
PASS: Function present: Get-WorkbenchReportRows
PASS: Function present: Export-WorkbenchCompletionReport
PASS: Function present: Show-WorkbenchAuditHistory
PASS: Function present: Read-WorkbenchSettings
PASS: Function present: Save-WorkbenchSettings
PASS: Function present: Save-WorkbenchSession
PASS: Function present: Invoke-EmolstClavier
PASS: GUI control present: btnExportReport
PASS: GUI control present: btnAuditHistory
PASS: GUI control present: btnAppSettings
PASS: CSV formula protection: equals sign
PASS: CSV formula protection: leading plus
PASS: CSV normal text unchanged
PASS: One report row generated for one mock task
PASS: Report task and identity mapping
PASS: Report SSO and summary flags
PASS: Report progress mapping

Phase 4 tests: 67 passed, 0 failed.

PS C:\scripts\Clinical-Task-Workbench> powershell.exe -NoProfile -STA -File .\Tests\Test-CompactWorkflowRelease.ps1
PASS: One final WPF entrypoint, no duplicated script tail
PASS: Deferred initial focus remains shared
PASS: Add Tasks restores original state without changing processing
PASS: Add Users keeps existing assignment loop and restores workbench
PASS: SSO clipboard and Epic indicator wiring retained
PASS: SSO digit validation and Save/Skip semantics retained
PASS: SSO loop handles Stop, Skip, audit and window restoration
PASS: EMOLST dialog reuses existing Clavier routine
PASS: EMOLST title, status persistence, armed guard and restoration retained
PASS: Single EMOLST Script menu available for review-only tasks
PASS: Epic capture retains freshness and restoration safeguards
PASS: Workbench close safety, session persistence and audit remain present
Release smoke checks: 12 passed.
