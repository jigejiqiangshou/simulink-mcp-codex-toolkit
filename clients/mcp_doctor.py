import argparse
import asyncio
import importlib.util
import os
import re
import sys
from dataclasses import dataclass
from typing import Any

from mcp_client_common import DEFAULT_SSE_URL, create_no_proxy_http_client, dumps


REQUIRED_PACKAGES = ("mcp", "httpx", "anyio")
SIMULINK_TOOLS = {
    "model_read",
    "model_edit",
    "model_query_params",
    "model_resolve_params",
}


@dataclass
class CheckResult:
    status: str
    name: str
    detail: str


class Doctor:
    def __init__(self) -> None:
        self.results: list[CheckResult] = []
        self.failed = False
        self.invalid = False

    def pass_(self, name: str, detail: str) -> None:
        self.results.append(CheckResult("PASS", name, detail))

    def warn(self, name: str, detail: str) -> None:
        self.results.append(CheckResult("WARN", name, detail))

    def fail(self, name: str, detail: str) -> None:
        self.failed = True
        self.results.append(CheckResult("FAIL", name, detail))

    def invalid_input(self, name: str, detail: str) -> None:
        self.invalid = True
        self.results.append(CheckResult("FAIL", name, detail))

    def print(self) -> None:
        for result in self.results:
            print(f"[{result.status}] {result.name}: {result.detail}", flush=True)

    def exit_code(self) -> int:
        if self.invalid:
            return 2
        if self.failed:
            return 1
        return 0


def package_missing(package: str) -> bool:
    return importlib.util.find_spec(package) is None


def check_dependencies(doctor: Doctor) -> bool:
    missing = [package for package in REQUIRED_PACKAGES if package_missing(package)]
    if missing:
        doctor.invalid_input(
            "python dependencies",
            "missing "
            + ", ".join(missing)
            + "; install with `python3 -m pip install -r clients/requirements.txt` "
            + "inside an isolated environment when possible",
        )
        return False
    doctor.pass_("python dependencies", "mcp, httpx, and anyio are importable")
    return True


def check_proxy_environment(doctor: Doctor, url: str) -> None:
    proxy_vars = {
        name: value
        for name, value in os.environ.items()
        if name.lower() in {"http_proxy", "https_proxy", "all_proxy"}
        and value
    }
    no_proxy = os.environ.get("NO_PROXY") or os.environ.get("no_proxy") or ""

    if not proxy_vars:
        doctor.pass_("proxy environment", "no HTTP proxy variables are set")
        return

    host = url.split("://", 1)[-1].split("/", 1)[0].split(":", 1)[0]
    if host in no_proxy or "*" in no_proxy:
        doctor.warn(
            "proxy environment",
            f"proxy variables are set, but {host!r} appears in NO_PROXY/no_proxy",
        )
    else:
        doctor.warn(
            "proxy environment",
            "proxy variables are set; Python clients use trust_env=False, but curl "
            f"diagnostics should use --noproxy '*' or include {host} in NO_PROXY",
        )


def validate_project_path(doctor: Doctor, project_path: str | None) -> bool:
    if not project_path:
        doctor.warn(
            "project path",
            "not provided; skipping evaluate_matlab_code project-path test",
        )
        return True

    if re.fullmatch(r"<[^>]+>", project_path):
        doctor.invalid_input(
            "project path",
            "placeholder value provided; use a real Windows path such as C:/Users/<User>/<Project>",
        )
        return False

    if project_path.startswith("/"):
        doctor.invalid_input(
            "project path",
            "sandbox/WSL path provided; MATLAB MCP needs a Windows path such as C:/Users/<User>/<Project>",
        )
        return False

    if not re.match(r"^[A-Za-z]:[\\/]", project_path):
        doctor.invalid_input(
            "project path",
            "path is not a Windows absolute path; use C:/Users/... or escaped C:\\\\Users\\\\...",
        )
        return False

    doctor.pass_("project path", "looks like a Windows absolute path")
    return True


async def check_raw_sse(doctor: Doctor, url: str, timeout: float) -> bool:
    import httpx

    try:
        async with create_no_proxy_http_client(
            headers={"Accept": "text/event-stream"},
            timeout=httpx.Timeout(timeout, read=timeout),
        ) as client:
            async with client.stream("GET", url) as response:
                content_type = response.headers.get("content-type", "")
                if response.status_code != 200:
                    doctor.fail(
                        "raw SSE",
                        f"expected HTTP 200 from {url}, got {response.status_code}",
                    )
                    return False
                if "text/event-stream" not in content_type:
                    doctor.fail(
                        "raw SSE",
                        f"expected text/event-stream, got {content_type or 'no content-type'}",
                    )
                    return False

                data_seen = False
                async for line in response.aiter_lines():
                    if line.startswith("event: endpoint"):
                        data_seen = True
                    if data_seen and line.startswith("data: "):
                        endpoint = line.removeprefix("data: ").strip()
                        doctor.pass_(
                            "raw SSE",
                            f"HTTP 200 text/event-stream with endpoint {endpoint}",
                        )
                        return True

                doctor.fail("raw SSE", "stream ended before endpoint event")
                return False
    except httpx.ReadTimeout:
        doctor.fail(
            "raw SSE",
            "timed out before receiving endpoint event; if curl times out after "
            "printing event: endpoint, that is healthy SSE, but this check did not see it",
        )
        return False
    except httpx.HTTPError as exc:
        doctor.fail("raw SSE", f"network error while connecting to {url}: {exc}")
        return False


async def check_mcp(doctor: Doctor, url: str, project_path: str | None) -> None:
    from mcp import ClientSession
    from mcp.client.sse import sse_client

    try:
        async with sse_client(
            url, httpx_client_factory=create_no_proxy_http_client
        ) as (read_stream, write_stream):
            async with ClientSession(read_stream, write_stream) as session:
                init_result = await session.initialize()
                server = init_result.serverInfo
                doctor.pass_(
                    "MCP initialize",
                    f"{server.name} {server.version}",
                )

                tools_result = await session.list_tools()
                tool_names = {tool.name for tool in tools_result.tools}
                if "detect_matlab_toolboxes" not in tool_names:
                    doctor.fail(
                        "MCP tools",
                        "detect_matlab_toolboxes is missing from server tool list",
                    )
                    return

                missing_simulink = sorted(SIMULINK_TOOLS - tool_names)
                if missing_simulink:
                    doctor.warn(
                        "Simulink tools",
                        "missing " + ", ".join(missing_simulink),
                    )
                else:
                    doctor.pass_(
                        "Simulink tools",
                        "model_read, model_edit, model_query_params, and model_resolve_params are available",
                    )

                result = await session.call_tool("detect_matlab_toolboxes", {})
                if result.isError:
                    doctor.fail(
                        "detect_matlab_toolboxes",
                        "tool returned isError=true: " + dumps(result.content),
                    )
                    return
                doctor.pass_(
                    "detect_matlab_toolboxes",
                    "MATLAB returned toolbox information",
                )

                if project_path:
                    code = (
                        "v = ver('MATLAB'); "
                        "fprintf('MATLAB %s ready. pwd=%s\\n', v.Release, pwd);"
                    )
                    eval_result = await session.call_tool(
                        "evaluate_matlab_code",
                        {"project_path": project_path, "code": code},
                    )
                    if eval_result.isError:
                        doctor.fail(
                            "evaluate_matlab_code",
                            "tool returned isError=true: " + dumps(eval_result.content),
                        )
                    else:
                        doctor.pass_(
                            "evaluate_matlab_code",
                            "MATLAB executed a small readiness snippet",
                        )
    except ExceptionGroup as exc:
        sub_errors = "; ".join(
            f"{type(sub).__name__}: {sub}" for sub in exc.exceptions
        )
        doctor.fail("MCP session", sub_errors)
    except BaseException as exc:
        doctor.fail("MCP session", f"{type(exc).__name__}: {exc}")


async def main() -> int:
    parser = argparse.ArgumentParser(
        description="Diagnose sandbox connectivity to the Windows MATLAB MCP SSE server."
    )
    parser.add_argument(
        "--url",
        default=DEFAULT_SSE_URL,
        help=f"MCP SSE endpoint URL. Defaults to {DEFAULT_SSE_URL}",
    )
    parser.add_argument(
        "--project-path",
        help="Optional Windows project path for an evaluate_matlab_code readiness test.",
    )
    parser.add_argument(
        "--timeout",
        type=float,
        default=8.0,
        help="Network timeout in seconds for raw SSE diagnostics. Defaults to 8.",
    )
    args = parser.parse_args()

    doctor = Doctor()
    dependencies_ok = check_dependencies(doctor)
    check_proxy_environment(doctor, args.url)
    path_ok = validate_project_path(doctor, args.project_path)

    if dependencies_ok and path_ok:
        await check_mcp(doctor, args.url, args.project_path)
        if doctor.failed:
            doctor.warn(
                "raw SSE fallback",
                "running raw SSE check after MCP failure; this creates a short-lived SSE session",
            )
            await check_raw_sse(doctor, args.url, args.timeout)

    doctor.print()
    return doctor.exit_code()


if __name__ == "__main__":
    raise SystemExit(asyncio.run(main()))
