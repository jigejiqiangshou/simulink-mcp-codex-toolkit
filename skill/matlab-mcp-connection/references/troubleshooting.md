# MCP Connection Troubleshooting

Classify failures by layer: client environment, gateway startup, sandbox
network, SSE protocol, MCP protocol, or MATLAB path/runtime.

## Client Environment

### Missing Python packages

Symptoms:

```text
ModuleNotFoundError: No module named 'mcp'
ModuleNotFoundError: No module named 'httpx'
```

Fix: install `clients/requirements.txt` in an isolated environment.

### `python -m venv` fails

Symptom:

```text
ensurepip is not available
```

Fix if `uv` is available:

```bash
uv venv /tmp/simulink-mcp-venv --python /usr/bin/python3
uv pip install --python /tmp/simulink-mcp-venv/bin/python -r clients/requirements.txt
```

Avoid system-level `pip install` when Python is PEP 668 protected.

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

## MATLAB Paths

Symptom:

```text
path validation failed: \c\Users\... is not a valid absolute path
```

Cause: Windows MATLAB received a sandbox/WSL style path.

Fix: use JSON-safe Windows paths:

```text
C:/Users/<User>/<Project>
C:\\Users\\<User>\\<Project>
```

Do not pass `/c/Users/...` to MATLAB MCP tools.
