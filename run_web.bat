@echo off
chcp 65001 >nul
cd /d "%~dp0"
if not exist ".venv\Scripts\python.exe" call run.bat
echo [SHUMAN] Web: http://localhost:8550
".venv\Scripts\flet.exe" run --web --port 8550 src\main.py
