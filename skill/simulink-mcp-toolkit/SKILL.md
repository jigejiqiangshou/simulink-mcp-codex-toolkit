---
name: simulink-mcp-toolkit
description: >-
  Use this skill as the consumer-facing entrypoint for simulink_mcp_toolkit,
  including when this file is copied into a MATLAB/Simulink project's local
  Claude skills and the toolkit itself is present as a Git submodule. It guides
  an agent through toolkit root discovery, Windows host setup, MATLAB MCP SSE
  startup, sandbox doctor checks, connection recovery, and safe MATLAB/Simulink
  operation through the provided Python MCP clients.
---

# Simulink MCP Toolkit

Use this skill as the default entrypoint for this repository and for consumer
MATLAB/Simulink projects that copy this file into
`.claude/skills/simulink_mcp_toolkit/SKILL.md`. It routes the agent to the
`simulink_mcp_toolkit` component, unifies the connection guidance from
`matlab-mcp-connection` and the model-operation guidance from
`simulink-mcp-operation`, and preserves the Windows-host and sandbox boundary.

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

## Consumer Root And Toolkit Root

This skill may run from two layouts:

- Full toolkit checkout: this file is under `skill/simulink-mcp-toolkit/` inside
  the toolkit repository.
- Consumer project copy: this file is copied to
  `.claude/skills/simulink_mcp_toolkit/SKILL.md`, while the full toolkit
  repository is a Git submodule such as `tools/simulink_mcp_toolkit`.

Keep these roots separate:

- Consumer root: the MATLAB/Simulink project that owns the model files and local
  `.claude/skills/` directory.
- Toolkit root: the `simulink_mcp_toolkit` repository or submodule containing
  the runtime assets.

Before running toolkit commands, identify the toolkit root. Prefer an existing
submodule path such as `tools/simulink_mcp_toolkit`; otherwise search for a
nearby directory containing all of:

- `clients/`
- `scripts/`
- `supergateway_fixed/`

Do not assume these runtime assets exist next to the copied `SKILL.md`. Run
toolkit commands from the toolkit root unless a command explicitly targets the
consumer project.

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
the toolkit root in Windows PowerShell:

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
elevated Windows PowerShell window in the toolkit root:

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

From the sandbox toolkit root, prefer `uv`:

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

With a real Windows absolute path to the consumer MATLAB/Simulink project, also
verify MATLAB execution:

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

## Copy-Safe Reference Guidance

This file must remain useful even when it is copied alone into a consumer
project's `.claude/skills/simulink_mcp_toolkit/` directory. Do not require
sibling skill directories or reference files to be present beside the copied
skill.

Use these toolkit assets from the toolkit root instead of local skill-relative
references:

- `scripts/` contains Windows host configuration and startup entrypoints.
- `clients/mcp_doctor.py` is the readiness and failure-localization oracle.
- `clients/mcp_repl.py` is the preferred long-lived client for sustained model
  work.
- MCP tool names, arguments, and returned block identifiers should come from the
  live MCP tool list, tool schemas, `model_read`, and `model_query_params`.
- Simscape physical network edits must use the ports and identifiers returned by
  the MCP tools; never invent physical port names.
- Direct `.slx` archive/XML editing is a last resort and only valid when the
  user explicitly requests it.

If the full toolkit checkout is available, deeper compatibility references may
exist under `skill/*/references/`, but they are optional. The operational rules
in this file are the minimum required workflow for copied-skill use.
