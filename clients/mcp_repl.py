import argparse
import asyncio
import json
import sys

from mcp import ClientSession
from mcp.client.sse import sse_client

from mcp_client_common import (
    add_url_argument,
    create_no_proxy_http_client,
    dumps,
    print_mcp_client_error,
)


async def main() -> None:
    parser = argparse.ArgumentParser(
        description="Open one long-lived MCP SSE session and read tool calls as JSON lines."
    )
    add_url_argument(parser)
    ns = parser.parse_args()

    try:
        async with sse_client(
            ns.url, httpx_client_factory=create_no_proxy_http_client
        ) as (read_stream, write_stream):
            async with ClientSession(read_stream, write_stream) as session:
                init_result = await session.initialize()
                print(dumps({"ready": init_result}), flush=True)
                while True:
                    line = await asyncio.to_thread(sys.stdin.readline)
                    if line == "":
                        break
                    line = line.strip()
                    if not line:
                        continue
                    if line in {"exit", "quit"}:
                        break
                    try:
                        call = json.loads(line)
                        result = await session.call_tool(call["tool"], call.get("args", {}))
                        print(dumps({"id": call.get("id"), "result": result}), flush=True)
                    except Exception as exc:
                        print(dumps({"error": f"{type(exc).__name__}: {exc}"}), flush=True)
    except BaseException as exc:
        print_mcp_client_error(exc)
        raise SystemExit(1) from exc


if __name__ == "__main__":
    asyncio.run(main())
