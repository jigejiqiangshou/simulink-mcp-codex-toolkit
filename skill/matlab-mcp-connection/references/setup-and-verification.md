# Setup and Verification

Use this reference when preparing a sandboxed Codex agent to connect to the
Windows-host MATLAB MCP Core Server through `simulink_mcp_toolkit`.

## 1. Discover Current Facts

From the repository root, inspect:

```bash
sed -n '1,220p' README.md
sed -n '1,220p' scripts/config.bat
sed -n '1,220p' scripts/StartMatlabMcp.bat
sed -n '1,120p' clients/requirements.txt
python3 --version
node --version
npm --version
node supergateway_fixed/dist/index.js --help
```

Expected `scripts/config.bat` fields:

```bat
set "MATLAB_EXE=C:\Program Files\MATLAB\<MATLAB_RELEASE>\bin\matlab.exe"
set "MCP_SERVER=%USERPROFILE%\.matlab\agentic-toolkits\bin\matlab-mcp-core-server.exe"
set "MCP_TOOLS=%USERPROFILE%\.matlab\agentic-toolkits\simulink\tools\tools.json"
set "MCP_PORT=8000"
```

Do not proceed if `MCP_TOOLS` is missing or points to a nonexistent Simulink
Agentic Toolkit `tools.json`.

## 2. Windows Host Setup

Ask the user to run these on the Windows host:

```powershell
.\scripts\ConfigureMatlabMcp.bat
.\scripts\StartMatlabMcp.bat
```

`StartMatlabMcp.bat` should be run as Administrator if adding the temporary
firewall rule fails.

The gateway window should show:

```text
Listening on port 8000
SSE endpoint: http://localhost:8000/sse
POST messages: http://localhost:8000/message
```

The main startup window supports:

```text
R or restart  - restart MCP gateway layer only; keep MATLAB session
Q or quit     - clean up gateway, firewall rule, MATLAB, and exit
```

## 3. Sandbox Python Environment

Prefer an isolated environment. In a normal Python install:

```bash
python3 -m venv /tmp/simulink-mcp-venv
/tmp/simulink-mcp-venv/bin/python -m pip install -r clients/requirements.txt
```

If `venv` fails because `ensurepip` is unavailable, but `uv` exists:

```bash
uv venv /tmp/simulink-mcp-venv --python /usr/bin/python3
uv pip install --python /tmp/simulink-mcp-venv/bin/python -r clients/requirements.txt
```

Do not install `mcp`, `httpx`, or `anyio` into a PEP 668 protected system
Python.

Verify client entrypoints:

```bash
/tmp/simulink-mcp-venv/bin/python clients/mcp_doctor.py --help
/tmp/simulink-mcp-venv/bin/python clients/mcp_call.py --help
/tmp/simulink-mcp-venv/bin/python clients/mcp_repl.py --help
/tmp/simulink-mcp-venv/bin/python clients/mcp_batch.py --help
```

## 4. Network and SSE Checks

Run the doctor first for a layered sandbox-to-host diagnosis:

```bash
/tmp/simulink-mcp-venv/bin/python clients/mcp_doctor.py \
  --url http://host.docker.internal:8000/sse
```

If a real Windows project path is known, include it to verify
`evaluate_matlab_code`:

```bash
/tmp/simulink-mcp-venv/bin/python clients/mcp_doctor.py \
  --url http://host.docker.internal:8000/sse \
  --project-path C:/Users/<User>/<Project>
```

For manual fallback checks, test raw reachability before blaming MCP:

```bash
timeout 5 bash -lc '</dev/tcp/host.docker.internal/8000' && echo tcp-open || echo tcp-closed
```

When proxy environment variables are present, bypass them for host access:

```bash
NO_PROXY=host.docker.internal,localhost,127.0.0.1 \
no_proxy=host.docker.internal,localhost,127.0.0.1 \
curl -v --max-time 8 -H 'Accept: text/event-stream' \
  http://host.docker.internal:8000/sse
```

A healthy SSE response starts with:

```text
HTTP/1.1 200 OK
Content-Type: text/event-stream

event: endpoint
data: /message?sessionId=<uuid>
```

If the sandbox platform has explicit network policy, allow the host port:

```bash
sbx policy allow network <SANDBOX_NAME> localhost:<MCP_PORT>
```

For the default port:

```bash
sbx policy allow network <SANDBOX_NAME> localhost:8000
```

## 5. MCP Handshake Tests

Run the toolbox handshake:

```bash
/tmp/simulink-mcp-venv/bin/python clients/mcp_call.py \
  --url http://host.docker.internal:8000/sse \
  detect_matlab_toolboxes
```

Then verify MATLAB code execution and the working directory. Always pass a
Windows path to MATLAB:

```bash
/tmp/simulink-mcp-venv/bin/python clients/mcp_call.py \
  --url http://host.docker.internal:8000/sse \
  evaluate_matlab_code \
  --args "{\"project_path\":\"C:/Users/<User>/<Project>\",\"code\":\"v = ver('MATLAB'); fprintf('MATLAB %s ready. pwd=%s\\\\n', v.Release, pwd);\"}"
```

Use `C:/Users/...` or escaped `C:\\Users\\...` paths. Do not pass sandbox paths
such as `/c/Users/...` to Windows MATLAB.

## 6. Sustained Work

Prefer one long-lived session:

```bash
/tmp/simulink-mcp-venv/bin/python clients/mcp_repl.py \
  --url http://host.docker.internal:8000/sse
```

Use `mcp_call.py` for simple checks and `mcp_batch.py` for small batches.
Restart the gateway from the Windows host before reconnecting after interrupted
long-running calls.
