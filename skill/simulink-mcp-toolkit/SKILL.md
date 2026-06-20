---
name: simulink-mcp-toolkit
description: >-
  Use this skill as the single entrypoint for simulink_mcp_toolkit. It guides
  an agent through Windows host setup, MATLAB MCP SSE startup, sandbox doctor
  checks, connection recovery, and safe MATLAB/Simulink operation through the
  provided Python MCP clients.
---

# Simulink MCP Toolkit

Use this skill as the default entrypoint for this repository. It unifies the
connection guidance from `matlab-mcp-connection` and the model-operation guidance
from `simulink-mcp-operation` while preserving the Windows-host and sandbox
boundary.

## Scope

This skill owns the full agent workflow:

- Guide the user through Windows host configuration and startup when needed.
- Prepare and run sandbox-side MCP clients from `clients/`.
- Diagnose connectivity with `clients/mcp_doctor.py` before model work.
- Recover from failed setup, network, SSE, MCP, or MATLAB execution checks.
- Operate MATLAB/Simulink models through MCP after the connection is healthy.

This skill does not replace the Windows scripts or patched gateway. Keep using:

- `scripts/ConfigureMatlabMcp.bat` for host configuration.
- `scripts/StartMatlabMcp.bat` for MATLAB, firewall, and gateway startup.
- `scripts/StartMcpGatewayLoop.bat` for the SSE gateway restart loop.
- `supergateway_fixed/` as the pinned stdio-to-SSE bridge.

## Toolkit Root

When this toolkit is used as a Git submodule in another project, first identify
the toolkit root, such as `tools/simulink_mcp_toolkit`. Run toolkit commands
from that directory unless a command explicitly targets the consumer project.
The Claude skill may be exposed through `.claude/skills`, but the runtime assets
remain in the submodule:

- `clients/`
- `scripts/`
- `supergateway_fixed/`

Do not assume the consumer project's root is also the toolkit root.

## Standard Flow

Follow this order unless the current state clearly proves a later step is
already complete.

### 1. Classify The Current State

Start by identifying which layer is missing:

```text
host config -> host startup -> sandbox Python -> raw SSE -> MCP initialize -> tools -> MATLAB execution -> model operation
```

Do not start editing models until the connection has passed `mcp_doctor.py` and a
small MATLAB readiness check.

### 2. Configure The Windows Host

If host configuration has not been completed, instruct the user to run this from
Windows PowerShell in the repository root:

```powershell
.\scripts\ConfigureMatlabMcp.bat
```

Ask them to confirm the summary has real existing values for:

- `MATLAB_EXE`
- `MCP_SERVER`
- `MCP_TOOLS`
- `MCP_PORT`

Do not continue if `MCP_TOOLS` is missing or does not point to the Simulink
Agentic Toolkit `tools.json`.

### 3. Start MATLAB And The SSE Gateway

If the gateway is not known to be running, instruct the user to run this from an
elevated Windows PowerShell window:

```powershell
.\scripts\StartMatlabMcp.bat
```

The gateway window must show:

```text
Listening on port 8000
SSE endpoint: http://localhost:8000/sse
POST messages: http://localhost:8000/message
```

If adding the firewall rule fails, the user must rerun `StartMatlabMcp.bat` as
Administrator.

### 4. Prepare The Sandbox Client Environment

From the sandbox repository root, prefer `uv`:

```bash
uv sync
uv run python clients/mcp_doctor.py --url http://host.docker.internal:8000/sse
```

If `uv` is unavailable, use an isolated Python environment and install
`clients/requirements.txt`.

### 5. Run The Doctor Before Operation

Use the doctor as the readiness oracle:

```bash
uv run python clients/mcp_doctor.py --url http://host.docker.internal:8000/sse
```

With a real Windows project path, also verify MATLAB execution:

```bash
uv run python clients/mcp_doctor.py --url http://host.docker.internal:8000/sse --project-path C:/Users/<User>/<Project>
```

A healthy connection has:

- Raw SSE endpoint event from `/sse`.
- Successful MCP initialize.
- `detect_matlab_toolboxes` available and callable.
- Simulink tools such as `model_read`, `model_edit`, `model_query_params`, and
  `model_resolve_params` available.
- Optional `evaluate_matlab_code` readiness snippet succeeds with a Windows
  project path.

### 6. Use A Long-Lived Session For Real Work

After doctor checks pass, use one long-lived REPL session for sustained agent
work:

```bash
uv run python clients/mcp_repl.py --url http://host.docker.internal:8000/sse
```

Send one JSON tool call per line. Start with read-only checks before editing.

## Failure-To-Action Guide

When a test is not connected, provide the next Windows or sandbox action instead
of only reporting the failure.

| Failure layer | Likely symptom | Next action |
| --- | --- | --- |
| Host config | Missing or bad `scripts/config.bat`, missing `MCP_TOOLS`, missing `matlab-mcp-core-server.exe` | Tell the user to run `scripts\ConfigureMatlabMcp.bat` on Windows and verify `MATLAB_EXE`, `MCP_SERVER`, `MCP_TOOLS`, and `MCP_PORT`. |
| Host startup | Connection refused, timeout before `/sse`, no gateway window | Tell the user to run `scripts\StartMatlabMcp.bat` on Windows and wait for `Listening on port <MCP_PORT>`. |
| Firewall/admin | Startup script warns that the firewall rule failed | Tell the user to rerun `scripts\StartMatlabMcp.bat` as Administrator. |
| Sandbox network policy | Host appears started, but sandbox cannot reach `host.docker.internal:<MCP_PORT>` | Tell the user to allow the local host port, for example `sbx policy allow network <SANDBOX_NAME> localhost:<MCP_PORT>`. |
| Raw SSE | HTTP is not `text/event-stream`, no `event: endpoint`, or stream closes early | Restart the gateway layer with `R` or `restart` in `StartMatlabMcp.bat`, then rerun `mcp_doctor.py`. |
| MCP initialize | SSE works but MCP session fails or hangs | Restart the gateway layer first; do not edit Python clients or model files until initialize passes. |
| Tool list | `detect_matlab_toolboxes` or Simulink tools are missing | Recheck `MCP_TOOLS` and the Simulink Agentic Toolkit `tools.json`, then rerun Windows configuration if needed. |
| MATLAB execution | `evaluate_matlab_code` fails, `pwd` is wrong, or project path is rejected | Use a real Windows absolute path such as `C:/Users/<User>/<Project>`, not `/c/Users/...`, and confirm MATLAB session sharing is active. |

## Operating Rules After Connection

Once the doctor passes, switch from setup thinking to model-operation thinking:

- Start with `detect_matlab_toolboxes`, a small `evaluate_matlab_code`, and
  `model_read(model, scope="root", depth="0")`.
- Use `model_read` before and after structural edits.
- Use `model_edit` for topology changes and block configuration.
- Use `model_query_params` before setting unfamiliar block or mask parameters.
- Use `model_resolve_params` for workspace variable references.
- Use `blk_<N>` identifiers and port names returned by `model_read`; do not guess
  block paths or Simscape physical port names.
- After `status: partial`, immediately run `model_read` before continuing.
- Verify structure with update or `sim` before claiming model work is complete.
- Keep generated `.slx`, `.mat`, images, and summaries inside the project
  directory.

## On-Demand References

Use these existing references instead of loading all detail up front:

- `skill/matlab-mcp-connection/references/setup-and-verification.md` for exact
  setup commands.
- `skill/matlab-mcp-connection/references/troubleshooting.md` for connection,
  proxy, SSE, and MCP transport issues.
- `skill/simulink-mcp-operation/references/tool-schemas.md` for MCP call shapes.
- `skill/simulink-mcp-operation/references/simscape-connections.md` for physical
  network edits.
- `skill/simulink-mcp-operation/references/tuning-and-simulation.md` for tuning,
  simulation, and artifact checks.
- `skill/simulink-mcp-operation/references/validation-checklist.md` before final
  delivery.
- `skill/simulink-mcp-operation/references/slx-direct-edit.md` only when the user
  explicitly requires direct `.slx` archive/XML editing.
