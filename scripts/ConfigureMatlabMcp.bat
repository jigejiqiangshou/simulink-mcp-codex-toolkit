@echo off
chcp 65001 >nul
setlocal EnableExtensions

set "SCRIPT_DIR=%~dp0"

powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%ConfigureMatlabMcp.ps1" %*
set "CONFIG_EXIT=%ERRORLEVEL%"

if %CONFIG_EXIT% neq 0 (
    echo.
    echo Configuration failed. Review the messages above and run this script again after fixing them.
) else (
    echo.
    echo Configuration completed. Next run scripts\StartMatlabMcp.bat.
)

echo.
pause
exit /b %CONFIG_EXIT%
