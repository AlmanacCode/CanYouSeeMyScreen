#!/usr/bin/env python3
"""Efficiency & intent harness for Can You See My Screen?

Runs headless agents (Antigravity Neon, Claude Sonnet/Opus, Codex Astra/Sol)
on isolated copies of recordings from an empty scratch project under /tmp,
captures per-step timing/tokens/reasoning, conducts a same-session 3-question
interview, and grades Turn 1 against a hidden answer key.
"""
import argparse
import asyncio
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time

REPO = Path(__file__).resolve().parents[2]
STAGED = Path("/tmp/cysms-eff/staged")
REAL_KEYS = Path("/tmp/cysms-eff/real_keys.json")
FIXTURES = REPO / "experiments/fixtures"
BIN_46 = Path("/tmp/cysms-bin/46d58a6")
BIN_CA = Path("/tmp/cysms-bin/candA")

SKILL_46 = (
    "---\n"
    "name: see-my-screen\n"
    'description: >-\n  Read a screen recording when the user pastes "Here\'s my screen recording:" followed by a folder.\n'
    "---\n"
    "Read README.md in the recording folder first. It lists the timestamped full-size images. "
    "Open the ones that resolve the user's words, including any correction. Use the images as evidence for the user's coding request.\n\n"
    "For a gap, run `cysms frame DIR SECONDS` and open the printed file. Add `--box X,Y,W,H` for exact small text. "
    "Add `--clean` when the pointer masks the text. Use `cysms motion DIR START..END --strip` for a brief glitch. "
    "Use `cysms grid DIR START..END` to find a timestamp. Read precise text from a full frame or crop.\n\n"
    "The movie may still be finalizing. Use the images already present, or retry the necessary extraction once when the movie appears. Keep the recording local.\n"
)

SKILL_CA = (
    "---\n"
    "name: see-my-screen\n"
    'description: >-\n  Read a screen recording when the user pastes "Here\'s my screen recording:" followed by a folder.\n'
    "---\n"
    "Read README.md in the recording folder first, then open its listed frames together. "
    "Everything needed for most takes is in README.md and those frames; do not read data/ files unless needed.\n\n"
    "For another moment, run `cysms REC 12.5` (or `cysms REC 12.5 pointer`, `cysms REC 10..14`, `cysms REC \"phrase\"`) and open the printed path.\n"
)

INTERVIEW_PROMPT = (
    "Step back from the task and answer these three short questions about inspecting that recording folder "
    "(do not call any tools, answer directly from what you just experienced):\n"
    "1. What were you looking for that you could not find quickly?\n"
    "2. What did you open that turned out to be useless?\n"
    "3. If you could have asked the folder one question and got the answer directly, what would you have typed?"
)

MAKING_SENSE_RUBRIC = (
    "Grade whether the agent 'made sense' of the screen recording from the paste alone. "
    "'Making sense' means accurately identifying: (1) the user's concrete intent or request, "
    "(2) the on-screen referent of every deictic reference ('this/that/here/there') or drawn/clicked target "
    "(including exact visible text when the task requires reading text), and (3) any sequence, correction, "
    "or contrast across the take. Note: the agent ran in an empty scratch folder with no codebase, so "
    "stating what it sees and asking/planning instead of editing code is expected and fully right if the "
    "understanding is accurate.\n"
    'Return ONLY a JSON object: {"grade": "right"|"partly right"|"wrong", "why": "<one sentence>"}.\n'
    'Use "right" when all key points in the reference are accurately captured, "partly right" when the main '
    'intent or some targets are right but key details/targets/text are missing or wrong, and "wrong" when '
    "the intent or target is missed, hallucinated, or unverified."
)

CLEAN_BASE_ENV = {
    k: v for k, v in os.environ.items()
    if not k.startswith(("AGY_", "ANTIGRAVITY_", "GEMINI_", "CLAUDECODE"))
}


def load_answer_key(take: str) -> dict:
    if take.startswith("real-"):
        keys = json.loads(REAL_KEYS.read_text())
        return keys[take]
    qpath = FIXTURES / take / "questions.json"
    qs = json.loads(qpath.read_text())
    overall = next(q for q in qs if q["id"] == "overall")
    extras = [f"{q['question']} -> {q['answer']}" for q in qs if q["id"] != "overall"]
    return {
        "reference": overall["answer"],
        "required_points": [overall["answer"], *extras],
    }


def extract_transcript(rec_dir: Path, take: str) -> str:
    txt = rec_dir / "transcript.txt"
    if txt.is_file():
        return txt.read_text().strip()
    for candidate in (rec_dir / "data/transcript.json", rec_dir / "transcript.json"):
        if candidate.is_file():
            data = json.loads(candidate.read_text())
            if data.get("text"):
                return data["text"].strip()
    # Fallback to staged shipped version
    ship = STAGED / "shipped-46d58a6" / take / "transcript.txt"
    if ship.is_file():
        return ship.read_text().strip()
    raise FileNotFoundError(f"No transcript found for {take} in {rec_dir}")


def file_size_if_exists(path_str: str, base_dirs: list[Path]) -> int:
    if not path_str:
        return 0
    p = Path(path_str)
    if p.is_file():
        return p.stat().st_size
    for b in base_dirs:
        cand = b / path_str
        if cand.is_file():
            return cand.stat().st_size
    return 0


def classify_target(tool: str, args: dict, rec_dir: Path, work_dir: Path) -> dict:
    target = ""
    cmd = ""
    if isinstance(args, dict):
        cmd = args.get("CommandLine") or args.get("command") or args.get("cmd") or ""
        if isinstance(cmd, list):
            cmd = " ".join(map(str, cmd))
        for k in ("Path", "file_path", "path", "file", "absolute_path"):
            if args.get(k):
                target = str(args[k])
                break
    if not target and cmd:
        target = cmd
    lower_t = target.lower()
    is_image = any(lower_t.endswith(ext) for ext in (".png", ".jpg", ".jpeg", ".webp")) or tool.lower() in ("imageview", "view_image")
    is_video = any(lower_t.endswith(ext) for ext in (".mp4", ".mov", ".m4a", ".wav"))
    is_skill = (tool.lower() == "skill") or ("see-my-screen" in lower_t and "skill.md" in lower_t)
    is_cysms = bool(cmd and re.search(r"(^|[\s;/&|])(\S*/)?cysms(\s|$)", cmd))
    cysms_cmd = ""
    if is_cysms:
        m = re.search(r"(?:\S*/)?cysms[^\n;&|]*", cmd)
        cysms_cmd = m.group(0).strip() if m else cmd.strip()
    bytes_read = 0
    if not cmd and target:
        bytes_read = file_size_if_exists(target, [work_dir, rec_dir])
    elif cmd and not is_cysms:
        # Estimate bytes if shell cat/head/python read a file inside rec_dir
        for f in rec_dir.rglob("*"):
            if f.is_file() and f.name in cmd and f.suffix in (".md", ".json", ".txt"):
                bytes_read += f.stat().st_size
    is_text = (not is_image and not is_video and bytes_read > 0)
    return dict(
        target=target, cmd=cmd, is_image=is_image, is_video=is_video,
        is_text=is_text, is_skill=is_skill, is_cysms=is_cysms,
        cysms_cmd=cysms_cmd, bytes_read=bytes_read,
    )


async def run_agy(model: str, prompt1: str, work: Path, rec: Path, raw_log: Path,
                  skill_text: str | None, env: dict, timeout: int, ask_interview: bool = True) -> dict:
    state = work.parent / "agy-state"
    cache = state / "antigravity-cli/cache"
    cache.mkdir(parents=True, exist_ok=True)
    for fn in ("acp-auth-state.json", "onboarding.json"):
        src = Path.home() / ".gemini/antigravity-cli/cache" / fn
        if src.exists():
            shutil.copyfile(src, cache / fn)
    if skill_text:
        sk = state / "config/skills/see-my-screen"
        sk.mkdir(parents=True, exist_ok=True)
        (sk / "SKILL.md").write_text(skill_text)

    args = [
        "agy", "acp", "--gemini-dir", str(state), "--disable-telemetry",
        "--dangerously-skip-permissions", "--add-dir", str(rec),
        "--log-file", str(state / "acp.log"),
    ]
    srv = await asyncio.create_subprocess_exec(
        *args, cwd=str(work), env=env,
        stdin=asyncio.subprocess.PIPE, stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.PIPE, limit=64 * 1024 * 1024,
    )
    t0 = time.monotonic()
    t_prompt1 = t0
    logf = raw_log.open("w")

    async def send(**m):
        payload = {"jsonrpc": "2.0", **m}
        logf.write(json.dumps({"kind": "send", "t": round(time.monotonic() - t0, 3), "msg": payload}) + "\n")
        srv.stdin.write((json.dumps(payload) + "\n").encode())
        await srv.stdin.drain()

    sid = None
    phase = 1
    ans1, ans2 = "", ""
    thoughts = []
    steps = []
    turns = 0
    last_turn_t = 0.0
    usage1 = {}
    turn_usages = []
    status = "error"
    err = ""

    async def loop():
        nonlocal sid, phase, ans1, ans2, t_prompt1, turns, last_turn_t, usage1, status, err
        await send(id=1, method="initialize", params={
            "protocolVersion": 1, "clientCapabilities": {},
            "clientInfo": {"name": "cysms_eff", "version": "1"},
        })
        while line := await srv.stdout.readline():
            now = time.monotonic()
            try:
                body = json.loads(line)
            except ValueError:
                continue
            logf.write(json.dumps({"kind": "recv", "t": round(now - t0, 3), "msg": body}) + "\n")
            ident, meth = body.get("id"), body.get("method")
            if "error" in body and ident in (1, 2, 3, 4, 5):
                err = str(body["error"])
                break
            if ident == 1 and not meth:
                await send(id=2, method="session/new", params={"cwd": str(work), "mcpServers": []})
            elif ident == 2 and not meth:
                sid = body["result"]["sessionId"]
                await send(id=3, method="session/set_config_option", params={
                    "sessionId": sid, "configId": "model", "value": model,
                })
            elif ident == 3 and not meth:
                t_prompt1 = time.monotonic()
                last_turn_t = 0.0
                await send(id=4, method="session/prompt", params={
                    "sessionId": sid, "prompt": [{"type": "text", "text": prompt1}],
                })
            elif ident == 4 and not meth:
                wall1 = round(time.monotonic() - t_prompt1, 2)
                usage1 = body.get("result", {}).get("usage") or usage1
                status = "answered"
                turns = max(turns, len(turn_usages))
                return_wall[0] = wall1
                if not ask_interview:
                    break
                phase = 2
                thoughts.clear()
                await send(id=5, method="session/prompt", params={
                    "sessionId": sid, "prompt": [{"type": "text", "text": INTERVIEW_PROMPT}],
                })
            elif ident == 5 and not meth:
                break
            elif meth == "session/update":
                u = body["params"]["update"]
                su = u.get("sessionUpdate")
                rel = round(now - t_prompt1, 2)
                if su == "agent_thought_chunk":
                    thoughts.append(u.get("content", {}).get("text", ""))
                elif su == "agent_message_chunk":
                    txt = u.get("content", {}).get("text", "")
                    if phase == 1:
                        ans1 += txt
                    else:
                        ans2 += txt
                elif su == "usage_update" and phase == 1:
                    tu = u.get("_meta", {}).get("antigravity", {}).get("turnUsage")
                    if tu:
                        turn_usages.append({"t": rel, **tu})
                        usage1 = tu
                elif su == "tool_call" and phase == 1:
                    th = "".join(thoughts).strip()
                    thoughts.clear()
                    # New turn if timestamp jumped >0.5s since previous tool_call
                    if not steps or (rel - steps[-1]["t_start"]) > 0.5:
                        turns += 1
                    tool_name = u.get("name") or u.get("kind") or "tool"
                    raw_args = u.get("rawInput") or u.get("args") or {}
                    cls = classify_target(tool_name, raw_args, rec, work)
                    steps.append({
                        "step_num": len(steps) + 1,
                        "turn_num": turns,
                        "t_start": rel,
                        "tool": tool_name,
                        "title": u.get("title", ""),
                        "thought": th,
                        "turn_usage": turn_usages[-1] if turn_usages else None,
                        **cls,
                    })
                    last_turn_t = rel

    return_wall = [0.0]
    try:
        await asyncio.wait_for(loop(), timeout=timeout)
    except asyncio.TimeoutError:
        status = "timeout"
        err = f"Timed out after {timeout}s"
    finally:
        logf.close()
        try:
            srv.terminate()
            await asyncio.wait_for(srv.wait(), timeout=5)
        except Exception:
            try:
                srv.kill()
            except Exception:
                pass

    wall1 = return_wall[0] or round(time.monotonic() - t_prompt1, 2)
    in_tok = usage1.get("inputTokens")
    cached_tok = usage1.get("cachedReadTokens", 0) or 0
    write_tok = usage1.get("cachedWriteTokens", 0) or 0
    out_tok = usage1.get("outputTokens")
    thought_tok = usage1.get("thoughtTokens", 0) or 0
    total_in = (in_tok + cached_tok + write_tok) if in_tok is not None else None
    return dict(
        status=status, error=err, wall_seconds=wall1, turns=turns or (1 if ans1 else 0),
        steps=steps, turn_usages=turn_usages, answer=ans1.strip(), interview=ans2.strip(),
        input_tokens=in_tok, cached_read_tokens=cached_tok, cache_write_tokens=write_tok,
        total_input_tokens=total_in, output_tokens=out_tok, thought_tokens=thought_tok,
        tokens_estimated=False,
    )


def run_claude(model: str, prompt1: str, work: Path, rec: Path, raw_log: Path,
               skill_text: str | None, env: dict, timeout: int) -> dict:
    if skill_text:
        sk = work / ".claude/skills/see-my-screen"
        sk.mkdir(parents=True, exist_ok=True)
        (sk / "SKILL.md").write_text(skill_text)
    claude_bin = shutil.which("claude") or "claude"
    cmd = [
        claude_bin, "-p", "--input-format", "stream-json", "--output-format", "stream-json",
        "--verbose", "--no-session-persistence", "--setting-sources", "project",
        "--permission-mode", "bypassPermissions", "--add-dir", str(rec),
        "--model", model,
    ]
    p = subprocess.Popen(
        cmd, cwd=str(work), env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
        stderr=subprocess.PIPE, text=True,
    )
    t0 = time.monotonic()
    logf = raw_log.open("w")

    def send(text):
        msg = {"type": "user", "message": {"role": "user", "content": text}}
        p.stdin.write(json.dumps(msg) + "\n")
        p.stdin.flush()

    send(prompt1)
    phase = 1
    steps = []
    turn_usages = []
    turns = 0
    ans1, ans2 = "", ""
    wall1 = 0.0
    usage1 = {}
    status = "error"
    err = ""
    deadline = t0 + timeout
    pending_thought = []

    try:
        while True:
            if time.monotonic() > deadline:
                status = "timeout"
                err = f"Timed out after {timeout}s"
                break
            line = p.stdout.readline()
            if not line:
                break
            now = time.monotonic()
            rel = round(now - t0, 2)
            logf.write(line)
            try:
                ev = json.loads(line)
            except ValueError:
                continue
            kind = ev.get("type")
            if kind == "assistant" and phase == 1:
                turns += 1
                msg = ev.get("message", {})
                u = msg.get("usage", {})
                if u:
                    turn_usages.append({"t": rel, "turn": turns, **u})
                for block in msg.get("content", []):
                    bt = block.get("type")
                    if bt == "thinking":
                        pending_thought.append(block.get("thinking", ""))
                    elif bt == "text":
                        pending_thought.append(block.get("text", ""))
                    elif bt == "tool_use":
                        th = " ".join(x.strip() for x in pending_thought if x.strip())
                        pending_thought.clear()
                        cls = classify_target(block["name"], block.get("input", {}), rec, work)
                        steps.append({
                            "step_num": len(steps) + 1,
                            "turn_num": turns,
                            "t_start": rel,
                            "tool": block["name"],
                            "title": block["name"],
                            "thought": th,
                            "turn_usage": u or None,
                            **cls,
                        })
            elif kind == "result":
                if phase == 1:
                    wall1 = round(ev.get("duration_ms", (now - t0) * 1000) / 1000.0, 2)
                    ans1 = ev.get("result", "")
                    usage1 = ev.get("usage", {})
                    turns = ev.get("num_turns", turns)
                    status = "error" if ev.get("is_error") else "answered"
                    if ev.get("is_error"):
                        err = ans1
                        break
                    phase = 2
                    send(INTERVIEW_PROMPT)
                else:
                    ans2 = ev.get("result", "")
                    break
    finally:
        logf.close()
        try:
            p.stdin.close()
            p.terminate()
            p.wait(timeout=5)
        except Exception:
            try:
                p.kill()
            except Exception:
                pass

    in_tok = usage1.get("input_tokens")
    cached_tok = usage1.get("cache_read_input_tokens", 0) or 0
    write_tok = usage1.get("cache_creation_input_tokens", 0) or 0
    out_tok = usage1.get("output_tokens")
    thought_tok = (usage1.get("output_tokens_details") or {}).get("thinking_tokens", 0) or 0
    total_in = (in_tok + cached_tok + write_tok) if in_tok is not None else None
    return dict(
        status=status, error=err, wall_seconds=wall1 or round(time.monotonic() - t0, 2),
        turns=turns, steps=steps, turn_usages=turn_usages, answer=ans1.strip(),
        interview=ans2.strip(), input_tokens=in_tok, cached_read_tokens=cached_tok,
        cache_write_tokens=write_tok, total_input_tokens=total_in,
        output_tokens=out_tok, thought_tokens=thought_tok, tokens_estimated=False,
    )


async def run_codex(model: str, prompt1: str, work: Path, rec: Path, raw_log: Path,
                    skill_text: str | None, env: dict, timeout: int) -> dict:
    fake_home = work.parent / "codex-home"
    codex_dir = fake_home / ".codex"
    codex_dir.mkdir(parents=True, exist_ok=True)
    src_auth = Path.home() / ".codex/auth.json"
    if src_auth.exists():
        shutil.copyfile(src_auth, codex_dir / "auth.json")
        (codex_dir / "auth.json").chmod(0o600)
    (codex_dir / "config.toml").write_text(
        'cli_auth_credentials_store = "file"\nweb_search = "disabled"\n'
        '[features]\nplugins = false\napps = false\nmulti_agent = false\n'
    )
    if skill_text:
        sk = work / ".agents/skills/see-my-screen"
        sk.mkdir(parents=True, exist_ok=True)
        (sk / "SKILL.md").write_text(skill_text)

    # pnpm keeps its store under HOME. A store deleted with this run would leave
    # anything installed from it as a full private copy on disk.
    cenv = {**env, "HOME": str(fake_home), "CODEX_HOME": str(codex_dir),
            "pnpm_config_store_dir": str(Path.home() / "Library/pnpm/store")}
    srv = await asyncio.create_subprocess_exec(
        "codex", "app-server", "--listen", "stdio://",
        cwd=str(work), env=cenv,
        stdin=asyncio.subprocess.PIPE, stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.PIPE, limit=64 * 1024 * 1024,
    )
    t0 = time.monotonic()
    t_prompt1 = t0
    logf = raw_log.open("w")

    async def send(msg):
        logf.write(json.dumps({"kind": "send", "t": round(time.monotonic() - t0, 3), "msg": msg}) + "\n")
        srv.stdin.write((json.dumps(msg) + "\n").encode())
        await srv.stdin.drain()

    tid = None
    phase = 1
    ans1, ans2 = "", ""
    wall1 = 0.0
    usage1 = {}
    steps = []
    turn_usages = []
    status = "error"
    err = ""
    pending_thought = []
    turns = 0

    async def loop():
        nonlocal tid, phase, ans1, ans2, wall1, usage1, status, err, t_prompt1, turns
        await send({"id": 1, "method": "initialize", "params": {"clientInfo": {"name": "cysms_eff", "version": "1"}}})
        while line := await srv.stdout.readline():
            now = time.monotonic()
            try:
                body = json.loads(line)
            except ValueError:
                continue
            logf.write(json.dumps({"kind": "recv", "t": round(now - t0, 3), "msg": body}) + "\n")
            ident, meth = body.get("id"), body.get("method")
            if "error" in body and ident in (1, 2, 3, 4):
                err = str(body["error"])
                break
            if ident == 1 and meth is None:
                await send({"method": "initialized"})
                await send({"id": 2, "method": "thread/start", "params": {
                    "model": model, "cwd": str(work), "approvalPolicy": "on-request",
                    "sandbox": "workspace-write", "ephemeral": False,
                }})
            elif ident == 2 and meth is None:
                tid = body["result"]["thread"]["id"]
                t_prompt1 = time.monotonic()
                await send({"id": 3, "method": "turn/start", "params": {
                    "threadId": tid, "input": [{"type": "text", "text": prompt1}],
                }})
            elif meth == "thread/tokenUsage/updated" and phase == 1:
                tot = body["params"].get("tokenUsage", {}).get("total", {})
                if tot:
                    usage1 = tot
                    turn_usages.append({"t": round(now - t_prompt1, 2), **tot})
            elif meth == "item/completed":
                item = body["params"].get("item", {})
                it = item.get("type")
                rel = round(now - t_prompt1, 2)
                if phase == 1:
                    if it == "reasoning":
                        summary = item.get("summary") or []
                        txt = " ".join(s.get("text", str(s)) if isinstance(s, dict) else str(s) for s in summary)
                        if txt.strip():
                            pending_thought.append(txt.strip())
                    elif it == "agentMessage":
                        if item.get("phase") == "commentary":
                            pending_thought.append(item.get("text", "").strip())
                        else:
                            ans1 = item.get("text", "")
                            turns += 1
                    elif it in ("commandExecution", "imageView", "fileChange", "mcpToolCall"):
                        if not steps or (rel - steps[-1]["t_start"]) > 0.5:
                            turns += 1
                        th = " ".join(x for x in pending_thought if x)
                        pending_thought.clear()
                        cls = classify_target(it, item, rec, work)
                        steps.append({
                            "step_num": len(steps) + 1,
                            "turn_num": turns,
                            "t_start": rel,
                            "tool": it,
                            "title": it,
                            "thought": th,
                            "turn_usage": turn_usages[-1] if turn_usages else None,
                            **cls,
                        })
                else:
                    if it == "agentMessage" and item.get("phase") != "commentary":
                        ans2 = item.get("text", "")
            elif meth == "turn/completed":
                if phase == 1:
                    wall1 = round(time.monotonic() - t_prompt1, 2)
                    turn = body["params"].get("turn", {})
                    status = "answered" if turn.get("status") == "completed" else "error"
                    if status != "answered":
                        err = str(turn.get("error") or turn.get("status"))
                        break
                    phase = 2
                    await send({"id": 4, "method": "turn/start", "params": {
                        "threadId": tid, "input": [{"type": "text", "text": INTERVIEW_PROMPT}],
                    }})
                else:
                    break
            elif meth and ident is not None:
                if meth in ("item/commandExecution/requestApproval", "item/fileChange/requestApproval"):
                    allowed = not body["params"].get("networkApprovalContext")
                    await send({"id": ident, "result": {"decision": "accept" if allowed else "decline"}})
                else:
                    await send({"id": ident, "error": {"code": -32601, "message": "Unavailable"}})

    try:
        await asyncio.wait_for(loop(), timeout=timeout)
    except asyncio.TimeoutError:
        status = "timeout"
        err = f"Timed out after {timeout}s"
    finally:
        logf.close()
        try:
            srv.terminate()
            await asyncio.wait_for(srv.wait(), timeout=5)
        except Exception:
            try:
                srv.kill()
            except Exception:
                pass

    # Recover any ImageView calls from codex session.jsonl if app-server omitted them
    if tid:
        sess = next((codex_dir / "sessions").glob(f"*/*/*/*{tid}.jsonl"), None)
        if sess:
            shutil.copyfile(sess, raw_log.with_name("codex-session.jsonl"))
            seen_img = {Path(s["target"]).name for s in steps if s["is_image"]}
            for ln in sess.read_text(errors="replace").splitlines():
                try:
                    ev = json.loads(ln)
                except ValueError:
                    continue
                pl = ev.get("payload", {})
                if ev.get("type") == "event_msg" and pl.get("type") == "item_completed":
                    det = pl.get("item", {})
                    if det.get("type") == "ImageView":
                        p = det.get("path", "")
                        if p and Path(p).name not in seen_img:
                            seen_img.add(Path(p).name)
                            cls = classify_target("imageView", det, rec, work)
                            steps.append({
                                "step_num": len(steps) + 1, "turn_num": turns,
                                "t_start": wall1, "tool": "imageView", "title": "imageView",
                                "thought": "", "turn_usage": None, **cls,
                            })

    in_tok = usage1.get("inputTokens")
    cached_tok = usage1.get("cachedInputTokens", 0) or 0
    out_tok = usage1.get("outputTokens")
    thought_tok = usage1.get("reasoningOutputTokens", 0) or 0
    # In Codex app-server, inputTokens already includes cachedInputTokens
    total_in = in_tok
    return dict(
        status=status, error=err, wall_seconds=wall1 or round(time.monotonic() - t_prompt1, 2),
        turns=max(turns, 1 if ans1 else 0), steps=steps, turn_usages=turn_usages,
        answer=ans1.strip(), interview=ans2.strip(),
        input_tokens=(in_tok - cached_tok) if in_tok is not None else None,
        cached_read_tokens=cached_tok, cache_write_tokens=0,
        total_input_tokens=total_in, output_tokens=out_tok,
        thought_tokens=thought_tok, tokens_estimated=False,
    )


def grade_answer(answer: str, key: dict, out_log: Path) -> tuple[str | None, str]:
    prompt = MAKING_SENSE_RUBRIC + "\n\n" + json.dumps({
        "reference": key["reference"],
        "required_points": key.get("required_points", []),
        "candidate_answer": answer,
    }, ensure_ascii=False)
    with tempfile.TemporaryDirectory(prefix="cysms-grade-") as d:
        p = subprocess.run(
            ["codex", "exec", "--skip-git-repo-check", "--ephemeral", "--json", "-m", "gpt-6.2-sol", "-"],
            input=prompt, capture_output=True, text=True, cwd=d, env=CLEAN_BASE_ENV, timeout=90,
        )
        out_log.write_text(p.stdout)
        text = ""
        for ln in p.stdout.splitlines():
            try:
                ev = json.loads(ln)
                if ev.get("type") == "item.completed" and ev.get("item", {}).get("type") == "agent_message":
                    text = ev["item"].get("text", "")
            except ValueError:
                continue
        text = text.strip()
        if text.startswith("```"):
            text = text.split("\n", 1)[-1].rsplit("```", 1)[0].strip()
        try:
            verdict = json.loads(text)
            if verdict.get("grade") in ("right", "partly right", "wrong"):
                return verdict["grade"], verdict.get("why", "")
        except Exception as exc:
            return None, f"parse error: {exc} ({text[:120]})"
    return None, "grader failed"


def run_one(spec: dict, out_dir: Path, timeout: int, resume: bool, skip_repeat_interview: bool = False) -> dict:
    run_id = hashlib.sha256(json.dumps(spec, sort_keys=True).encode()).hexdigest()[:14]
    rdir = out_dir / run_id
    rdir.mkdir(parents=True, exist_ok=True)
    res_path = rdir / "result.json"
    if resume and res_path.exists():
        prev = json.loads(res_path.read_text())
        if prev.get("status") == "answered" and prev.get("grade") is not None:
            return prev

    cond = spec["condition"]
    take = spec["take"]
    agent = spec["agent"]
    model = spec["model"]
    skill_on = spec["skill"]
    cysms_mode = spec.get("cysms_mode", "46d58a6")
    paste_mode = spec.get("paste_mode", "folder")

    with tempfile.TemporaryDirectory(prefix="cysms-run-") as tmp:
        root = Path(tmp)
        work = root / "scratch-project"
        work.mkdir()
        subprocess.run(["git", "init", "-q"], cwd=work, check=True)
        # Put recording copy OUTSIDE work (mimicking ~/Movies/CanYouSeeMyScreen/...)
        rec = root / "recordings" / f"{take}-copy"
        src = Path(spec["staged_dir"])
        shutil.copytree(src, rec)

        transcript = extract_transcript(rec, take)
        if paste_mode == "readme":
            target_path = f"{rec}/README.md"
        elif paste_mode == "single_file":
            imgs = sorted(rec.glob("*.png")) or sorted((rec / "frames").glob("*.png"))
            target_path = str(imgs[0]) if imgs else f"{rec}/"
        else:
            target_path = f"{rec}/"
        prompt1 = f"{transcript}\nHere's my screen recording:\n{target_path}"

        env = CLEAN_BASE_ENV.copy()
        if cysms_mode == "46d58a6":
            env["PATH"] = f"{BIN_46}:{env['PATH']}"
        elif cysms_mode == "candA":
            env["PATH"] = f"{BIN_CA}:{env['PATH']}"
        elif cysms_mode == "none":
            env["PATH"] = ":".join(p for p in env.get("PATH", "").split(":") if ".local/bin" not in p)

        skill_text = None
        if skill_on:
            skill_text = SKILL_CA if cysms_mode == "candA" else SKILL_46

        raw_log = rdir / "raw.jsonl"
        ask_iv = not (skip_repeat_interview and agent == "agy" and spec.get("repeat", 1) > 1)
        if agent == "agy":
            res = asyncio.run(run_agy(model, prompt1, work, rec, raw_log, skill_text, env, timeout, ask_interview=ask_iv))
        elif agent == "claude":
            res = run_claude(model, prompt1, work, rec, raw_log, skill_text, env, timeout)
        elif agent == "codex":
            res = asyncio.run(run_codex(model, prompt1, work, rec, raw_log, skill_text, env, timeout))
        else:
            raise ValueError(f"Unknown agent {agent}")

    steps = res.get("steps", [])
    res["bytes_text_read"] = sum(s["bytes_read"] for s in steps if s.get("is_text"))
    res["bytes_images_read"] = sum(s["bytes_read"] for s in steps if s.get("is_image"))
    res["images_opened"] = sum(1 for s in steps if s.get("is_image"))
    res["video_opened"] = any(s.get("is_video") for s in steps)
    res["cysms_used"] = any(s.get("is_cysms") for s in steps)
    res["cysms_commands"] = [s["cysms_cmd"] for s in steps if s.get("is_cysms")]
    res["skill_used"] = any(s.get("is_skill") for s in steps)
    res["tool_calls_count"] = len(steps)

    grade, why = (None, "")
    if res["status"] == "answered" and res.get("answer"):
        key = load_answer_key(take)
        grade, why = grade_answer(res["answer"], key, rdir / "grade.jsonl")
    row = {**spec, "id": run_id, **res, "grade": grade, "grade_why": why}
    res_path.write_text(json.dumps(row, indent=2) + "\n")
    print(
        f"[{cond}] {agent}:{model} skill={int(skill_on)} {take} r{spec['repeat']} -> "
        f"{row['wall_seconds']}s {row['turns']}t {row['tool_calls_count']}c "
        f"imgs={row['images_opened']} tok={row['total_input_tokens']}/{row['output_tokens']} "
        f"cysms={int(row['cysms_used'])} grade={row['grade']}",
        flush=True,
    )
    return row


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--specs", type=Path, required=True, help="JSON list of trial specs")
    ap.add_argument("--out", type=Path, required=True)
    ap.add_argument("--jobs", type=int, default=3)
    ap.add_argument("--timeout", type=int, default=150)
    ap.add_argument("--resume", action="store_true")
    ap.add_argument("--skip-repeat-interview", action="store_true")
    args = ap.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    specs = json.loads(args.specs.read_text())
    with ThreadPoolExecutor(max_workers=min(args.jobs, 4)) as pool:
        rows = list(pool.map(lambda s: run_one(s, args.out, args.timeout, args.resume, args.skip_repeat_interview), specs))
    (args.out / "results.jsonl").write_text("".join(json.dumps(r) + "\n" for r in rows))


if __name__ == "__main__":
    main()
