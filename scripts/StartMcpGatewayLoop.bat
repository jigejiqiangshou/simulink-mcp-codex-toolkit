@echo off
chcp 65001 >nul
setlocal EnableExtensions

if not exist "%~dp0config.bat" (
    echo Missing config.bat.
    echo Run scripts\ConfigureMatlabMcp.bat to detect MATLAB, Node, and MCP tool paths.
    pause
    exit /b 1
)

call "%~dp0config.bat"

if "%MCP_SERVER%"=="" (
    echo MCP_SERVER is not set in config.bat.
    pause
    exit /b 1
)
if "%MCP_TOOLS%"=="" (
    echo MCP_TOOLS is not set in config.bat.
    pause
    exit /b 1
)
if "%MCP_PORT%"=="" set "MCP_PORT=8000"
set "FIXED_SUPERGATEWAY=%~dp0..\supergateway_fixed"

if not exist "%FIXED_SUPERGATEWAY%\node_modules\@modelcontextprotocol\sdk" (
    echo Installing fixed local supergateway dependencies...
    pushd "%FIXED_SUPERGATEWAY%"
    call npm install --omit=dev --ignore-scripts
    if errorlevel 1 (
        echo Failed to install fixed local supergateway dependencies.
        if exist node_modules rmdir /s /q node_modules
        popd
        pause
        exit /b 1
    )
    popd
)

:gateway_loop
echo [%date% %time%] Starting MATLAB MCP SSE gateway on port %MCP_PORT%...
node "%FIXED_SUPERGATEWAY%\dist\index.js" --stdio "\"%MCP_SERVER%\" --matlab-session-mode=existing --extension-file=\"%MCP_TOOLS%\"" --port %MCP_PORT% --host 0.0.0.0
echo.
echo [%date% %time%] Gateway exited with code %errorlevel%.
echo Restarting in 3 seconds. Close this window to stop the gateway loop.
timeout /t 3 >nul
goto gateway_loop
