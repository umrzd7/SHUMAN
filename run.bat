@echo off
chcp 65001 >nul
cd /d "%~dp0"
if not exist ".github\workflows" mkdir ".github\workflows"
copy /Y "setup\build.yml" ".github\workflows\build.yml" >nul
if not exist ".vscode" mkdir ".vscode"
copy /Y "setup\vscode\*.json" ".vscode\" >nul
if not exist ".venv\Scripts\python.exe" (
  echo [SHUMAN] Creating virtual environment...
  py -m venv .venv 2>nul || python -m venv .venv
  if errorlevel 1 ( echo Python not found. Install Python 3.10+ from python.org & pause & exit /b 1 )
  ".venv\Scripts\python.exe" -m pip install --upgrade pip
  ".venv\Scripts\python.exe" -m pip install -r requirements.txt
)
echo [SHUMAN] Starting app...
".venv\Scripts\flet.exe" run src\main.py
