import json
import traceback
from typing import Any

import anyio
import httpx


DEFAULT_SSE_URL = "http://host.docker.internal:8000/sse"


def add_url_argument(parser: Any) -> None:
    parser.add_argument(
        "--url",
        default=DEFAULT_SSE_URL,
        help=f"MCP SSE endpoint URL. Defaults to {DEFAULT_SSE_URL}",
    )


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


def jsonify(obj: Any) -> Any:
    if hasattr(obj, "model_dump"):
        return obj.model_dump(mode="json")
    if isinstance(obj, list):
        return [jsonify(item) for item in obj]
    if isinstance(obj, tuple):
        return [jsonify(item) for item in obj]
    if isinstance(obj, dict):
        return {key: jsonify(value) for key, value in obj.items()}
    return obj


def dumps(obj: Any, *, indent: int | None = None) -> str:
    return json.dumps(jsonify(obj), ensure_ascii=False, indent=indent)


def print_mcp_client_error(exc: BaseException) -> None:
    if isinstance(exc, httpx.HTTPError):
        print(f"Network error while connecting to MCP SSE endpoint: {exc}", flush=True)
        return
    if isinstance(exc, anyio.EndOfStream):
        print(f"MCP SSE stream ended unexpectedly: {exc}", flush=True)
        return
    if isinstance(exc, ExceptionGroup):
        print(
            f"Unexpected MCP client error group with {len(exc.exceptions)} sub-error(s):",
            flush=True,
        )
        for index, sub_exc in enumerate(exc.exceptions, start=1):
            print(f"\nSub-error {index}: {type(sub_exc).__name__}: {sub_exc}", flush=True)
            traceback.print_exception(sub_exc)
        return
    print(f"Unexpected MCP client error: {type(exc).__name__}: {exc}", flush=True)
