"""Small TCP client for the locally installed Blender MCP add-on."""

import json
import socket
import sys
import time
from pathlib import Path


HOST = "127.0.0.1"
PORT = 9876


def request(command: dict, timeout: float = 300.0) -> dict:
    with socket.create_connection((HOST, PORT), timeout=10.0) as sock:
        sock.settimeout(timeout)
        sock.sendall(json.dumps(command, ensure_ascii=False).encode("utf-8"))
        chunks = []
        decoder = json.JSONDecoder()
        while True:
            chunk = sock.recv(65536)
            if not chunk:
                break
            chunks.append(chunk)
            text = b"".join(chunks).decode("utf-8", errors="ignore")
            try:
                value, _ = decoder.raw_decode(text)
                return value
            except json.JSONDecodeError:
                continue
        return {"status": "error", "message": "MCP server closed the connection"}


def main() -> int:
    if len(sys.argv) < 2:
        print("usage: mcp_client.py ping | info | code <script.py> [timeout]")
        return 2
    mode = sys.argv[1]
    timeout = 300.0
    if mode == "ping":
        command = {"type": "ping"}
    elif mode == "info":
        command = {"type": "get_scene_info"}
    elif mode == "addon":
        command = {"type": "get_addon_info"}
    elif mode == "code":
        script_path = Path(sys.argv[2]).resolve()
        if len(sys.argv) > 3:
            timeout = float(sys.argv[3])
        code = script_path.read_text(encoding="utf-8")
        command = {"type": "execute_code", "params": {"code": code}}
    else:
        print(f"unknown mode: {mode}")
        return 2
    started = time.time()
    response = request(command, timeout=timeout)
    if response.get("status") != "success":
        print(json.dumps(response, ensure_ascii=False, indent=2))
        return 1
    result = response.get("result")
    if isinstance(result, dict) and "result" in result:
        output = str(result.get("result", ""))
        if output:
            print(output, end="" if output.endswith("\n") else "\n")
        print(f"MCP_DONE {time.time() - started:.1f}s")
    else:
        print(json.dumps(result, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
