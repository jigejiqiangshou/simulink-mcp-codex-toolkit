import argparse
import asyncio
import json
import sys
from pathlib import Path

from mcp import ClientSession
from mcp.client.sse import sse_client

from mcp_client_common import (
    add_url_argument,
    create_no_proxy_http_client,
    dumps,
    print_mcp_client_error,
)


async def main() -> None:
    parser = argparse.ArgumentParser(description="Run a JSON batch of MCP tool calls.")
    parser.add_argument("batch_json")
    add_url_argument(parser)
    ns = parser.parse_args()
    calls = json.loads(Path(ns.batch_json).read_text(encoding="utf-8"))

    try:
        async with sse_client(
            ns.url, httpx_client_factory=create_no_proxy_http_client
        ) as (read_stream, write_stream):
            async with ClientSession(read_stream, write_stream) as session:
                init_result = await session.initialize()
                print(dumps({"init": init_result}))
                sys.stdout.flush()

                for call in calls:
                    label = call.get("label") or call["tool"]
                    print(dumps({"begin": label}))
                    sys.stdout.flush()
                    result = await session.call_tool(call["tool"], call.get("args", {}))
                    print(dumps({"label": label, "result": result}))
                    sys.stdout.flush()
    except BaseException as exc:
        print_mcp_client_error(exc)
        raise SystemExit(1) from exc


if __name__ == "__main__":
    asyncio.run(main())
