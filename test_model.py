#!/usr/bin/env python3
"""Check that the server on port 8000 can do what our clients need (see USECASES.md).

    python3 test_model.py            # exit 0 if every check passes

Standard library only. VLLM_BASE_URL and VLLM_API_KEY are read from the environment.
"""
import base64
import json
import os
import struct
import sys
import time
import urllib.request
import zlib
from concurrent.futures import ThreadPoolExecutor

BASE = os.environ.get("VLLM_BASE_URL", "http://localhost:8000")
KEY = os.environ.get("VLLM_API_KEY", "")
BASH = [{"type": "function", "function": {
    "name": "bash", "description": "Run a shell command",
    "parameters": {"type": "object", "properties": {"command": {"type": "string"}}, "required": ["command"]}}}]


def call(path, body=None):
    headers = {"Content-Type": "application/json", **({"Authorization": f"Bearer {KEY}"} if KEY else {})}
    req = urllib.request.Request(BASE + path, json.dumps(body).encode() if body else None, headers)
    with urllib.request.urlopen(req, timeout=300) as r:
        return json.load(r)


def chat(content, **extra):
    # Room for models that think first.
    body = {"model": MODEL, "messages": [{"role": "user", "content": content}], "max_tokens": 4096, "temperature": 0, **extra}
    return call("/v1/chat/completions", body)


def text(reply):
    return reply["choices"][0]["message"].get("content") or ""


def red_png(size=256):
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    rows = (b"\0" + b"\xff\0\0" * size) * size
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b"")


def check_chat():
    answer = text(chat("What is 17 * 23? Reply with the number only."))
    assert "391" in answer, f"expected 391, got {answer[:200]!r}"


def check_json():
    answer = text(chat('Reply with only this JSON object and no code fence: {"ok": true, "items": [1, 2]}'))
    assert json.loads(answer) == {"ok": True, "items": [1, 2]}, f"got {answer[:200]!r}"


def check_image():
    url = "data:image/png;base64," + base64.b64encode(red_png()).decode()
    answer = text(chat([{"type": "text", "text": "What colour is this image? One word."}, {"type": "image_url", "image_url": {"url": url}}]))
    assert "red" in answer.lower(), f"expected red, got {answer[:200]!r}"


def check_tool():
    choice = chat("Use the bash tool to list the files in /tmp.", tools=BASH, tool_choice="auto")["choices"][0]
    calls = choice["message"].get("tool_calls") or []
    assert calls, f"no tool call; replied {choice['message'].get('content')!r}"
    assert calls[0]["function"]["name"] == "bash", calls[0]
    assert "/tmp" in json.loads(calls[0]["function"]["arguments"])["command"], calls[0]


def check_parallel_tools():
    # Some models lost their tool definitions when requests overlapped.
    with ThreadPoolExecutor(8) as pool:
        for job in [pool.submit(check_tool) for _ in range(8)]:
            job.result()


def speed():
    start = time.time()
    used = chat("Write a detailed essay about the history of computing.", max_tokens=256, ignore_eos=True)["usage"]
    return used["completion_tokens"] / (time.time() - start)


if __name__ == "__main__":
    MODEL = call("/v1/models")["data"][0]["id"]
    print(f"Model: {MODEL}")
    failed = 0
    for name, check in [("chat", check_chat), ("json", check_json), ("image", check_image),
                        ("tool call", check_tool), ("8 tool calls at once", check_parallel_tools)]:
        start = time.time()
        try:
            check()
            print(f"PASS  {name}  ({time.time() - start:.1f}s)", flush=True)
        except Exception as e:
            failed += 1
            print(f"FAIL  {name}: {type(e).__name__}: {e}", flush=True)
    try:
        print(f"Speed: {speed():.1f} tokens/s, one request, including prompt time")
    except Exception as e:
        failed += 1
        print(f"FAIL  speed: {e}")
    sys.exit(1 if failed else 0)
