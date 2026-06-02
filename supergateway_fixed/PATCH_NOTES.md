# Patch Notes

This directory is based on `supergateway` 3.4.3.

The local patch changes stdio-to-SSE behavior so each SSE session owns its own
MCP server/protocol, SSE transport, and stdio child process. This avoids the
`Already connected to a transport. Call close() before connecting to a new
transport` failure when a second SSE client connects after the first client
disconnects.

The original project is licensed under MIT. The original copyright notice is
preserved in `LICENSE`.
