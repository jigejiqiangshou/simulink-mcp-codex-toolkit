# Simulink MCP Codex Toolkit

Agent-first toolkit for connecting Codex or another sandboxed agent to
MATLAB/Simulink through MCP.

This repository provides Windows startup scripts, Python SSE clients, a patched
`supergateway` bridge, reusable agent prompts, and a unified Simulink MCP
Toolkit skill. The first release target is not a polished manual installer. It
is a complete enough prompt-and-tool package for an agent to set up, connect,
verify, recover, and operate MATLAB/Simulink MCP access.

## What Is Included

- `prompts/agent_setup_prompt.md`: setup prompt for an agent.
- `prompts/agent_operation_prompt.md`: operation prompt for Simulink MCP work.
- `skill/simulink-mcp-toolkit/`: unified skill entrypoint for setup,
  verification, recovery, and operation.
- `skill/matlab-mcp-connection/`: compatibility and deep-reference skill for
  setup, connection verification, and MCP/SSE troubleshooting.
- `skill/simulink-mcp-operation/`: compatibility and deep-reference skill for
  already-connected Simulink MCP model work.
- `scripts/`: Windows host scripts for automatic configuration, MATLAB session sharing, and SSE gateway startup.
- `clients/`: Python MCP clients for sandbox-side calls.
- `supergateway_fixed/`: local `supergateway` 3.4.3 fork with stdio-to-SSE session cleanup fixes.
- `examples/batch.example.json`: lightweight batch-call example.

## Intended Use

This toolkit is designed for sandboxed or containerized coding agents that
cannot directly run MATLAB on the Windows host. It bridges the official
MathWorks MATLAB MCP Core Server through a local SSE gateway so an agent can
inspect, query, and edit Simulink models from the sandbox.

It is most useful for Codex-like workflows that need:

- Windows-host MATLAB/Simulink session startup and sharing.
- An SSE bridge from stdio MCP to sandbox-accessible HTTP.
- Python clients for MCP connection tests and batch calls.
- Agent prompts and operating rules for safer `.slx` model work.

This project is not a replacement for MathWorks MATLAB, Simulink, MATLAB MCP
Core Server, or Simulink Agentic Toolkit. It is also not a one-click IDE
integration layer for GitHub Copilot, Cursor, Trae, Claude Desktop, or similar
tools. If an IDE agent already supports MCP directly, prefer the official
MathWorks setup and reuse only the Simulink operation skill when needed.

## Agent-First Usage

Give the agent this repository and start with the unified skill:

```text
Use skill/simulink-mcp-toolkit/SKILL.md as the operating procedure. Follow it to
configure the Windows host when needed, run the sandbox doctor checks, recover
from failed connection tests, and only then operate MATLAB/Simulink models.
```

The older `skill/matlab-mcp-connection/` and `skill/simulink-mcp-operation/`
entries remain as compatibility/deep-reference material, but the unified skill is
the recommended entrypoint.

## Use As Git Submodule

This toolkit can be published to GitHub and reused from other Simulink projects
as a Git submodule. Use the full repository as the submodule, then expose only
the unified skill directory through the consumer project's local Claude skills.
Do not clone the whole repository directly into `.claude/skills`.

Recommended consumer layout:

```text
consumer-simulink-project/
  .claude/
    skills/
      simulink-mcp-toolkit -> ../../tools/simulink_mcp_toolkit/skill/simulink-mcp-toolkit
  tools/
    simulink_mcp_toolkit/   # Git submodule with this full toolkit repo
  your_model.slx
```

Add the submodule from Bash, Git Bash, or WSL:

```bash
cd /path/to/consumer-simulink-project
git submodule add <TOOLKIT_GIT_URL> tools/simulink_mcp_toolkit
git submodule update --init --recursive
mkdir -p .claude/skills
ln -s ../../tools/simulink_mcp_toolkit/skill/simulink-mcp-toolkit .claude/skills/simulink-mcp-toolkit
```

From Windows PowerShell:

```powershell
git submodule add <TOOLKIT_GIT_URL> tools/simulink_mcp_toolkit
git submodule update --init --recursive
New-Item -ItemType Directory -Force .claude\skills | Out-Null
New-Item -ItemType SymbolicLink -Path .claude\skills\simulink-mcp-toolkit -Target ..\..\tools\simulink_mcp_toolkit\skill\simulink-mcp-toolkit
```

If symbolic links are blocked on Windows, create a directory junction from the
consumer project root instead:

```cmd
mklink /J .claude\skills\simulink-mcp-toolkit tools\simulink_mcp_toolkit\skill\simulink-mcp-toolkit
```

Use an absolute Windows target path if relative junction targets are unreliable
in your shell.

Verify the installation:

```bash
test -f .claude/skills/simulink-mcp-toolkit/SKILL.md
test -d tools/simulink_mcp_toolkit/clients
test -d tools/simulink_mcp_toolkit/scripts
test -d tools/simulink_mcp_toolkit/supergateway_fixed
```

PowerShell:

```powershell
Test-Path .claude\skills\simulink-mcp-toolkit\SKILL.md
Test-Path tools\simulink_mcp_toolkit\clients
Test-Path tools\simulink_mcp_toolkit\scripts
Test-Path tools\simulink_mcp_toolkit\supergateway_fixed
```

When running toolkit commands from a consumer project, change into the submodule
root first:

```bash
cd tools/simulink_mcp_toolkit
uv sync
uv run python clients/mcp_doctor.py --url http://host.docker.internal:8000/sse
```

Each consumer checkout still needs local Windows configuration because
`scripts/config.bat` is machine-specific and intentionally ignored by Git.

The prompts use these placeholders:

- `<MATLAB_EXE>`: full Windows path to `matlab.exe`.
- `<MCP_SERVER>`: full Windows path to `matlab-mcp-core-server.exe`.
- `<MCP_TOOLS>`: full Windows path to the Simulink `tools.json`.
- `<MCP_PORT>`: SSE gateway port, default `8000`.
- `<SANDBOX_NAME>`: sandbox name for network policy commands, when applicable.
- `<YOUR_SIMULINK_PROJECT_DIR>`: Windows path to the Simulink project.

## Quick MCP Connection Flow

Use this flow when the goal is only to connect an agent to the MATLAB/Simulink
MCP server and verify that the session is usable.

1. Configure the Windows host:

   ```powershell
   .\scripts\ConfigureMatlabMcp.bat
   ```

   Confirm the generated summary shows real existing paths for `MATLAB_EXE`,
   `MCP_SERVER`, and `MCP_TOOLS`. Do not continue if `MCP_TOOLS` is missing or
   does not point to the Simulink Agentic Toolkit `tools.json`.

2. Start the Windows host MCP session:

   ```powershell
   .\scripts\StartMatlabMcp.bat
   ```

   If the firewall rule cannot be added, rerun the command from an elevated
   PowerShell window. The gateway window should show:

   ```text
   Listening on port 8000
   SSE endpoint: http://localhost:8000/sse
   POST messages: http://localhost:8000/message
   ```

3. If the sandbox requires explicit network permission, allow the gateway port:

   ```bash
   sbx policy allow network <SANDBOX_NAME> localhost:<MCP_PORT>
   ```

   For the default configuration:

   ```bash
   sbx policy allow network my-sandbox localhost:8000
   ```

4. Prepare the sandbox Python client environment:

   ```bash
   uv sync
   ```

   Then run the clients through `uv` without manually activating a virtual
   environment:

   ```bash
   uv run python clients/mcp_doctor.py --url http://host.docker.internal:8000/sse
   ```

   If `uv` is unavailable, fall back to `python -m venv .venv`, activate it, and
   install `clients/requirements.txt`.

5. Run the layered connection check:

   ```bash
   uv run python clients/mcp_doctor.py --url http://host.docker.internal:8000/sse
   ```

   With a real Windows project path, also verify MATLAB execution:

   ```bash
   uv run python clients/mcp_doctor.py --url http://host.docker.internal:8000/sse --project-path C:/Users/<User>/<Project>
   ```

6. Run a direct MCP handshake:

   ```bash
   uv run python clients/mcp_call.py --url http://host.docker.internal:8000/sse detect_matlab_toolboxes
   ```

7. Verify MATLAB code execution with a Windows path, not a sandbox path:

   ```bash
   uv run python clients/mcp_call.py \
     --url http://host.docker.internal:8000/sse \
     evaluate_matlab_code \
     --args "{\"project_path\":\"C:/Users/<User>/<Project>\",\"code\":\"v = ver('MATLAB'); fprintf('MATLAB %s ready. pwd=%s\\n', v.Release, pwd);\"}"
   ```

8. For sustained agent work, use one long-lived session:

   ```bash
   uv run python clients/mcp_repl.py --url http://host.docker.internal:8000/sse
   ```

The connection is healthy when `/sse` emits an endpoint event,
`detect_matlab_toolboxes` returns MATLAB/toolbox information, and a small
`evaluate_matlab_code` call prints the MATLAB release and current directory.
After that, read `prompts/agent_operation_prompt.md` and
`skill/simulink-mcp-operation/SKILL.md` before editing Simulink models.

## Architecture

```text
Codex/sandbox
  clients/*.py
  http://host.docker.internal:<MCP_PORT>/sse
        |
Windows host
  scripts/StartMatlabMcp.bat
  scripts/StartMcpGatewayLoop.bat
  supergateway_fixed/
        |
MATLAB Agentic Toolkit MCP Core Server
        |
MATLAB/Simulink session
```

The Windows script starts MATLAB with `shareMATLABSession`, opens the patched
gateway, and exposes an SSE endpoint on `0.0.0.0:<MCP_PORT>`.

## Configuration

Run the Windows configuration helper first:

```text
scripts\ConfigureMatlabMcp.bat
```

From Windows PowerShell, run:

```powershell
.\scripts\ConfigureMatlabMcp.bat
```

The helper detects installed MATLAB versions, checks Node.js/npm, installs or
verifies the MathWorks MATLAB MCP Core Server, verifies the Simulink Agentic
Toolkit `tools.json`, and writes `scripts/config.bat`. If Node.js/npm is
missing, it can download a Windows x64 MSI and run it with
`msiexec /quiet /norestart`; administrator approval may still be required. The
Node.js source is selectable: `-NodeSource Aliyun` installs the fixed stable
`v24.11.1` from the Aliyun mirror, while `-NodeSource Official` installs the
latest v24.x from `nodejs.org`. If `config.bat` already exists, the helper
creates a timestamped backup before replacing it.

`scripts/config.bat` is intentionally ignored by Git because it contains
machine-specific paths. The generated fields are:

```bat
set "MATLAB_EXE=C:\Program Files\MATLAB\<MATLAB_RELEASE>\bin\matlab.exe"
set "MCP_SERVER=%USERPROFILE%\.matlab\agentic-toolkits\bin\matlab-mcp-core-server.exe"
set "MCP_TOOLS=%USERPROFILE%\.matlab\agentic-toolkits\simulink\tools\tools.json"
set "MCP_PORT=8000"
```

The manual fallback is still available: copy `scripts/config.bat.example` to
`scripts/config.bat` and edit the same fields. Do not continue without a real
Simulink Agentic Toolkit `tools.json`; Simulink MCP tools such as
`model_read`, `model_edit`, `model_query_params`, and `model_resolve_params`
depend on it.

The script attempts to install `agenticToolkitInstaller.mltbx` through MATLAB
batch mode, but this is not fully reliable on every Windows/MATLAB setup. If
that step fails, the downloaded `.mltbx` is kept under
`%USERPROFILE%\.matlab\agentic-toolkits\installers\`. Double-click it, then run
this in the MATLAB Command Window:

```matlab
setupAgenticToolkit("install")
```

After `tools.json` is created, rerun `scripts\ConfigureMatlabMcp.bat` to write
the final `config.bat`.

After configuration succeeds, start the Windows host by running
`scripts\StartMatlabMcp.bat` **as Administrator**. Administrator privileges are
needed because the startup script adds a temporary Windows firewall rule for
the MCP port.

```text
scripts\StartMatlabMcp.bat
```

From an elevated Windows PowerShell window, run:

```powershell
.\scripts\StartMatlabMcp.bat
```

The gateway window should report that it is listening on port `8000` and show
the SSE and message endpoints, typically `/sse` and `/message`.

## Python Clients

Initialize the sandbox client environment from the repository root with `uv`:

```bash
uv sync
```

Then run the clients through `uv` without manually activating a virtual
environment:

```bash
uv run python clients/mcp_doctor.py --url http://host.docker.internal:8000/sse
```

If `uv sync` cannot create `.venv` in the current mounted workspace, create an
external environment and sync into it instead:

```bash
uv venv /tmp/simulink-mcp-toolkit-venv --python /usr/bin/python3
source /tmp/simulink-mcp-toolkit-venv/bin/activate
uv sync --active
```

A simpler alternative is to direct `uv` to place the project environment outside
this repository:

```bash
export UV_PROJECT_ENVIRONMENT=/tmp/simulink-mcp-toolkit-uv
uv sync
```

If `uv` is unavailable, fall back to:

```bash
python -m venv .venv
source .venv/bin/activate
python -m pip install -r clients/requirements.txt
```

In Windows PowerShell, use:

```powershell
uv sync
uv run python .\clients\mcp_doctor.py --url http://host.docker.internal:8000/sse
```

If PowerShell blocks script activation for the fallback `venv` path, either
allow it for the current process or call the virtual environment Python
directly:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\.venv\Scripts\Activate.ps1
```

```powershell
.\.venv\Scripts\python.exe -m pip install -r .\clients\requirements.txt
```

All clients accept `--url`; the default is
`http://host.docker.internal:8000/sse`.

Run the doctor first when validating a new sandbox-to-Windows connection:

```bash
uv run python clients/mcp_doctor.py --url http://host.docker.internal:8000/sse
```

If `python` is not available, use `python3` for the fallback `venv` commands.
The doctor checks Python dependencies, proxy environment, MCP initialization,
available tools, and `detect_matlab_toolboxes`. If the MCP handshake fails, it
falls back to a raw SSE reachability check. To also verify MATLAB code
execution with a project working directory, pass a real Windows path:

```bash
uv run python clients/mcp_doctor.py --url http://host.docker.internal:8000/sse --project-path C:/Users/<User>/<Project>
```

In a Bash-like shell:

```bash
uv run python clients/mcp_repl.py --url http://host.docker.internal:8000/sse
uv run python clients/mcp_call.py --url http://host.docker.internal:8000/sse detect_matlab_toolboxes
uv run python clients/mcp_batch.py --url http://host.docker.internal:8000/sse examples/batch.example.json
```

In Windows PowerShell:

```powershell
uv run python .\clients\mcp_repl.py --url http://host.docker.internal:8000/sse
uv run python .\clients\mcp_call.py --url http://host.docker.internal:8000/sse detect_matlab_toolboxes
uv run python .\clients\mcp_batch.py --url http://host.docker.internal:8000/sse .\examples\batch.example.json
```

Prefer `mcp_repl.py` for real agent work. It keeps one long-lived SSE session
and reduces reconnect failures.

`examples/batch.example.json` contains the placeholder
`<YOUR_SIMULINK_PROJECT_DIR>`. Replace it with a JSON-safe Windows path such as
`C:/Users/<User>/<Project>` before using the example as a full readiness test.

## Recovery Notes

- If `python` is not available in the sandbox, use `python3` for the fallback
  `venv` setup and commands.
- The client `--help` commands require `uv sync` first, or
  `python -m pip install -r clients/requirements.txt` when using the fallback
  `venv` path.
- If Node.js/npm is missing during Windows configuration, allow the helper to
  install Node.js 24 or rerun it with `-InstallNode`. Use
  `-NodeSource Aliyun` for the Aliyun mirror or `-NodeSource Official` for
  `nodejs.org`. Silent MSI installation may still require administrator rights.
- `node supergateway_fixed/dist/index.js --help` requires
  `supergateway_fixed` dependencies. The gateway script installs them
  automatically when needed.
- If the client reconnects but never receives a ready message, use `R` or
  `restart` in the main `StartMatlabMcp.bat` window.
- If `StartMatlabMcp.bat` cannot add the temporary firewall rule, run it as
  Administrator.
- If the sandbox cannot reach the host port, allow local port access when the
  sandbox platform supports it. This opens the sandbox outbound path to the
  Windows host gateway:

  ```bash
  sbx policy allow network <SANDBOX_NAME> localhost:<MCP_PORT>
  ```

  The same command can be run from PowerShell if `sbx` is available on PATH:

  ```powershell
  sbx policy allow network <SANDBOX_NAME> localhost:<MCP_PORT>
  ```

  For the default setup, that is usually:

  ```bash
  sbx policy allow network my-sandbox localhost:8000
  ```

  PowerShell:

  ```powershell
  sbx policy allow network my-sandbox localhost:8000
  ```

- MATLAB project paths passed to MCP tools must be JSON-safe Windows paths:
  use `C:/Users/<User>/<Project>` or escaped backslashes such as
  `C:\\Users\\<User>\\<Project>`. Do not pass `/c/Users/...` sandbox paths to
  Windows MATLAB.

## Third-Party And MathWorks Notes

`supergateway_fixed/` is based on `supergateway` 3.4.3 by Supercorp and keeps
the upstream MIT license. Local changes are documented in
`supergateway_fixed/PATCH_NOTES.md`.

This project does not include MathWorks products, MATLAB Agentic Toolkit
binaries, private `tools.json` files, MATLAB licenses, or Simulink models.
Users and agents must use a separately installed and licensed MATLAB
environment.

## License

This repository is MIT licensed. See `LICENSE`.
