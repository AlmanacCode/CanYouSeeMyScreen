"""Native interactive permission bridges for the two headless readers."""
import asyncio
from dataclasses import asdict, is_dataclass
import json
import os
from pathlib import Path
import sys
import time


def write_event(kind, **fields):
    print(json.dumps({"kind": kind, "seconds": round(time.monotonic() - START, 3), **fields}, default=str), flush=True)


async def claude(model, prompt):
    from claude_agent_sdk import ClaudeAgentOptions, ClaudeSDKClient, PermissionResultAllow, PermissionResultDeny

    async def permission(name, arguments, context):
        allowed = name not in {"WebFetch", "WebSearch", "Agent", "AskUserQuestion"}
        write_event("approval", tool=name, arguments=arguments, accepted=allowed)
        return PermissionResultAllow() if allowed else PermissionResultDeny(message="The trial only uses local recording evidence.")

    options = ClaudeAgentOptions(
        cwd=Path.cwd(), cli_path=__import__("shutil").which("claude"), model=model,
        system_prompt={"type": "preset", "preset": "claude_code"},
        setting_sources=["project"], can_use_tool=permission, permission_mode="default",
        strict_mcp_config=True, max_buffer_size=64 * 1024 * 1024, stderr=lambda line: print(line, file=sys.stderr),
        disallowed_tools=["WebFetch", "WebSearch", "Agent"],
        extra_args={"no-session-persistence": None}, include_partial_messages=True,
    )
    async with ClaudeSDKClient(options) as client:
        await client.query(prompt)
        async for message in client.receive_response():
            write_event("claude", type=type(message).__name__, message=asdict(message) if is_dataclass(message) else str(message))


async def codex(model, prompt):
    server = await asyncio.create_subprocess_exec(
        "codex", "app-server", "--listen", "stdio://",
        stdin=asyncio.subprocess.PIPE, stdout=asyncio.subprocess.PIPE, limit=64 * 1024 * 1024,
    )

    async def send(message):
        write_event("codex_send", message=message)
        server.stdin.write((json.dumps(message) + "\n").encode())
        await server.stdin.drain()

    waiting_for_person = False
    try:
        await send({"id": 1, "method": "initialize", "params": {"clientInfo": {"name": "cysms_bench", "version": "1"}}})
        while line := await server.stdout.readline():
            try:
                message = json.loads(line)
            except ValueError:
                write_event("invalid", text=line.decode(errors="replace"))
                continue
            write_event("codex", message=message)
            method, identity = message.get("method"), message.get("id")
            if "error" in message and identity in {1, 2, 3}:
                raise RuntimeError(message["error"])
            if identity == 1 and method is None:
                await send({"method": "initialized"})
                await send({"id": 2, "method": "thread/start", "params": {
                    "model": model, "cwd": str(Path.cwd()), "approvalPolicy": "on-request",
                    "sandbox": "workspace-write", "ephemeral": False,
                }})
            elif identity == 2 and method is None:
                thread_id = message["result"]["thread"]["id"]
                await send({"id": 3, "method": "turn/start", "params": {
                    "threadId": thread_id, "input": [{"type": "text", "text": prompt}],
                }})
            elif method == "item/completed":
                item = message["params"].get("item", {})
                if item.get("type") == "agentMessage":
                    text = item.get("text", "")
                    if "?" in text or "waiting for" in text.lower():
                        waiting_for_person = True
            elif method == "item/started":
                item = message["params"].get("item", {})
                if item.get("type") == "sleep" and waiting_for_person:
                    write_event("clarification", reason="The agent asked a question and is waiting for a reply.")
                    break
            elif method == "turn/completed":
                break
            elif method and identity is not None:
                if method in {"item/commandExecution/requestApproval", "item/fileChange/requestApproval"}:
                    params = message["params"]
                    allowed = not params.get("networkApprovalContext")
                    write_event("approval", tool=method, arguments=params, accepted=allowed)
                    await send({"id": identity, "result": {"decision": "accept" if allowed else "decline"}})
                elif method == "item/permissions/requestApproval":
                    write_event("approval", tool=method, arguments=message["params"], accepted=False)
                    await send({"id": identity, "result": {"permissions": {}, "scope": "turn"}})
                else:
                    await send({"id": identity, "error": {"code": -32601, "message": "Unavailable in trial"}})
    finally:
        try:
            server.terminate()
        except ProcessLookupError:
            pass
        await server.wait()


async def gemini(model, prompt):
    args = ["gemini", "--skip-trust", "--extensions", "none", "--output-format", "stream-json", "-p", prompt]
    if model != "default":
        args[1:1] = ["-m", model]
    child = await asyncio.create_subprocess_exec(
        *args, stdout=asyncio.subprocess.PIPE, stdin=asyncio.subprocess.DEVNULL, limit=64 * 1024 * 1024,
    )
    while line := await child.stdout.readline():
        try:
            body = json.loads(line)
        except ValueError:
            continue
        if body.get("type") == "tool_result" and body.get("status") != "success":
            message = str(body.get("error", {}))
            if "approval" in message.lower() or "permission" in message.lower():
                write_event("approval", tool="gemini tool", arguments=body, accepted=False)
        write_event("gemini", message=body)
    code = await child.wait()
    if code:
        sys.exit(code)


async def agy(model, prompt):
    state = Path(os.environ["CYSMS_AGY_STATE"])
    args = [
        "agy", "acp", "--gemini-dir", str(state), "--disable-telemetry",
        "--log-file", str(state / "acp.log"),
    ]
    if recording := os.environ.get("CYSMS_RECORDING_DIR"):
        args.extend(["--add-dir", recording])
    server = await asyncio.create_subprocess_exec(
        *args, stdin=asyncio.subprocess.PIPE, stdout=asyncio.subprocess.PIPE, limit=64 * 1024 * 1024,
    )

    async def send(**message):
        payload = {"jsonrpc": "2.0", **message}
        write_event("agy_send", message=payload)
        server.stdin.write((json.dumps(payload) + "\n").encode())
        await server.stdin.drain()

    session = None
    try:
        await send(id=1, method="initialize", params={"protocolVersion": 1, "clientCapabilities": {},
                                                     "clientInfo": {"name": "cysms_bench", "version": "1"}})
        while line := await server.stdout.readline():
            try:
                body = json.loads(line)
            except ValueError:
                write_event("invalid", text=line.decode(errors="replace"))
                continue
            write_event("agy", message=body)
            identity, method = body.get("id"), body.get("method")
            if "error" in body and identity in {1, 2, 3, 4}:
                raise RuntimeError(body["error"])
            if identity == 1 and not method:
                await send(id=2, method="session/new", params={"cwd": str(Path.cwd()), "mcpServers": []})
            elif identity == 2 and not method:
                session = body["result"]["sessionId"]
                model_option = next((option for option in body["result"].get("configOptions", [])
                                     if option.get("id") == "model"), None)
                if model_option:
                    await send(id=3, method="session/set_config_option", params={
                        "sessionId": session, "configId": "model", "value": model})
                else:
                    await send(id=3, method="session/set_model", params={"sessionId": session, "modelId": model})
            elif identity == 3 and not method:
                await send(id=4, method="session/prompt", params={
                    "sessionId": session, "prompt": [{"type": "text", "text": prompt}]})
            elif identity == 4 and not method:
                break
            elif method == "session/request_permission":
                params = body["params"]
                once = next((item["optionId"] for item in params.get("options", []) if item["kind"] == "allow_once"), None)
                tool_call = params.get("toolCall", {})
                selected = once if tool_call.get("kind") not in {"fetch", "search"} else None
                write_event("approval", tool=tool_call.get("title", method), arguments=params, accepted=bool(selected))
                outcome = {"outcome": "selected", "optionId": selected} if selected else {"outcome": "cancelled"}
                await send(id=identity, result={"outcome": outcome})
            elif method and identity is not None:
                await send(id=identity, error={"code": -32601, "message": "Unavailable in trial"})
    finally:
        try:
            server.terminate()
        except ProcessLookupError:
            pass
        await server.wait()


if __name__ == "__main__":
    START = time.monotonic()
    provider, model = sys.argv[1:3]
    asyncio.run({"claude": claude, "codex": codex, "gemini": gemini, "agy": agy}[provider](model, sys.stdin.read()))
