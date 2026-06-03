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

if "%MATLAB_EXE%"=="" (
    echo MATLAB_EXE is not set in config.bat.
    pause
    exit /b 1
)
if "%MCP_PORT%"=="" set "MCP_PORT=8000"
set "MATLAB_PID_FILE=%TEMP%\matlab_mcp_session.pid"

echo === MATLAB MCP environment startup ===

echo [1/3] Adding temporary firewall rule for port %MCP_PORT%...
netsh advfirewall firewall add rule name="MATLAB_MCP_TEMP" dir=in action=allow protocol=TCP localport=%MCP_PORT% >nul 2>&1
if %errorlevel% neq 0 (
    echo [WARN] Failed to add firewall rule. Run this file as Administrator.
    pause
    exit /b 1
)
where nvm >nul 2>&1
if %errorlevel% equ 0 (
    nvm use 24 >nul 2>&1
)

echo [2/3] Starting MATLAB...
powershell -NoProfile -ExecutionPolicy Bypass -Command "$p = Start-Process -FilePath '%MATLAB_EXE%' -ArgumentList '-nosplash','-r','shareMATLABSession' -PassThru; Set-Content -LiteralPath '%MATLAB_PID_FILE%' -Value $p.Id"

echo Waiting 60 seconds for MATLAB session registration...
for /L %%S in (60,-1,1) do (
    <nul set /p "=Waiting %%S seconds for MATLAB session registration. Press Y to continue now... "
    choice /C YN /N /T 1 /D N >nul
    echo.
    if errorlevel 1 if not errorlevel 2 goto wait_done
)
:wait_done

echo [3/3] Starting SSE gateway window...
call :restart_gateway

echo.
echo ===================================================
echo Environment is ready. The gateway is running.
echo.
echo Commands in this window:
echo   R or restart  - restart MCP gateway layer only; keep MATLAB session
echo   Q or quit     - clean up gateway, firewall rule, MATLAB, and exit
echo ===================================================

:command_loop
echo.
set "MCP_CMD="
set /p "MCP_CMD=Enter command [R=restart MCP gateway layer, Q=quit]: "
if "%MCP_CMD%"=="" goto help_command
if /I "%MCP_CMD%"=="R" goto restart_command
if /I "%MCP_CMD%"=="RESTART" goto restart_command
if /I "%MCP_CMD%"=="Q" goto cleanup
if /I "%MCP_CMD%"=="QUIT" goto cleanup
echo Unknown command. Use R/restart or Q/quit.
goto command_loop

:help_command
echo Commands: R/restart restarts the MCP gateway layer only. Q/quit cleans up and exits.
goto command_loop

:restart_command
call :restart_gateway
goto command_loop

:restart_gateway
echo.
echo Restarting MCP SSE gateway and MCP server child processes. MATLAB session will be kept.
echo Closing gateway window and child processes...
taskkill /FI "WINDOWTITLE eq MATLAB MCP Gateway*" /T /F >nul 2>&1

echo Closing stuck supergateway and MATLAB MCP server child processes...
powershell -NoProfile -ExecutionPolicy Bypass -Command "Get-CimInstance Win32_Process | Where-Object { ($_.Name -in @('node.exe','npx.cmd','cmd.exe') -and $_.CommandLine -match 'supergateway|StartMcpGatewayLoop') -or ($_.Name -eq 'matlab-mcp-core-server.exe') } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }" >nul 2>&1

echo Closing any process listening on port %MCP_PORT%...
for /f "tokens=5" %%P in ('netstat -ano ^| findstr /R /C:":%MCP_PORT% .*LISTENING"') do (
    taskkill /PID %%P /T /F >nul 2>&1
)

echo Waiting for port cleanup...
timeout /t 3 >nul

echo Starting SSE gateway window...
start "MATLAB MCP Gateway" cmd /k "%~dp0StartMcpGatewayLoop.bat"
echo Gateway restart requested. Wait for the gateway window to show "Listening on port %MCP_PORT%".
exit /b 0

:cleanup

echo Removing temporary firewall rule...
netsh advfirewall firewall delete rule name="MATLAB_MCP_TEMP" >nul 2>&1

echo Closing gateway window and child processes...
taskkill /FI "WINDOWTITLE eq MATLAB MCP Gateway*" /T /F >nul 2>&1

echo Closing any process listening on port %MCP_PORT%...
for /f "tokens=5" %%P in ('netstat -ano ^| findstr /R /C:":%MCP_PORT% .*LISTENING"') do (
    taskkill /PID %%P /T /F >nul 2>&1
)

echo Closing MATLAB process started by this script...
powershell -NoProfile -ExecutionPolicy Bypass -Command "$pidFile = '%MATLAB_PID_FILE%'; if (Test-Path -LiteralPath $pidFile) { $pidText = Get-Content -LiteralPath $pidFile -ErrorAction SilentlyContinue; if ($pidText) { Stop-Process -Id ([int]$pidText) -Force -ErrorAction SilentlyContinue } }; Get-CimInstance Win32_Process -Filter 'name=''MATLAB.exe''' | Where-Object { $_.CommandLine -like '*shareMATLABSession*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }; Remove-Item -LiteralPath $pidFile -Force -ErrorAction SilentlyContinue" >nul 2>&1

echo Cleanup complete.
timeout /t 3 >nul
endlocal
