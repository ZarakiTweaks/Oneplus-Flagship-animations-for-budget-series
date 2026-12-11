Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$BaseDir = $PSScriptRoot
$AppFilesDir = Join-Path $BaseDir "app_files"
$InstallDir = Join-Path $env:LOCALAPPDATA "Z-Tweaks"
$StateFile = Join-Path $env:TEMP "ztweaks_install_state.txt"
$LogFile = Join-Path $env:TEMP "ztweaks_install.log"

# Color Palette (Z-Tweaks Dark Violet)
$BgMain      = [System.Drawing.Color]::FromArgb(17, 18, 24)
$BgCard      = [System.Drawing.Color]::FromArgb(25, 27, 36)
$BgInput     = [System.Drawing.Color]::FromArgb(15, 17, 23)
$BgLog       = [System.Drawing.Color]::FromArgb(11, 12, 16)
$BorderCol   = [System.Drawing.Color]::FromArgb(45, 49, 66)
$TextPrimary = [System.Drawing.Color]::FromArgb(243, 244, 246)
$TextMuted   = [System.Drawing.Color]::FromArgb(156, 163, 175)
$AccentPurp  = [System.Drawing.Color]::FromArgb(124, 58, 237)
$AccentLight = [System.Drawing.Color]::FromArgb(196, 181, 253)
$GreenOk     = [System.Drawing.Color]::FromArgb(16, 185, 129)
$RedErr      = [System.Drawing.Color]::FromArgb(239, 68, 68)

# Main Form
$form = New-Object System.Windows.Forms.Form
$form.Text = "Z-Tweaks — Setup Installer"
$form.ClientSize = New-Object System.Drawing.Size(690, 650)
$form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
$form.MaximizeBox = $false
$form.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
$form.BackColor = $BgMain
$form.ForeColor = $TextPrimary
$form.Font = New-Object System.Drawing.Font("Segoe UI", 9.5)

$icoPath = Join-Path $AppFilesDir "z_tweaks.ico"
if (Test-Path $icoPath) {
    try {
        $form.Icon = New-Object System.Drawing.Icon($icoPath)
    } catch {}
}

# Header Logo (cloned Bitmap so file/stream lock never occurs)
$picLogo = New-Object System.Windows.Forms.PictureBox
$picLogo.Location = New-Object System.Drawing.Point(22, 16)
$picLogo.Size = New-Object System.Drawing.Size(58, 58)
$picLogo.SizeMode = [System.Windows.Forms.PictureBoxSizeMode]::Zoom
$picLogo.BackColor = $BgMain
$pngPath = Join-Path $AppFilesDir "z_tweaks.png"
if (Test-Path $pngPath) {
    try {
        $bytes = [System.IO.File]::ReadAllBytes($pngPath)
        $ms = New-Object System.IO.MemoryStream(, $bytes)
        $tmpImg = [System.Drawing.Image]::FromStream($ms)
        $picLogo.Image = New-Object System.Drawing.Bitmap($tmpImg)
        $tmpImg.Dispose()
        $ms.Dispose()
    } catch {}
}
$form.Controls.Add($picLogo)

# Header Title & Subtitle
$lblTitle = New-Object System.Windows.Forms.Label
$lblTitle.Text = "Z-Tweaks — Setup Installer"
$lblTitle.Location = New-Object System.Drawing.Point(92, 18)
$lblTitle.Size = New-Object System.Drawing.Size(570, 30)
$lblTitle.Font = New-Object System.Drawing.Font("Segoe UI", 15, [System.Drawing.FontStyle]::Bold)
$lblTitle.ForeColor = [System.Drawing.Color]::White
$form.Controls.Add($lblTitle)

$lblSub = New-Object System.Windows.Forms.Label
$lblSub.Text = "Installs Python 3 runtime, Tkinter GUI dependencies, Google ADB tools, and Z-Tweaks payloads."
$lblSub.Location = New-Object System.Drawing.Point(94, 50)
$lblSub.Size = New-Object System.Drawing.Size(575, 22)
$lblSub.Font = New-Object System.Drawing.Font("Segoe UI", 9)
$lblSub.ForeColor = $TextMuted
$form.Controls.Add($lblSub)

function New-CardPanel([int]$x, [int]$y, [int]$w, [int]$h, [string]$title) {
    $pnl = New-Object System.Windows.Forms.Panel
    $pnl.Location = New-Object System.Drawing.Point($x, $y)
    $pnl.Size = New-Object System.Drawing.Size($w, $h)
    $pnl.BackColor = $BgCard

    $lbl = New-Object System.Windows.Forms.Label
    $lbl.Text = $title.ToUpper()
    $lbl.Location = New-Object System.Drawing.Point(14, 10)
    $lbl.Size = New-Object System.Drawing.Size(($w - 28), 18)
    $lbl.Font = New-Object System.Drawing.Font("Segoe UI", 8.5, [System.Drawing.FontStyle]::Bold)
    $lbl.ForeColor = $AccentLight
    $pnl.Controls.Add($lbl)

    $form.Controls.Add($pnl)
    return $pnl
}

# Card 1: Installation Folder
$cardPath = New-CardPanel 22 86 646 66 "Installation Folder"
$txtPath = New-Object System.Windows.Forms.TextBox
$txtPath.Text = $InstallDir
$txtPath.Location = New-Object System.Drawing.Point(14, 31)
$txtPath.Size = New-Object System.Drawing.Size(618, 24)
$txtPath.ReadOnly = $true
$txtPath.BackColor = $BgInput
$txtPath.ForeColor = $TextPrimary
$txtPath.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
$txtPath.Font = New-Object System.Drawing.Font("Consolas", 9.5)
$cardPath.Controls.Add($txtPath)

# Card 2: Components
$cardOpts = New-CardPanel 22 162 646 130 "Components to Install"

$chkPython = New-Object System.Windows.Forms.CheckBox
$chkPython.Text = "Install Python 3.12 + Tkinter GUI Runtime (if not already installed)"
$chkPython.Checked = $true
$chkPython.Location = New-Object System.Drawing.Point(16, 31)
$chkPython.Size = New-Object System.Drawing.Size(610, 22)
$chkPython.ForeColor = $TextPrimary
$cardOpts.Controls.Add($chkPython)

$chkAdb = New-Object System.Windows.Forms.CheckBox
$chkAdb.Text = "Download & install Google Android Platform Tools (ADB)"
$chkAdb.Checked = $true
$chkAdb.Location = New-Object System.Drawing.Point(16, 55)
$chkAdb.Size = New-Object System.Drawing.Size(610, 22)
$chkAdb.ForeColor = $TextPrimary
$cardOpts.Controls.Add($chkAdb)

$chkShortcuts = New-Object System.Windows.Forms.CheckBox
$chkShortcuts.Text = "Create Desktop & Start Menu shortcuts with Z-Tweaks icon"
$chkShortcuts.Checked = $true
$chkShortcuts.Location = New-Object System.Drawing.Point(16, 79)
$chkShortcuts.Size = New-Object System.Drawing.Size(610, 22)
$chkShortcuts.ForeColor = $TextPrimary
$cardOpts.Controls.Add($chkShortcuts)

$chkExe = New-Object System.Windows.Forms.CheckBox
$chkExe.Text = "Also compile standalone Z-Tweaks.exe via PyInstaller (optional, ~1 min)"
$chkExe.Checked = $false
$chkExe.Location = New-Object System.Drawing.Point(16, 103)
$chkExe.Size = New-Object System.Drawing.Size(610, 22)
$chkExe.ForeColor = $TextPrimary
$cardOpts.Controls.Add($chkExe)

# Card 3: Installation Steps
$cardSteps = New-CardPanel 22 302 646 136 "Installation Progress"
$stepLabelsText = @(
    "1. Copy Z-Tweaks app, icons, payloads & 5 ADB optimizer presets",
    "2. Verify or install Python 3 + Tkinter GUI runtime",
    "3. Download & extract Google Android Platform Tools (adb.exe)",
    "4. Configure runtime dependencies & optional standalone Z-Tweaks.exe",
    "5. Create Desktop & Start Menu shortcuts"
)
$stepControls = @()
for ($i = 0; $i -lt 5; $i++) {
    $sLbl = New-Object System.Windows.Forms.Label
    $sLbl.Text = "[  ] " + $stepLabelsText[$i]
    $sLbl.Location = New-Object System.Drawing.Point(16, (31 + ($i * 20)))
    $sLbl.Size = New-Object System.Drawing.Size(614, 19)
    $sLbl.Font = New-Object System.Drawing.Font("Segoe UI", 9)
    $sLbl.ForeColor = $TextMuted
    $cardSteps.Controls.Add($sLbl)
    $stepControls += $sLbl
}

# Progress Bar & Status Line
$progBar = New-Object System.Windows.Forms.ProgressBar
$progBar.Location = New-Object System.Drawing.Point(22, 448)
$progBar.Size = New-Object System.Drawing.Size(646, 14)
$progBar.Minimum = 0
$progBar.Maximum = 100
$progBar.Value = 0
$form.Controls.Add($progBar)

$lblStatus = New-Object System.Windows.Forms.Label
$lblStatus.Text = "Click 'Install' to set up Python, dependencies, and Z-Tweaks."
$lblStatus.Location = New-Object System.Drawing.Point(22, 466)
$lblStatus.Size = New-Object System.Drawing.Size(646, 20)
$lblStatus.Font = New-Object System.Drawing.Font("Segoe UI", 9, [System.Drawing.FontStyle]::Bold)
$lblStatus.ForeColor = $TextPrimary
$form.Controls.Add($lblStatus)

# Expanded Log Console (shows full error details clearly)
$txtLog = New-Object System.Windows.Forms.TextBox
$txtLog.Location = New-Object System.Drawing.Point(22, 490)
$txtLog.Size = New-Object System.Drawing.Size(646, 102)
$txtLog.Multiline = $true
$txtLog.ReadOnly = $true
$txtLog.ScrollBars = [System.Windows.Forms.ScrollBars]::Vertical
$txtLog.BackColor = $BgLog
$txtLog.ForeColor = $TextMuted
$txtLog.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
$txtLog.Font = New-Object System.Drawing.Font("Consolas", 8.5)
$txtLog.Text = "Ready to install Z-Tweaks."
$form.Controls.Add($txtLog)

# Footer Buttons
$btnCopyLog = New-Object System.Windows.Forms.Button
$btnCopyLog.Text = "Copy Log"
$btnCopyLog.Location = New-Object System.Drawing.Point(22, 604)
$btnCopyLog.Size = New-Object System.Drawing.Size(92, 32)
$btnCopyLog.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$btnCopyLog.FlatAppearance.BorderSize = 0
$btnCopyLog.BackColor = $BorderCol
$btnCopyLog.ForeColor = $TextPrimary
$btnCopyLog.Font = New-Object System.Drawing.Font("Segoe UI", 9, [System.Drawing.FontStyle]::Bold)
$form.Controls.Add($btnCopyLog)

$btnLaunch = New-Object System.Windows.Forms.Button
$btnLaunch.Text = "Launch Z-Tweaks Now"
$btnLaunch.Location = New-Object System.Drawing.Point(338, 604)
$btnLaunch.Size = New-Object System.Drawing.Size(164, 32)
$btnLaunch.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$btnLaunch.FlatAppearance.BorderSize = 0
$btnLaunch.BackColor = $GreenOk
$btnLaunch.ForeColor = [System.Drawing.Color]::White
$btnLaunch.Font = New-Object System.Drawing.Font("Segoe UI", 9.5, [System.Drawing.FontStyle]::Bold)
$btnLaunch.Visible = $false
$form.Controls.Add($btnLaunch)

$btnInstall = New-Object System.Windows.Forms.Button
$btnInstall.Text = "Install"
$btnInstall.Location = New-Object System.Drawing.Point(486, 604)
$btnInstall.Size = New-Object System.Drawing.Size(92, 32)
$btnInstall.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$btnInstall.FlatAppearance.BorderSize = 0
$btnInstall.BackColor = $AccentPurp
$btnInstall.ForeColor = [System.Drawing.Color]::White
$btnInstall.Font = New-Object System.Drawing.Font("Segoe UI", 9.5, [System.Drawing.FontStyle]::Bold)
$form.Controls.Add($btnInstall)

$btnClose = New-Object System.Windows.Forms.Button
$btnClose.Text = "Close"
$btnClose.Location = New-Object System.Drawing.Point(586, 604)
$btnClose.Size = New-Object System.Drawing.Size(82, 32)
$btnClose.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$btnClose.FlatAppearance.BorderSize = 0
$btnClose.BackColor = $BorderCol
$btnClose.ForeColor = $TextPrimary
$btnClose.Font = New-Object System.Drawing.Font("Segoe UI", 9.5, [System.Drawing.FontStyle]::Bold)
$form.Controls.Add($btnClose)

# Immediate check if extracted properly
if (-not (Test-Path $AppFilesDir)) {
    $lblStatus.Text = "Error: 'app_files' folder missing. Extract the entire ZIP folder first!"
    $lblStatus.ForeColor = $RedErr
    $txtLog.Text = "[ERROR] 'app_files' directory was not found next to Setup_Installer.ps1.`r`nPlease extract ALL files from Z-Tweaks_Installer.zip into a regular folder before running."
    $btnInstall.Enabled = $false
}

function Set-StepVisual([int]$activeStep, [bool]$allDone, [bool]$isErr) {
    for ($i = 0; $i -lt 5; $i++) {
        $stepNum = $i + 1
        $baseTxt = $stepLabelsText[$i]
        $ctrl = $stepControls[$i]
        if ($allDone -or $stepNum -lt $activeStep) {
            $ctrl.ForeColor = $GreenOk
            $ctrl.Text = "[OK] " + $baseTxt
        } elseif ($stepNum -eq $activeStep) {
            if ($isErr) {
                $ctrl.ForeColor = $RedErr
                $ctrl.Text = "[ERR] " + $baseTxt
            } else {
                $ctrl.ForeColor = $AccentLight
                $ctrl.Text = "[..] " + $baseTxt
            }
        } else {
            $ctrl.ForeColor = $TextMuted
            $ctrl.Text = "[  ] " + $baseTxt
        }
    }
}

$script:workerProc = $null
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 300

$timer.Add_Tick({
    if (Test-Path $LogFile) {
        try {
            $logTxt = Get-Content -Path $LogFile -Raw -ErrorAction SilentlyContinue
            if ($logTxt -and $txtLog.Text -ne $logTxt) {
                $txtLog.Text = $logTxt
                $txtLog.SelectionStart = $txtLog.Text.Length
                $txtLog.ScrollToCaret()
            }
        } catch {}
    }

    if (Test-Path $StateFile) {
        try {
            $lines = Get-Content -Path $StateFile -ErrorAction SilentlyContinue
            $prog = 0; $step = 1; $status = ""; $done = "0"; $err = ""
            foreach ($line in $lines) {
                if ($line -match "^PROGRESS=(\d+)") { $prog = [int]$Matches[1] }
                elseif ($line -match "^STEP=(\d+)") { $step = [int]$Matches[1] }
                elseif ($line -match "^STATUS=(.*)$") { $status = $Matches[1] }
                elseif ($line -match "^DONE=(.*)$") { $done = $Matches[1].Trim() }
                elseif ($line -match "^ERROR=(.*)$") { $err = $Matches[1].Trim() }
            }

            if ($prog -ge 0 -and $prog -le 100) {
                $progBar.Value = $prog
            }
            if ($status) {
                $lblStatus.Text = $status
            }

            if ($err.Length -gt 0) {
                $timer.Stop()
                Set-StepVisual $step $false $true
                $lblStatus.Text = "Failed: $err"
                $lblStatus.ForeColor = $RedErr
                $btnInstall.Enabled = $true
                $btnInstall.Text = "Retry"
                return
            }

            if ($done -eq "1") {
                $timer.Stop()
                Set-StepVisual 5 $true $false
                $progBar.Value = 100
                $lblStatus.Text = "Z-Tweaks installation complete! Ready to launch."
                $lblStatus.ForeColor = $GreenOk
                $btnInstall.Text = "Installed"
                $btnInstall.Enabled = $false
                $btnInstall.Location = New-Object System.Drawing.Point(510, 604)
                $btnInstall.Size = New-Object System.Drawing.Size(70, 32)
                $btnLaunch.Location = New-Object System.Drawing.Point(338, 604)
                $btnLaunch.Visible = $true
                return
            }

            Set-StepVisual $step $false $false
        } catch {}
    } elseif ($script:workerProc -and $script:workerProc.HasExited -and $script:workerProc.ExitCode -ne 0) {
        $timer.Stop()
        $lblStatus.Text = "Installer background process exited with code $($script:workerProc.ExitCode)."
        $lblStatus.ForeColor = $RedErr
        $btnInstall.Enabled = $true
        $btnInstall.Text = "Retry"
    }
})

$btnCopyLog.Add_Click({
    if ($txtLog.Text) {
        [System.Windows.Forms.Clipboard]::SetText($txtLog.Text)
        $btnCopyLog.Text = "Copied!"
    }
})

$btnInstall.Add_Click({
    $btnInstall.Enabled = $false
    $btnInstall.Text = "Installing..."
    $btnCopyLog.Text = "Copy Log"
    $btnLaunch.Visible = $false
    $lblStatus.ForeColor = $TextPrimary
    $lblStatus.Text = "Initializing Z-Tweaks installation..."
    $progBar.Value = 5
    $txtLog.Text = "Starting Z-Tweaks installer engine...`r`n"
    Set-StepVisual 1 $false $false

    if (Test-Path $StateFile) { Remove-Item $StateFile -Force -ErrorAction SilentlyContinue }
    if (Test-Path $LogFile) { Remove-Item $LogFile -Force -ErrorAction SilentlyContinue }

    $optPy  = if ($chkPython.Checked) { 1 } else { 0 }
    $optAdb = if ($chkAdb.Checked) { 1 } else { 0 }
    $optSc  = if ($chkShortcuts.Checked) { 1 } else { 0 }
    $optExe = if ($chkExe.Checked) { 1 } else { 0 }

    $coreScript = Join-Path $BaseDir "installer_core.ps1"
    $argStr = "-NoProfile -ExecutionPolicy Bypass -File `"$coreScript`" -SourceDir `"$AppFilesDir`" -InstallDir `"$InstallDir`" -StateFile `"$StateFile`" -LogFile `"$LogFile`" -InstallPython $optPy -InstallAdb $optAdb -CreateShortcuts $optSc -BuildExe $optExe"

    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = "powershell.exe"
        $psi.Arguments = $argStr
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $script:workerProc = [System.Diagnostics.Process]::Start($psi)
        $timer.Start()
    } catch {
        $lblStatus.Text = "Failed to start installer: $($_.Exception.Message)"
        $lblStatus.ForeColor = $RedErr
        $btnInstall.Enabled = $true
        $btnInstall.Text = "Retry"
    }
})

$btnLaunch.Add_Click({
    $launcher = Join-Path $InstallDir "Launch_Z-Tweaks.bat"
    if (Test-Path $launcher) {
        Start-Process -FilePath $launcher
        $form.Close()
    } else {
        [System.Windows.Forms.MessageBox]::Show("Launcher not found at: $launcher", "Z-Tweaks", "OK", "Warning")
    }
})

$btnClose.Add_Click({
    $timer.Stop()
    $form.Close()
})

[void]$form.ShowDialog()
