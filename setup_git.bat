@echo off
chcp 65001 >nul
cd /d "%~dp0"
if not exist ".github\workflows" mkdir ".github\workflows"
copy /Y "setup\build.yml" ".github\workflows\build.yml" >nul
if not exist ".vscode" mkdir ".vscode"
copy /Y "setup\vscode\*.json" ".vscode\" >nul
set REPO=SHUMAN

where git >nul 2>nul || ( echo Git not found. Install from https://git-scm.com & pause & exit /b 1 )

if not exist ".git" (
  git init -b main
)
git add -A
git commit -m "SHUMAN v1.0 - menswear shop app (Flet: Android, Windows, Web)"

git remote get-url origin >nul 2>nul
if not errorlevel 1 goto push

where gh >nul 2>nul
if not errorlevel 1 (
  echo [SHUMAN] Creating GitHub repository %REPO% ...
  gh repo create %REPO% --public --source . --remote origin --push
  if not errorlevel 1 goto done
)

echo.
echo GitHub CLI not found or not logged in.
echo 1. Open https://github.com/new and create a repository named %REPO% (Public, empty)
set /p GHUSER=2. Type your GitHub username and press Enter: 
git remote add origin https://github.com/%GHUSER%/%REPO%.git

:push
git branch -M main
git push -u origin main

:done
echo.
echo ==========================================================
echo  Done! On GitHub open: Actions  (build takes ~10-20 min)
echo  Then Releases: SHUMAN.apk and SHUMAN-windows.zip
echo  Web page: Settings - Pages - Source: GitHub Actions
echo ==========================================================
pause
