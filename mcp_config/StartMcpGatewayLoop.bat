@echo off
chcp 65001 >nul
setlocal EnableExtensions

set "MCP_SERVER=C:\Users\Zhaoji\.matlab\agentic-toolkits\bin\matlab-mcp-core-server.exe"
set "MCP_TOOLS=C:\Users\Zhaoji\.matlab\agentic-toolkits\simulink\tools\tools.json"
set "MCP_PORT=8000"
set "FIXED_SUPERGATEWAY=%~dp0supergateway_fixed"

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
