@echo off
chcp 65001 >nul
cd /d "%~dp0"
title SHUMAN 3 - nasbi Flutter
echo ==========================================================
echo  SHUMAN 3 (Flutter) - nasbi hama chiz dar kompyuter
echo  Git, VS Code, Android Studio, Flutter SDK, vasla-ho
echo ==========================================================
echo.

where winget >nul 2>nul || ( echo winget nest. Windows-ro nav kuned yo "App Installer"-ro az Microsoft Store guzored. & pause & exit /b 1 )

echo [1/7] Git ...
where git >nul 2>nul || winget install -e --id Git.Git --accept-source-agreements --accept-package-agreements
echo [2/7] VS Code ...
where code >nul 2>nul || winget install -e --id Microsoft.VisualStudioCode --accept-source-agreements --accept-package-agreements
echo [3/7] Android Studio (Android SDK) ...
if not exist "%LOCALAPPDATA%\Android\Sdk" winget install -e --id Google.AndroidStudio --accept-source-agreements --accept-package-agreements

set "PATH=%PATH%;C:\Program Files\Git\cmd;%LOCALAPPDATA%\Programs\Microsoft VS Code\bin"

echo [4/7] Flutter SDK -^> C:\flutter ...
if not exist "C:\flutter\bin\flutter.bat" git clone https://github.com/flutter/flutter.git -b stable --depth 1 C:\flutter
powershell -NoProfile -Command "$p=[Environment]::GetEnvironmentVariable('Path','User'); if(-not $p){$p=''}; if($p -notlike '*C:\flutter\bin*'){[Environment]::SetEnvironmentVariable('Path',($p.TrimEnd(';')+';C:\flutter\bin'),'User')}"
set "PATH=%PATH%;C:\flutter\bin"
call flutter config --no-analytics >nul
call flutter --version

echo [5/7] Vaslai Flutter dar VS Code ...
call code --install-extension Dart-Code.flutter --force

echo [6/7] Loihai SHUMAN 3 ...
cd flutter_app
call flutter create --org tj.shuman --project-name shuman --platforms android,windows .
where python >nul 2>nul && python ..\tools\flutter_platform.py .
call flutter pub get
call dart run flutter_launcher_icons
call dart run flutter_native_splash:create

echo [7/7] Sanjish ...
if not exist "%LOCALAPPDATA%\Android\Sdk" (
  echo.
  echo  !!! Android Studio-ro yak bor kushoed: "Next - Next - Finish" (Android SDK zerkashi meshavad^),
  echo      bad hamin failro boz du bor pakhsh kuned.
  start "" "%ProgramFiles%\Android\Android Studio\bin\studio64.exe"
  pause
  exit /b 0
)
(for /l %%i in (1,1,30) do @echo y) | flutter doctor --android-licenses >nul 2>nul
call flutter doctor

echo.
echo ==========================================================
echo  Tayyor! VS Code kushoda meshavad (papkai flutter_app).
echo  Telefon: Settings - About - 7 bor "Build number" - Developer
echo  options - USB debugging ON, bo USB vasl kuned, bad F5.
echo ==========================================================
start "" code .
pause
