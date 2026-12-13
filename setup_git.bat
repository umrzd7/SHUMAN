@echo off
chcp 65001 >nul
cd /d "%~dp0"
if not exist ".github\workflows" mkdir ".github\workflows"
copy /Y "setup\build.yml" ".github\workflows\build.yml" >nul
if not exist ".vscode" mkdir ".vscode"
copy /Y "setup\vscode\*.json" ".vscode\" >nul
set REMOTE=https://github.com/umrzd7/SHUMAN.git

where git >nul 2>nul || ( echo Git not found. Install from https://git-scm.com & pause & exit /b 1 )

if not exist ".git" git init -b main
git add -A
git commit -m "SHUMAN: update"

git remote get-url origin >nul 2>nul || git remote add origin %REMOTE%
git branch -M main
echo [SHUMAN] Getting latest changes from GitHub ...
git pull --rebase origin main
if errorlevel 1 (
  echo.
  echo Pull failed ^(conflict^). Fix it or ask for help, then run this file again.
  pause
  exit /b 1
)
echo [SHUMAN] Pushing to %REMOTE% ...
git push -u origin main
if errorlevel 1 (
  echo.
  echo Push failed. If a GitHub sign-in window opened, sign in and run this file again.
  pause
  exit /b 1
)

echo.
echo ==========================================================
echo  Done! https://github.com/umrzd7/SHUMAN/actions  (~10-20 min)
echo  Downloads: https://github.com/umrzd7/SHUMAN/releases
echo  Website:   https://umrzd7.github.io/SHUMAN/
echo ==========================================================
start https://github.com/umrzd7/SHUMAN/actions
pause
