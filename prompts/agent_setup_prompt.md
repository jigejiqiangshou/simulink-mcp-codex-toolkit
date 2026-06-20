# Agent Setup Prompt

Use this prompt with an agent that can access this repository and the Windows
host running MATLAB.

```text
You are setting up MATLAB/Simulink MCP access for this repository.

Repository goal:
- Use the Windows host MATLAB Agentic Toolkit MCP server.
- Bridge the MATLAB MCP stdio server to an SSE endpoint.
- Connect from the sandbox with the Python MCP clients in clients/.

Read these files first:
- README.md
- skill/simulink-mcp-toolkit/SKILL.md
- scripts/ConfigureMatlabMcp.bat
- scripts/ConfigureMatlabMcp.ps1
- scripts/StartMatlabMcp.bat
- scripts/StartMcpGatewayLoop.bat
- clients/mcp_doctor.py
- clients/mcp_repl.py
- skill/matlab-mcp-connection/references/setup-and-verification.md
- skill/matlab-mcp-connection/references/troubleshooting.md

Fill these placeholders from the actual machine:
- <MATLAB_EXE>: full Windows path to matlab.exe.
- <MCP_SERVER>: full Windows path to matlab-mcp-core-server.exe.
- <MCP_TOOLS>: full Windows path to the Simulink tools.json file.
- <MCP_PORT>: TCP port for the SSE gateway, default 8000.
- <SANDBOX_NAME>: sandbox name if network policy commands are available.
- <YOUR_SIMULINK_PROJECT_DIR>: Windows path to the Simulink project directory.

Do the setup in two Windows-host phases:
1. Ask the user to run scripts\ConfigureMatlabMcp.bat on the Windows host.
   In PowerShell, use .\scripts\ConfigureMatlabMcp.bat.
2. Ask the user to report the configuration summary and any ERROR block.
3. Confirm the summary includes existing paths for MATLAB_EXE, MCP_SERVER, and MCP_TOOLS. Do not proceed if MCP_TOOLS/tools.json is missing or empty.
4. Ask the user to run scripts\StartMatlabMcp.bat. If adding the firewall rule fails, ask them to rerun it as Administrator.
   In PowerShell, use .\scripts\StartMatlabMcp.bat.
5. Ask the user to report whether the gateway window shows Listening on port <MCP_PORT>, an SSE endpoint, and a POST/message endpoint.
6. If sandbox network policy is available, allow access to the host port:
   sbx policy allow network <SANDBOX_NAME> localhost:<MCP_PORT>
   Example:
   sbx policy allow network my-sandbox localhost:8000
7. In the sandbox, initialize the Python client environment from the repository root:
   uv sync
   A simpler alternative is:
   export UV_PROJECT_ENVIRONMENT=/tmp/simulink-mcp-toolkit-uv
   uv sync
   If uv is unavailable, fall back to:
   python -m venv .venv
   source .venv/bin/activate
   python -m pip install -r clients/requirements.txt
   If python is unavailable, use python3 for the fallback commands.
   In Windows PowerShell, use:
   uv sync
   If activation is needed for the fallback path, use:
   Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
   or call .\.venv\Scripts\python.exe directly.
8. Test the clients after `uv sync`:
   uv run python clients/mcp_repl.py --help
   uv run python clients/mcp_call.py --help
   uv run python clients/mcp_batch.py --help
   In PowerShell, use `uv run python .\clients\mcp_repl.py`, `uv run python .\clients\mcp_call.py`, and `uv run python .\clients\mcp_batch.py`.
9. Test the MCP connection with the doctor first:
   uv run python clients/mcp_doctor.py --url http://host.docker.internal:<MCP_PORT>/sse
10. Test MATLAB code execution with a real Windows project path. In JSON arguments, use C:/Users/... paths or escape backslashes as C:\\Users\\...:
    uv run python clients/mcp_doctor.py --url http://host.docker.internal:<MCP_PORT>/sse --project-path <YOUR_SIMULINK_PROJECT_DIR>
11. If a focused tool call is needed, test the direct handshake:
    uv run python clients/mcp_call.py --url http://host.docker.internal:<MCP_PORT>/sse detect_matlab_toolboxes
12. For manual evaluate_matlab_code testing, use:
    uv run python clients/mcp_call.py --url http://host.docker.internal:<MCP_PORT>/sse evaluate_matlab_code --args "{\"project_path\":\"<YOUR_SIMULINK_PROJECT_DIR>\",\"code\":\"v = ver('MATLAB'); fprintf('MATLAB %s ready. pwd=%s\\n', v.Release, pwd);\"}"
    In PowerShell, prefer single quotes around the JSON:
    uv run python .\clients\mcp_call.py --url http://host.docker.internal:<MCP_PORT>/sse evaluate_matlab_code --args '{"project_path":"<YOUR_SIMULINK_PROJECT_DIR>","code":"v = ver(''MATLAB''); fprintf(''MATLAB %s ready. pwd=%s\n'', v.Release, pwd);"}'

Connection failure branches:
- If config.bat is missing or MCP paths are invalid, ask the user to run scripts\ConfigureMatlabMcp.bat on Windows and report the summary.
- If raw SSE cannot connect, times out, or returns connection refused, ask the user to run scripts\StartMatlabMcp.bat on Windows and confirm the gateway window shows Listening on port <MCP_PORT>, /sse, and /message.
- If StartMatlabMcp.bat cannot add the firewall rule, ask the user to rerun it as Administrator.
- If the Windows gateway is listening but the sandbox still cannot reach host.docker.internal:<MCP_PORT>, ask the user to allow localhost:<MCP_PORT> through the sandbox network policy.
- If raw SSE works but MCP initialize or tool listing fails, ask the user to restart only the gateway layer with R/restart in scripts\StartMatlabMcp.bat, then rerun clients/mcp_doctor.py.
- If detect_matlab_toolboxes or evaluate_matlab_code fails, ask the user to verify the Simulink Agentic Toolkit tools.json, MATLAB session sharing, and that project_path is a Windows absolute path.

Configuration failure branches:
- If ConfigureMatlabMcp.bat cannot find MATLAB, ask the user to install MATLAB or rerun with -MatlabExe "C:\path\to\matlab.exe".
- If Node.js or npm is missing, ConfigureMatlabMcp.bat can ask to download and silently install Node.js 24. In mainland China, prefer -NodeSource Aliyun, which installs fixed stable v24.11.1 from the Aliyun mirror; otherwise use -NodeSource Official for nodejs.org. If installation fails or admin rights are unavailable, ask the user to install Node.js 24 manually and rerun configuration.
- If MATLAB MCP Core Server download fails, ask the user to download the official matlab/matlab-mcp-core-server Windows release manually, then rerun with -McpServer "C:\path\to\matlab-mcp-core-server.exe".
- If Simulink Agentic Toolkit/tools.json installation fails, ask the user to double-click the downloaded agenticToolkitInstaller.mltbx or download it from the official matlab/simulink-agentic-toolkit release, then run setupAgenticToolkit("install") in the MATLAB Command Window. After tools.json is created, rerun ConfigureMatlabMcp.bat.
- If node supergateway_fixed/dist/index.js --help is needed for debugging, ensure supergateway_fixed dependencies are installed first; StartMcpGatewayLoop.bat installs them automatically.

Operational rules:
- Prefer clients/mcp_repl.py for interactive work because it keeps one long-lived SSE session.
- If a second connection hangs or does not return ready output, use R/restart in the main Windows script window.
- Windows MATLAB project paths in JSON must be paths such as C:/Users/<User>/<Project> or escaped paths such as C:\\Users\\<User>\\<Project>, not /c/Users/... paths.
- After the MCP connection is healthy, switch to skill/simulink-mcp-operation/SKILL.md for Simulink model work.
- Do not commit scripts/config.bat, MathWorks binaries, Agentic Toolkit binaries, private tools.json files, node_modules, __pycache__, slprj, .mat, or .slxc files.
```
