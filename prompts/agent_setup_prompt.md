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
- scripts/config.bat.example
- scripts/StartMatlabMcp.bat
- scripts/StartMcpGatewayLoop.bat
- clients/mcp_repl.py
- skill/simulink_mcp_operation_skill.md

Fill these placeholders from the actual machine:
- <MATLAB_EXE>: full Windows path to matlab.exe.
- <MCP_SERVER>: full Windows path to matlab-mcp-core-server.exe.
- <MCP_TOOLS>: full Windows path to the Simulink tools.json file.
- <MCP_PORT>: TCP port for the SSE gateway, default 8000.
- <SANDBOX_NAME>: sandbox name if network policy commands are available.
- <YOUR_SIMULINK_PROJECT_DIR>: Windows path to the Simulink project directory.

Do the setup:
1. Copy scripts/config.bat.example to scripts/config.bat.
2. Edit scripts/config.bat with <MATLAB_EXE>, <MCP_SERVER>, <MCP_TOOLS>, and <MCP_PORT>.
3. On the Windows host, run scripts/StartMatlabMcp.bat as Administrator.
4. Wait until the gateway window reports that it is listening on <MCP_PORT>.
5. If sandbox network policy is available, allow access to the host port:
   sbx policy allow network <SANDBOX_NAME> localhost:<MCP_PORT>
6. In the sandbox, create a Python environment and install dependencies:
   python -m venv .venv
   source .venv/bin/activate
   pip install -r clients/requirements.txt
7. Test the clients:
   python clients/mcp_repl.py --help
   python clients/mcp_call.py --help
   python clients/mcp_batch.py --help
8. Test the MCP connection:
   python clients/mcp_call.py --url http://host.docker.internal:<MCP_PORT>/sse detect_matlab_toolboxes
9. Test MATLAB code execution:
   python clients/mcp_call.py --url http://host.docker.internal:<MCP_PORT>/sse evaluate_matlab_code --args "{\"project_path\":\"<YOUR_SIMULINK_PROJECT_DIR>\",\"code\":\"v = ver('MATLAB'); fprintf('MATLAB %s ready. pwd=%s\\n', v.Release, pwd);\"}"

Operational rules:
- Prefer clients/mcp_repl.py for interactive work because it keeps one long-lived SSE session.
- If a second connection hangs or does not return ready output, use R/restart in the main Windows script window.
- Windows MATLAB project paths must be Windows paths such as C:\Users\<User>\<Project>, not /c/Users/... paths.
- Do not commit scripts/config.bat, MathWorks binaries, Agentic Toolkit binaries, private tools.json files, node_modules, __pycache__, slprj, .mat, or .slxc files.
```
