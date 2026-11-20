@echo off
setlocal
if not exist "%~dp0.venv\Scripts\pythonw.exe" (
    echo Set up the desktop Studio using the instructions in desktop-studio\README.md.
    pause
    exit /b 1
)
start "" "%~dp0.venv\Scripts\pythonw.exe" "%~dp0studio.py"
