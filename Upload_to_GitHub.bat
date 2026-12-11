@echo off
setlocal enabledelayedexpansion
cd /d "%~dp0"

echo ========================================================
echo   Z-Tweaks - Push Repository to GitHub (ztweaks)
echo ========================================================
echo.

where git >nul 2>nul
if %errorlevel% neq 0 (
    echo [!] Git is not installed on this PC.
    echo     Attempting to install Git via winget...
    winget install --id Git.Git -e --source winget --accept-package-agreements --accept-source-agreements
    set "PATH=%PATH%;C:\Program Files\Git\cmd"
    where git >nul 2>nul
    if !errorlevel! neq 0 (
        echo [ERROR] Could not find git.exe. Install Git from https://git-scm.com/download/win and re-run this script.
        pause
        exit /b 1
    )
)

set /p GH_USER="Enter your GitHub username (e.g. ztweaks or your handle): "
if "%GH_USER%"=="" (
    echo [ERROR] GitHub username cannot be empty.
    pause
    exit /b 1
)

set /p GH_REPO="Enter repository name [default: ztweaks]: "
if "%GH_REPO%"=="" set "GH_REPO=ztweaks"

set "REPO_URL=https://github.com/%GH_USER%/%GH_REPO%.git"
echo.
echo Target GitHub repository: %REPO_URL%
echo (Make sure you created an empty repo named '%GH_REPO%' on github.com first!)
echo.

if not exist ".git" (
    git init -b main
)

git config user.name >nul 2>nul
if %errorlevel% neq 0 (
    git config user.name "%GH_USER%"
)

git config user.email >nul 2>nul
if %errorlevel% neq 0 (
    git config user.email "%GH_USER%@users.noreply.github.com"
)

git add .
git commit -m "Initial release: Z-Tweaks v2.0 (OxygenOS Transition Player & ADB Optimizer)"

git remote remove origin >nul 2>nul
git remote add origin "%REPO_URL%"
git branch -M main

echo.
echo Pushing to %REPO_URL% (a browser sign-in window may open)...
git push -u origin main

if %errorlevel% equ 0 (
    echo.
    echo [OK] Successfully uploaded Z-Tweaks to https://github.com/%GH_USER%/%GH_REPO%
) else (
    echo.
    echo [!] Push failed. Verify that:
    echo     1. The repository '%GH_REPO%' exists on https://github.com/new
    echo     2. You signed in when prompted by Git Credential Manager
)
pause
