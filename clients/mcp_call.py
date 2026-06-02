import argparse
import asyncio
import json

from mcp import ClientSession
from mcp.client.sse import sse_client

from mcp_client_common import (
    add_url_argument,
    create_no_proxy_http_client,
    dumps,
    print_mcp_client_error,
)


async def main() -> None:
    parser = argparse.ArgumentParser(description="Call one MCP tool over SSE and exit.")
    parser.add_argument("tool")
    parser.add_argument("--args", default="{}", help="JSON object passed as tool arguments.")
    add_url_argument(parser)
    ns = parser.parse_args()
    args = json.loads(ns.args)

    try:
        async with sse_client(
            ns.url, httpx_client_factory=create_no_proxy_http_client
        ) as (read_stream, write_stream):
            async with ClientSession(read_stream, write_stream) as session:
                await session.initialize()
                result = await session.call_tool(ns.tool, args)
                print(dumps(result, indent=2))
    except BaseException as exc:
        print_mcp_client_error(exc)
        raise SystemExit(1) from exc


if __name__ == "__main__":
    asyncio.run(main())
