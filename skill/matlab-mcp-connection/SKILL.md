---
name: matlab-mcp-connection
description: >-
  Use this skill to set up, verify, or troubleshoot MATLAB MCP connectivity for
  simulink_mcp_toolkit, including Windows host startup scripts, stdio-to-SSE
  gateway behavior, sandbox Python MCP clients, host.docker.internal access,
  proxy or network policy issues, and first MATLAB/Simulink MCP handshake tests.
---

# MATLAB MCP Connection

Use this compatibility skill for the connection layer before MATLAB or Simulink
work starts: configure the Windows host, start the SSE gateway, prepare sandbox
clients, verify MCP handshakes, and diagnose transport failures.

For the default end-to-end workflow, prefer `simulink-mcp-toolkit`, which routes
through this connection guidance and then continues into Simulink operation once
the doctor checks pass.

For already-connected model inspection, editing, simulation, and validation,
continue with the operation phase in `simulink-mcp-toolkit` or use
`simulink-mcp-operation` as the focused reference.

## Connection Boundary

This skill owns:

- `simulink_mcp_toolkit/scripts/ConfigureMatlabMcp.bat` and
  `StartMatlabMcp.bat` setup flow.
- `supergateway_fixed` stdio-to-SSE bridge checks.
- `clients/mcp_call.py`, `mcp_repl.py`, and `mcp_batch.py` client setup.
- Sandbox-to-host networking, proxy, and MCP handshake diagnosis.
- First read-only MCP tests such as `detect_matlab_toolboxes` and a small
  `evaluate_matlab_code` call.

This skill does not own Simulink model topology edits, block parameter tuning,
or simulation debugging after the connection is healthy.

## Standard Workflow

1. Inspect repository and host configuration facts before asking the user:
   check `README.md`, `scripts/config.bat`, startup scripts, client
   requirements, Node/Python availability, and the intended MCP port.
2. Prepare sandbox clients in an isolated Python environment. Do not install
   MCP dependencies into a PEP 668 protected system Python.
3. Ask the user to run Windows-host steps only when they cannot be performed
   from the sandbox: configuration, MATLAB startup, firewall approval, or
   gateway restart.
4. Validate the connection in layers:

```text
client --help
→ gateway --help
→ TCP reachability to host port
→ raw /sse event-stream check
→ detect_matlab_toolboxes
→ evaluate_matlab_code with a Windows project_path
```

5. Use `mcp_repl.py` for sustained agent work once the connection is proven.

Read [references/setup-and-verification.md](references/setup-and-verification.md)
for exact commands and setup order.

## Diagnostics Order

Classify failures by layer before changing anything:

- **Client environment**: missing `mcp`, `httpx`, `anyio`, broken venv, PEP 668,
  missing `ensurepip`.
- **Gateway startup**: no `Listening on port`, missing `/sse` or `/message`,
  bad `config.bat` paths, missing `tools.json`.
- **Network path**: TCP closed, proxy interception, `NO_PROXY` gaps, sandbox
  network policy not allowing `localhost:<MCP_PORT>`.
- **SSE protocol**: no `HTTP/1.1 200 OK`, no `event: endpoint`, empty reply, or
  incomplete chunked read.
- **MCP protocol**: initialize closes, tool call hangs, repeated reconnects, or
  MATLAB-side execution errors.

Read [references/troubleshooting.md](references/troubleshooting.md) for
symptoms, causes, and recovery steps.

## Failed Test Guidance

When a connection test fails, give the user the next concrete action:

- Missing or invalid host paths: run `scripts\ConfigureMatlabMcp.bat` on Windows
  and verify `MATLAB_EXE`, `MCP_SERVER`, `MCP_TOOLS`, and `MCP_PORT`.
- No `/sse` response or connection refused: run `scripts\StartMatlabMcp.bat` on
  Windows and wait for `Listening on port <MCP_PORT>`.
- Firewall rule failure: rerun `scripts\StartMatlabMcp.bat` as Administrator.
- Sandbox cannot reach the host port: allow `localhost:<MCP_PORT>` with the
  sandbox network policy command when available.
- SSE works but MCP initialize or tool calls fail: restart the gateway layer with
  `R` or `restart` in the `StartMatlabMcp.bat` window before changing client code.
- MATLAB execution fails: recheck the Simulink Agentic Toolkit `tools.json`,
  MATLAB session sharing, and Windows absolute `project_path`.

## Handoff To Operation Skills

The connection is healthy when:

- `/sse` returns `HTTP/1.1 200 OK` and emits `event: endpoint` with
  `/message?sessionId=...`.
- `detect_matlab_toolboxes` returns MATLAB/toolbox information.
- A small `evaluate_matlab_code` prints MATLAB version and `pwd`.
- Paths passed to MATLAB use Windows form such as `C:/Users/...`, not sandbox
  paths such as `/c/Users/...`.

After that, switch to MATLAB-only or Simulink operation guidance for the actual
engineering task.
