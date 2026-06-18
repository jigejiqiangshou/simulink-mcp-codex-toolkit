# MCP Connection Troubleshooting

Classify failures by layer: client environment, gateway startup, sandbox
network, SSE protocol, MCP protocol, or MATLAB path/runtime.

## Client Environment

### `python` command is missing

Symptom:

```text
/bin/bash: line 1: python: command not found
```

Fix: probe the available interpreter and use it consistently:

```bash
PY=$(command -v python || command -v python3)
"$PY" --version
```

In many Debian/Ubuntu-style sandboxes, `python3` exists but `python` does not.

### Missing Python packages

Symptoms:

```text
ModuleNotFoundError: No module named 'mcp'
ModuleNotFoundError: No module named 'httpx'
```

Fix: from the repository root, run:

```bash
uv sync
```

Then rerun the client command with `uv run python ...`. If `uv` is unavailable,
install `clients/requirements.txt` in an isolated environment.

### `python -m venv` fails

Symptom:

```text
ensurepip is not available
```

This can leave a partial `.venv` directory behind. Remove the partial
environment before trying another setup path:

```bash
rm -rf .venv
```

Preferred fix: use the repo-managed `uv` environment from the repository root:

```bash
uv sync
```

If `uv sync` cannot create `.venv` in the current mounted workspace, use:

```bash
uv venv /tmp/simulink-mcp-toolkit-venv --python /usr/bin/python3
source /tmp/simulink-mcp-toolkit-venv/bin/activate
uv sync --active
```

A simpler alternative is:

```bash
export UV_PROJECT_ENVIRONMENT=/tmp/simulink-mcp-toolkit-uv
uv sync
```

Then rerun the client command with `uv run python ...`.

Fallback if `uv` is unavailable:

```bash
python3 -m venv /tmp/simulink-mcp-venv
/tmp/simulink-mcp-venv/bin/python -m pip install -r clients/requirements.txt
```

Avoid system-level `pip install` when Python is PEP 668 protected.

### PEP 668 blocks `pip --user`

Symptom:

```text
error: externally-managed-environment
```

Prefer the repo-managed `uv` environment first:

```bash
uv sync
```

If `uv` is unavailable, prefer an isolated environment with `venv` or
`virtualenv`. As a last-resort diagnostic-only fallback in a disposable
sandbox, install to the user site with:

```bash
python3 -m pip install --user --break-system-packages -r clients/requirements.txt
```

Do not use that fallback on a shared system Python unless the user accepts the
risk.

## Gateway Startup

### Gateway is not listening

Symptoms:

```text
tcp-closed
curl: (7) Failed to connect
```

Check the Windows gateway window. It must show:

```text
Listening on port <MCP_PORT>
SSE endpoint: http://localhost:<MCP_PORT>/sse
POST messages: http://localhost:<MCP_PORT>/message
```

If the firewall rule fails, rerun `StartMatlabMcp.bat` as Administrator. If the
gateway loops or exits, inspect the gateway window for `Child stderr` or
`Gateway exited`.

### Stale gateway or child process

Symptoms:

```text
SSE connection closed
Client disconnected
New clients hang during initialize
```

Fix: use `R` or `restart` in the main `StartMatlabMcp.bat` window. This
restarts the gateway and MCP server child process while preserving MATLAB when
possible.

## Sandbox Network and Proxy

### Proxy intercepts `host.docker.internal`

Symptoms:

```text
Blocked by network policy: domain localhost:8000
HTTP/1.1 403 Forbidden
```

Cause: `HTTP_PROXY` or `http_proxy` is set and `host.docker.internal` is not in
`NO_PROXY`.

Fix for diagnostics:

```bash
NO_PROXY=host.docker.internal,localhost,127.0.0.1 \
no_proxy=host.docker.internal,localhost,127.0.0.1 \
curl -v -H 'Accept: text/event-stream' http://host.docker.internal:8000/sse
```

The provided Python clients set `trust_env=False`, so they should not use proxy
variables.

If `curl -v` shows a request going through `gateway.docker.internal:3128` or
another proxy, that does not necessarily match Python client behavior. For raw
SSE diagnostics, prefer:

```bash
curl --noproxy '*' -v --max-time 8 -H 'Accept: text/event-stream' \
  http://host.docker.internal:8000/sse
```

### `host.docker.internal` resolves to an unusable address

Symptoms:

```text
getent hosts host.docker.internal
fe80::1 host.docker.internal
```

Some sandboxes resolve `host.docker.internal` to an IPv6 link-local address or
otherwise route it differently from Docker Desktop. Try the known local host
candidates before changing the Windows setup:

```text
http://host.docker.internal:8000/sse
http://localhost:8000/sse
http://127.0.0.1:8000/sse
```

If none work, ask the user for the Windows host IP and verify firewall access
to `<host-ip>:8000`.

### Host port not allowed by sandbox policy

Symptoms observed in this environment:

```text
tcp-open
Empty reply from server
RemoteProtocolError: Server disconnected without sending a response
```

Fix: allow outbound access to the Windows host port, for example:

```bash
sbx policy allow network <SANDBOX_NAME> localhost:8000
```

After the policy is correct, `/sse` should return `HTTP/1.1 200 OK` and emit an
`event: endpoint`.

## SSE Protocol

### Empty reply from `/sse`

Possible causes:

- sandbox network policy blocks the forwarded host port;
- request is going through a proxy;
- another process owns the port;
- gateway process started but immediately closes the connection due to child
  MCP server failure.

Checks:

```bash
timeout 5 bash -lc '</dev/tcp/host.docker.internal/8000' && echo tcp-open || echo tcp-closed
NO_PROXY=host.docker.internal,localhost,127.0.0.1 \
no_proxy=host.docker.internal,localhost,127.0.0.1 \
curl -v --max-time 8 -H 'Accept: text/event-stream' http://host.docker.internal:8000/sse
```

Healthy output includes:

```text
HTTP/1.1 200 OK
Content-Type: text/event-stream
event: endpoint
data: /message?sessionId=...
```

`GET /message` returning 404 is normal. `/message` is a POST endpoint used by
the SSE transport with a `sessionId`.

### `curl /sse` times out after printing events

Symptom:

```text
curl: (28) Operation timed out after 5000 milliseconds with ... bytes received
event: endpoint
data: /message?sessionId=...
```

This is usually healthy. SSE is a long-lived stream, so `curl --max-time` exits
with a timeout even after the gateway has proven it can emit the session
endpoint. Treat the check as successful when output includes:

```text
HTTP/1.1 200 OK
Content-Type: text/event-stream
event: endpoint
```

## MCP Protocol

### Initialize closes after SSE connects

Symptoms:

```text
McpError: Connection closed
peer closed connection without sending complete message body
```

Cause is usually below the SSE layer: MCP child process stderr, MATLAB session
not shared, invalid `tools.json`, or an interrupted previous call.

Fix:

- Read the Windows gateway window for `Child stderr` or `Child exited`.
- Restart via `R`/`restart`.
- Re-run `detect_matlab_toolboxes`.
- Then run a small `evaluate_matlab_code` before model operations.

### Reconnect failures after repeated one-shot calls

Some stdio-to-SSE bridges mishandle repeated sessions. This repository uses a
patched `supergateway_fixed`, but long-running or interrupted calls can still
leave state half-open.

Prevention:

- Prefer `clients/mcp_repl.py` for interactive work.
- Split long MATLAB simulations or parameter scans into smaller calls.
- Add MATLAB `fprintf` progress to long `evaluate_matlab_code` snippets.

### `BrokenResourceError` after listing tools

Symptom:

```text
anyio.BrokenResourceError
ExceptionGroup: unhandled errors in a TaskGroup
```

If the command already printed the expected tool names, this can be a shutdown
race in the Python SSE reader while the short-lived script is exiting. It does
not by itself mean MCP initialization failed. Confirm with:

```bash
python3 clients/mcp_call.py --url http://host.docker.internal:8000/sse detect_matlab_toolboxes
```

For sustained work, use `clients/mcp_repl.py` to keep one session open.

## MATLAB Paths

Symptom:

```text
path validation failed: \c\Users\... is not a valid absolute path
path validation failed: <YOUR_SIMULINK_PROJECT_DIR> is not a valid absolute path
```

Cause: Windows MATLAB received a sandbox/WSL style path or an unreplaced
example placeholder.

Fix: use JSON-safe Windows paths:

```text
C:/Users/<User>/<Project>
C:\\Users\\<User>\\<Project>
```

Do not pass `/c/Users/...` to MATLAB MCP tools.

Before running `examples/batch.example.json`, replace
`<YOUR_SIMULINK_PROJECT_DIR>` with a real Windows path. The first example call
can prove MCP connectivity, but the second call cannot pass until the
placeholder is replaced.
