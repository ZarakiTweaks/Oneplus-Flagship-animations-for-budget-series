param(
    [string]$SourceDir = "",
    [string]$InstallDir = "$env:LOCALAPPDATA\Z-Tweaks",
    [string]$StateFile = "$env:TEMP\ztweaks_install_state.txt",
    [string]$LogFile = "$env:TEMP\ztweaks_install.log",
    [int]$InstallPython = 1,
    [int]$InstallAdb = 1,
    [int]$CreateShortcuts = 1,
    [int]$BuildExe = 0,
    [switch]$ConsoleMode
)

$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$script:CurrentStep = 1

if (-not $SourceDir) {
    $SourceDir = Join-Path $PSScriptRoot "app_files"
}

function Write-Log([string]$Msg) {
    $line = "[{0}] {1}" -f (Get-Date -Format "HH:mm:ss"), $Msg
    Add-Content -Path $LogFile -Value $line -Encoding UTF8
    if ($ConsoleMode) {
        Write-Host $line
    }
}

function Update-State([int]$Progress, [int]$Step, [string]$Status, [int]$Done = 0, [string]$Err = "") {
    $script:CurrentStep = $Step
    $content = @(
        "PROGRESS=$Progress"
        "STEP=$Step"
        "STATUS=$Status"
        "DONE=$Done"
        "ERROR=$Err"
    ) -join "`r`n"
    Set-Content -Path $StateFile -Value $content -Encoding UTF8
    if ($ConsoleMode -and $Status) {
        Write-Host ">>> ($Progress%) $Status"
    }
}

function Download-FileReliable([string]$Url, [string]$OutFile) {
    if (Test-Path $OutFile) {
        Remove-Item $OutFile -Force -ErrorAction SilentlyContinue
    }

    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $lastErr = ""

    try {
        # Method 1: Windows built-in curl.exe with -sS (silent progress so stderr never triggers PowerShell errors)
        $curlCmd = Get-Command "curl.exe" -ErrorAction SilentlyContinue
        if ($curlCmd) {
            Write-Log "Downloading via curl: $Url"
            $curlProc = Start-Process -FilePath $curlCmd.Source -ArgumentList @(
                "-sS", "-f", "-L",
                "--retry", "3",
                "--retry-delay", "2",
                "--connect-timeout", "25",
                "-A", "Z-Tweaks-Installer/1.0",
                "-o", "`"$OutFile`"",
                "`"$Url`""
            ) -Wait -PassThru -NoNewWindow

            if ($curlProc.ExitCode -eq 0 -and (Test-Path $OutFile) -and ((Get-Item $OutFile).Length -gt 10240)) {
                return
            }
            $lastErr = "curl exited with code $($curlProc.ExitCode)"
            Write-Log "$lastErr, trying BITS transfer fallback..."
        }

        # Method 2: Windows Background Intelligent Transfer Service (BITS)
        try {
            Start-BitsTransfer -Source $Url -Destination $OutFile -ErrorAction Stop
            if ((Test-Path $OutFile) -and ((Get-Item $OutFile).Length -gt 10240)) {
                return
            }
        } catch {
            $lastErr = $_.Exception.Message
            Write-Log "BITS fallback note: $lastErr"
        }

        # Method 3: .NET WebClient / Invoke-WebRequest
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            $wc = New-Object System.Net.WebClient
            $wc.Headers.Add("User-Agent", "Z-Tweaks-Installer/1.0")
            $wc.DownloadFile($Url, $OutFile)
            if ((Test-Path $OutFile) -and ((Get-Item $OutFile).Length -gt 10240)) {
                return
            }
        } catch {
            $lastErr = $_.Exception.Message
        }

        throw "Unable to download $Url ($lastErr). Check your internet connection or firewall/DNS."
    } finally {
        $ErrorActionPreference = $prevEap
    }
}

function Refresh-EnvPath {
    $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
    $machPath = [Environment]::GetEnvironmentVariable("Path", "Machine")
    $env:Path = "$userPath;$machPath"
}

function Find-WorkingPython {
    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        $candidates = @()

        $searchPatterns = @(
            "$env:LOCALAPPDATA\Programs\Python\Python3*\python.exe",
            "$env:ProgramFiles\Python3*\python.exe",
            "${env:ProgramFiles(x86)}\Python3*\python.exe"
        )
        foreach ($pat in $searchPatterns) {
            $found = Get-Item $pat -ErrorAction SilentlyContinue | Sort-Object FullName -Descending
            foreach ($item in $found) {
                $candidates += $item.FullName
            }
        }

        $pyLauncher = Get-Command "py.exe" -ErrorAction SilentlyContinue
        if ($pyLauncher) {
            $pyOut = & $pyLauncher.Source -3 -c "import tkinter, sys; print(sys.executable)" 2>$null
            if ($LASTEXITCODE -eq 0 -and $pyOut -and (Test-Path $pyOut.Trim())) {
                return $pyOut.Trim()
            }
        }

        foreach ($cmdName in @("python", "python3")) {
            $cmd = Get-Command $cmdName -ErrorAction SilentlyContinue
            if ($cmd -and $cmd.Source -and ($cmd.Source -notlike "*\WindowsApps\*")) {
                $candidates += $cmd.Source
            }
        }

        foreach ($exe in ($candidates | Select-Object -Unique)) {
            if (Test-Path $exe) {
                $out = & $exe -c "import tkinter, sys; print(sys.executable)" 2>$null
                if ($LASTEXITCODE -eq 0 -and $out) {
                    return $out.Trim()
                }
            }
        }
        return $null
    } finally {
        $ErrorActionPreference = $prevEap
    }
}

function Stop-LockingProcesses([string]$TargetInstallDir) {
    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        $localAdb = Join-Path $TargetInstallDir "platform-tools\adb.exe"
        if (Test-Path $localAdb) {
            Write-Log "Stopping running ADB daemon to release file locks..."
            & $localAdb kill-server 2>$null | Out-Null
        }
        Get-Process -Name "adb" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
        Get-Process -Name "Z-Tweaks" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
        Get-CimInstance Win32_Process -Filter "Name='python.exe' OR Name='pythonw.exe'" -ErrorAction SilentlyContinue | ForEach-Object {
            if ($_.CommandLine -and ($_.CommandLine -like "*Z-Tweaks*main.py*")) {
                Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
            }
        }
        Start-Sleep -Milliseconds 600
    } finally {
        $ErrorActionPreference = $prevEap
    }
}

function Find-ExistingPlatformTools {
    $adbCandidates = @(
        (Join-Path $InstallDir "platform-tools\adb.exe"),
        "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe",
        "C:\platform-tools\adb.exe",
        "C:\adb\adb.exe"
    )
    $adbInPath = Get-Command "adb.exe" -ErrorAction SilentlyContinue
    if ($adbInPath -and $adbInPath.Source) {
        $adbCandidates = @($adbInPath.Source) + $adbCandidates
    }
    foreach ($adbFile in $adbCandidates) {
        if ($adbFile -and (Test-Path $adbFile)) {
            return (Split-Path -Parent $adbFile)
        }
    }
    return $null
}

try {
    # Step 1: Copy Z-Tweaks files, icons & payloads
    Update-State -Progress 10 -Step 1 -Status "Copying Z-Tweaks application, icons, and payload files..."
    if (-not (Test-Path $SourceDir)) {
        throw "Source folder '$SourceDir' not found. Please extract the entire ZIP file before running Setup_Z-Tweaks.bat."
    }

    Write-Log "Target installation directory: $InstallDir"
    if (-not (Test-Path $InstallDir)) {
        New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null
    }

    $requiredFiles = @(
        "main.py",
        "tp.sh",
        "tp-start.sh",
        "Transition Player.apk",
        "z_tweaks.ico",
        "z_tweaks.png",
        "z_tweaks_header.png"
    )
    foreach ($file in $requiredFiles) {
        $src = Join-Path $SourceDir $file
        if (-not (Test-Path $src)) {
            throw "Missing required source file: $file (extract all files from the ZIP first)"
        }
        Copy-Item -Path $src -Destination (Join-Path $InstallDir $file) -Force
        Write-Log "Copied $file"
    }

    $srcPresets = Join-Path $SourceDir "presets"
    $dstPresets = Join-Path $InstallDir "presets"
    if (Test-Path $srcPresets) {
        if (-not (Test-Path $dstPresets)) {
            New-Item -ItemType Directory -Path $dstPresets -Force | Out-Null
        }
        foreach ($presetFile in @("Balanced.sh", "Qualcom_only.sh", "Lite_ps.sh", "Vulkan.sh", "Compile.sh")) {
            $pSrc = Join-Path $srcPresets $presetFile
            if (Test-Path $pSrc) {
                Copy-Item -Path $pSrc -Destination (Join-Path $dstPresets $presetFile) -Force
                Write-Log "Copied preset $presetFile"
            }
        }
    }

    # Step 2: Check / Install Python 3 + Tkinter
    Update-State -Progress 25 -Step 2 -Status "Checking Python 3 and Tkinter runtime..."
    $pythonExe = Find-WorkingPython

    if ($pythonExe) {
        $prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
        $pyVer = (& $pythonExe --version 2>&1) -join " "
        $ErrorActionPreference = $prevEap
        Write-Log "Found existing Python with Tkinter: $pyVer ($pythonExe)"
    } else {
        if ($InstallPython -ne 1) {
            throw "Python 3 with Tkinter is not installed and automatic Python installation was unchecked."
        }

        Update-State -Progress 32 -Step 2 -Status "Downloading official Python 3.12 installer..."
        $is64 = [Environment]::Is64BitOperatingSystem
        $pyInstallerName = if ($is64) { "python-3.12.8-amd64.exe" } else { "python-3.12.8.exe" }
        $pyUrl = "https://www.python.org/ftp/python/3.12.8/$pyInstallerName"
        $pySetupPath = Join-Path $env:TEMP $pyInstallerName

        Download-FileReliable -Url $pyUrl -OutFile $pySetupPath

        Update-State -Progress 45 -Step 2 -Status "Installing Python 3.12 + Tkinter (please wait ~25s)..."
        Write-Log "Running Python 3.12 installation (/passive InstallAllUsers=0 PrependPath=1 Include_tcltk=1)..."
        $proc = Start-Process -FilePath $pySetupPath -ArgumentList @(
            "/passive",
            "InstallAllUsers=0",
            "PrependPath=1",
            "Include_pip=1",
            "Include_tcltk=1",
            "Include_test=0"
        ) -Wait -PassThru

        if (Test-Path $pySetupPath) {
            Remove-Item $pySetupPath -Force -ErrorAction SilentlyContinue
        }

        if ($proc.ExitCode -notin @(0, 1638, 3010)) {
            throw "Python installer exited with code $($proc.ExitCode)."
        }

        Refresh-EnvPath
        $pythonExe = Find-WorkingPython
        if (-not $pythonExe) {
            throw "Python installation finished (code $($proc.ExitCode)), but python.exe with Tkinter was not detected."
        }
        $prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
        $pyVer = (& $pythonExe --version 2>&1) -join " "
        $ErrorActionPreference = $prevEap
        Write-Log "Successfully configured $pyVer at $pythonExe"
    }

    $pythonDir = Split-Path -Parent $pythonExe
    $pythonwExe = Join-Path $pythonDir "pythonw.exe"
    if (-not (Test-Path $pythonwExe)) {
        $pythonwExe = $pythonExe
    }

    # Step 3: Verify, Reuse, or Download & Extract Google Android Platform Tools (ADB)
    if ($InstallAdb -eq 1) {
        Stop-LockingProcesses -TargetInstallDir $InstallDir
        $targetPtDir = Join-Path $InstallDir "platform-tools"
        $targetAdbExe = Join-Path $targetPtDir "adb.exe"

        if ((Test-Path $targetAdbExe) -and ((Get-Item $targetAdbExe).Length -gt 1000000)) {
            Update-State -Progress 74 -Step 3 -Status "Verified existing Android Platform Tools (ADB)..."
            Write-Log "Android Platform Tools already installed at $targetAdbExe (skipped overwrite)."
        } else {
            $existingPtDir = Find-ExistingPlatformTools
            if ($existingPtDir -and ($existingPtDir -ne $targetPtDir) -and (Test-Path (Join-Path $existingPtDir "adb.exe"))) {
                Update-State -Progress 68 -Step 3 -Status "Copying existing Android Platform Tools (ADB)..."
                if (Test-Path $targetPtDir) {
                    Get-ChildItem -Path $targetPtDir -Recurse -Force -ErrorAction SilentlyContinue | ForEach-Object { $_.Attributes = "Normal" }
                    Remove-Item $targetPtDir -Recurse -Force -ErrorAction SilentlyContinue
                }
                Copy-Item -Path $existingPtDir -Destination $targetPtDir -Recurse -Force
                Write-Log "Copied existing ADB tools from $existingPtDir to $targetPtDir"
            } else {
                Update-State -Progress 60 -Step 3 -Status "Downloading Google Android Platform Tools (ADB)..."
                $adbZip = Join-Path $env:TEMP "platform-tools-latest-windows.zip"
                $adbStage = Join-Path $env:TEMP "ztweaks_pt_stage"
                $adbUrl = "https://dl.google.com/android/repository/platform-tools-latest-windows.zip"

                Download-FileReliable -Url $adbUrl -OutFile $adbZip

                Update-State -Progress 74 -Step 3 -Status "Extracting Android Platform Tools (ADB)..."
                Stop-LockingProcesses -TargetInstallDir $InstallDir
                if (Test-Path $adbStage) {
                    Remove-Item $adbStage -Recurse -Force -ErrorAction SilentlyContinue
                }
                Expand-Archive -Path $adbZip -DestinationPath $adbStage -Force
                Remove-Item $adbZip -Force -ErrorAction SilentlyContinue

                if (Test-Path $targetPtDir) {
                    Get-ChildItem -Path $targetPtDir -Recurse -Force -ErrorAction SilentlyContinue | ForEach-Object { $_.Attributes = "Normal" }
                    Remove-Item $targetPtDir -Recurse -Force -ErrorAction SilentlyContinue
                }
                if (-not (Test-Path $targetPtDir)) {
                    New-Item -ItemType Directory -Path $targetPtDir -Force | Out-Null
                }

                $stagedPt = Join-Path $adbStage "platform-tools"
                Get-ChildItem -Path $stagedPt -Force | ForEach-Object {
                    $destItem = Join-Path $targetPtDir $_.Name
                    try {
                        Copy-Item -Path $_.FullName -Destination $destItem -Recurse -Force -ErrorAction Stop
                    } catch {
                        if (($_.Name -ieq "adb.exe") -and (Test-Path $destItem)) {
                            Write-Log "Kept existing locked adb.exe in $targetPtDir"
                        } else {
                            throw
                        }
                    }
                }
                Remove-Item $adbStage -Recurse -Force -ErrorAction SilentlyContinue
                Write-Log "ADB ready at $targetAdbExe"
            }
        }
    } else {
        Write-Log "Skipped ADB download per user selection."
    }

    # Step 4: Configure Runtime Dependencies & Optional Standalone EXE Build
    Update-State -Progress 82 -Step 4 -Status "Verifying Python dependencies & creating Z-Tweaks launchers..."
    Write-Log "Verifying pip and standard GUI dependencies..."
    $prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
    & $pythonExe -m pip --version 2>&1 | Out-Null
    $ErrorActionPreference = $prevEap

    $builtExePath = Join-Path $InstallDir "Z-Tweaks.exe"
    $icoPath = Join-Path $InstallDir "z_tweaks.ico"

    if ($BuildExe -eq 1) {
        Update-State -Progress 86 -Step 4 -Status "Installing PyInstaller & compiling standalone Z-Tweaks.exe..."
        Write-Log "Installing PyInstaller via pip..."
        $prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
        & $pythonExe -m pip install --upgrade pyinstaller 2>&1 | ForEach-Object { Write-Log "$_" }
        $ErrorActionPreference = $prevEap

        Push-Location $InstallDir
        try {
            $addDataArgs = @(
                "--noconsole",
                "--onefile",
                "--clean",
                "--name", "Z-Tweaks",
                "--icon", "z_tweaks.ico",
                "--add-data", "tp.sh;.",
                "--add-data", "tp-start.sh;.",
                "--add-data", "Transition Player.apk;.",
                "--add-data", "z_tweaks.ico;.",
                "--add-data", "z_tweaks.png;.",
                "--add-data", "z_tweaks_header.png;."
            )
            if (Test-Path (Join-Path $InstallDir "presets")) {
                $addDataArgs += @("--add-data", "presets;presets")
            }
            if (Test-Path (Join-Path $InstallDir "platform-tools")) {
                $addDataArgs += @("--add-data", "platform-tools;platform-tools")
            }
            $addDataArgs += "main.py"

            Write-Log "Compiling standalone Z-Tweaks.exe with PyInstaller..."
            $prevEap = $ErrorActionPreference; $ErrorActionPreference = "Continue"
            & $pythonExe -m PyInstaller @addDataArgs 2>&1 | ForEach-Object { Write-Log "$_" }
            $ErrorActionPreference = $prevEap

            $distExe = Join-Path $InstallDir "dist\Z-Tweaks.exe"
            if (Test-Path $distExe) {
                Move-Item -Path $distExe -Destination $builtExePath -Force
                Remove-Item (Join-Path $InstallDir "build") -Recurse -Force -ErrorAction SilentlyContinue
                Remove-Item (Join-Path $InstallDir "dist") -Recurse -Force -ErrorAction SilentlyContinue
                Remove-Item (Join-Path $InstallDir "Z-Tweaks.spec") -Force -ErrorAction SilentlyContinue
                Write-Log "Standalone executable created: $builtExePath"
            }
        } finally {
            Pop-Location
        }
    }

    # Write Launch_Z-Tweaks.bat bound to the exact Python runtime
    $launchBat = Join-Path $InstallDir "Launch_Z-Tweaks.bat"
    if (Test-Path $builtExePath) {
        $launchContent = "@echo off`r`ncd /d `"%~dp0`"`r`nstart `"`" `"$builtExePath`"`r`n"
    } else {
        $launchContent = @"
@echo off
cd /d "%~dp0"
if exist "$pythonwExe" (
    start "" "$pythonwExe" "%~dp0main.py"
    exit /b 0
)
where pythonw >nul 2>nul
if %errorlevel%==0 (
    start "" pythonw "%~dp0main.py"
    exit /b 0
)
python "%~dp0main.py"
"@
    }
    Set-Content -Path $launchBat -Value $launchContent -Encoding ASCII

    # Write Uninstall_Z-Tweaks.bat
    $uninstallBat = Join-Path $InstallDir "Uninstall_Z-Tweaks.bat"
    $uninstallContent = @"
@echo off
echo Uninstalling Z-Tweaks...
del /f /q "%USERPROFILE%\Desktop\Z-Tweaks.lnk" >nul 2>nul
rmdir /s /q "%APPDATA%\Microsoft\Windows\Start Menu\Programs\Z-Tweaks" >nul 2>nul
cd /d "%TEMP%"
rmdir /s /q "$InstallDir"
echo Z-Tweaks uninstall complete.
pause
"@
    Set-Content -Path $uninstallBat -Value $uninstallContent -Encoding ASCII

    # Step 5: Create Desktop & Start Menu Shortcuts with Z-Tweaks Icon
    if ($CreateShortcuts -eq 1) {
        Update-State -Progress 95 -Step 5 -Status "Creating Desktop and Start Menu shortcuts..."
        $wsh = New-Object -ComObject WScript.Shell

        $targetExe = if (Test-Path $builtExePath) { $builtExePath } else { $pythonwExe }
        $targetArgs = if (Test-Path $builtExePath) { "" } else { "`"$InstallDir\main.py`"" }
        $iconLoc = if (Test-Path $icoPath) { "$icoPath,0" } elseif (Test-Path $builtExePath) { "$builtExePath,0" } else { "$pythonExe,0" }

        $desktopDir = [Environment]::GetFolderPath("Desktop")
        $deskLnk = $wsh.CreateShortcut((Join-Path $desktopDir "Z-Tweaks.lnk"))
        $deskLnk.TargetPath = $targetExe
        $deskLnk.Arguments = $targetArgs
        $deskLnk.WorkingDirectory = $InstallDir
        $deskLnk.IconLocation = $iconLoc
        $deskLnk.Description = "Z-Tweaks — OxygenOS Transition Player Setup & Optimizer"
        $deskLnk.Save()

        $startMenuDir = Join-Path ([Environment]::GetFolderPath("Programs")) "Z-Tweaks"
        if (-not (Test-Path $startMenuDir)) {
            New-Item -ItemType Directory -Path $startMenuDir -Force | Out-Null
        }

        $smLnk = $wsh.CreateShortcut((Join-Path $startMenuDir "Z-Tweaks.lnk"))
        $smLnk.TargetPath = $targetExe
        $smLnk.Arguments = $targetArgs
        $smLnk.WorkingDirectory = $InstallDir
        $smLnk.IconLocation = $iconLoc
        $smLnk.Description = "Z-Tweaks — OxygenOS Transition Player Setup & Optimizer"
        $smLnk.Save()

        $unLnk = $wsh.CreateShortcut((Join-Path $startMenuDir "Uninstall Z-Tweaks.lnk"))
        $unLnk.TargetPath = $uninstallBat
        $unLnk.WorkingDirectory = $InstallDir
        $unLnk.IconLocation = $iconLoc
        $unLnk.Save()

        Write-Log "Created Desktop and Start Menu shortcuts with Z-Tweaks icon."
    }

    Write-Log "Z-Tweaks installation completed successfully!"
    Update-State -Progress 100 -Step 5 -Status "Z-Tweaks installation complete!" -Done 1

    if ($ConsoleMode) {
        Write-Host ""
        Write-Host "Z-Tweaks Installation Complete! Launching app..."
        Start-Process -FilePath $launchBat
    }
} catch {
    $errMsg = $_.Exception.Message
    Write-Log "[ERROR] $errMsg"
    Update-State -Progress 0 -Step $script:CurrentStep -Status "Installation failed." -Done 0 -Err $errMsg
    if ($ConsoleMode) {
        Write-Error $errMsg
        pause
    }
    exit 1
}
