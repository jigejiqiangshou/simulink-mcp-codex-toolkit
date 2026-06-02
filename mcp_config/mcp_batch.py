import argparse
import asyncio
import json
import sys
import traceback
from pathlib import Path
from typing import Any

import anyio
import httpx
from mcp import ClientSession
from mcp.client.sse import sse_client


SSE_URL = "http://host.docker.internal:8000/sse"


def create_no_proxy_http_client(
    headers: dict[str, str] | None = None,
    timeout: httpx.Timeout | None = None,
    auth: httpx.Auth | None = None,
) -> httpx.AsyncClient:
    kwargs: dict[str, Any] = {
        "follow_redirects": True,
        "trust_env": False,
        "timeout": timeout or httpx.Timeout(30.0, read=None),
    }
    if headers is not None:
        kwargs["headers"] = headers
    if auth is not None:
        kwargs["auth"] = auth
    return httpx.AsyncClient(**kwargs)


def _jsonify(obj: Any) -> Any:
    if hasattr(obj, "model_dump"):
        return obj.model_dump(mode="json")
    if isinstance(obj, list):
        return [_jsonify(item) for item in obj]
    if isinstance(obj, tuple):
        return [_jsonify(item) for item in obj]
    if isinstance(obj, dict):
        return {key: _jsonify(value) for key, value in obj.items()}
    return obj


async def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("batch_json")
    ns = parser.parse_args()
    calls = json.loads(Path(ns.batch_json).read_text(encoding="utf-8"))

    try:
        async with sse_client(
            SSE_URL, httpx_client_factory=create_no_proxy_http_client
        ) as (read_stream, write_stream):
            async with ClientSession(read_stream, write_stream) as session:
                init_result = await session.initialize()
                print(json.dumps({"init": _jsonify(init_result)}, ensure_ascii=False))
                sys.stdout.flush()

                for call in calls:
                    label = call.get("label") or call["tool"]
                    print(json.dumps({"begin": label}, ensure_ascii=False))
                    sys.stdout.flush()
                    result = await session.call_tool(call["tool"], call.get("args", {}))
                    print(json.dumps({"label": label, "result": _jsonify(result)}, ensure_ascii=False))
                    sys.stdout.flush()
    except httpx.HTTPError as exc:
        print(f"Network error while connecting to MCP SSE endpoint: {exc}")
        raise SystemExit(1) from exc
    except anyio.EndOfStream as exc:
        print(f"MCP SSE stream ended unexpectedly: {exc}")
        raise SystemExit(1) from exc
    except ExceptionGroup as exc:
        print(f"Unexpected MCP client error group with {len(exc.exceptions)} sub-error(s):")
        for index, sub_exc in enumerate(exc.exceptions, start=1):
            print(f"\nSub-error {index}: {type(sub_exc).__name__}: {sub_exc}")
            traceback.print_exception(sub_exc)
        raise SystemExit(1) from exc


if __name__ == "__main__":
    asyncio.run(main())

