# Simulink MCP Codex Toolkit

Agent-first toolkit for connecting Codex or another sandboxed agent to
MATLAB/Simulink through MCP.

This repository provides Windows startup scripts, Python SSE clients, a patched
`supergateway` bridge, reusable agent prompts, and a Simulink MCP operation
skill. The first release target is not a polished manual installer. It is a
complete enough prompt-and-tool package for an agent to set up, connect, verify,
and operate MATLAB/Simulink MCP access.

## What Is Included

- `prompts/agent_setup_prompt.md`: setup prompt for an agent.
- `prompts/agent_operation_prompt.md`: operation prompt for Simulink MCP work.
- `skill/simulink_mcp_operation_skill.md`: detailed MCP operating procedure.
- `scripts/`: Windows host scripts for MATLAB session sharing and SSE gateway startup.
- `clients/`: Python MCP clients for sandbox-side calls.
- `supergateway_fixed/`: local `supergateway` 3.4.3 fork with stdio-to-SSE session cleanup fixes.
- `examples/batch.example.json`: lightweight batch-call example.

## Agent-First Usage

Give the agent this repository and start with:

```text
Read prompts/agent_setup_prompt.md and follow it. Fill placeholders from the
actual Windows host and sandbox environment. After setup succeeds, read
prompts/agent_operation_prompt.md before editing any Simulink model.
```

The prompts use these placeholders:

- `<MATLAB_EXE>`: full Windows path to `matlab.exe`.
- `<MCP_SERVER>`: full Windows path to `matlab-mcp-core-server.exe`.
- `<MCP_TOOLS>`: full Windows path to the Simulink `tools.json`.
- `<MCP_PORT>`: SSE gateway port, default `8000`.
- `<SANDBOX_NAME>`: sandbox name for network policy commands, when applicable.
- `<YOUR_SIMULINK_PROJECT_DIR>`: Windows path to the Simulink project.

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

Copy the example config and fill local paths:

```text
scripts/config.bat.example -> scripts/config.bat
```

`scripts/config.bat` is intentionally ignored by Git because it contains
machine-specific paths.

Example fields:

```bat
set "MATLAB_EXE=C:\Program Files\MATLAB\<MATLAB_RELEASE>\bin\matlab.exe"
set "MCP_SERVER=%USERPROFILE%\.matlab\agentic-toolkits\bin\matlab-mcp-core-server.exe"
set "MCP_TOOLS=%USERPROFILE%\.matlab\agentic-toolkits\simulink\tools\tools.json"
set "MCP_PORT=8000"
```

## Python Clients

Install dependencies in the sandbox:

```bash
python -m venv .venv
source .venv/bin/activate
pip install -r clients/requirements.txt
```

All clients accept `--url`; the default is
`http://host.docker.internal:8000/sse`.

```bash
python clients/mcp_repl.py --url http://host.docker.internal:8000/sse
python clients/mcp_call.py --url http://host.docker.internal:8000/sse detect_matlab_toolboxes
python clients/mcp_batch.py --url http://host.docker.internal:8000/sse examples/batch.example.json
```

Prefer `mcp_repl.py` for real agent work. It keeps one long-lived SSE session
and reduces reconnect failures.

## Recovery Notes

- If the client reconnects but never receives a ready message, use `R` or
  `restart` in the main `StartMatlabMcp.bat` window.
- If the sandbox cannot reach the host port, allow local port access when the
  sandbox platform supports it:

  ```bash
  sbx policy allow network <SANDBOX_NAME> localhost:<MCP_PORT>
  ```

- MATLAB project paths passed to MCP tools must be Windows paths, not
  `/c/Users/...` sandbox paths.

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
