#!/usr/bin/env python3
"""BabelTele CLI: compress text and transcripts through an OpenAI-compatible API."""
import sys, os, json, subprocess
import urllib.request, urllib.error

API_BASE_URL         = "@apiBaseUrl@"
DEFAULT_MODEL        = "@defaultModel@"
API_KEY_FILE         = "@apiKeyFile@"
COMPRESS_PROMPT_FILE = "@compressPrompt@"
COMPACT_PROMPT_FILE  = "@compactPrompt@"
TRANSCRIPT_PROMPT_FILE = "@transcriptPrompt@"
ENTIRE_BIN           = "/run/current-system/sw/bin/entire"


def get_api_key():
    """Read an API key from the configured file or standard environment.

    File format: plain key, or dotenv KEY=value (first matching line used).
    """
    if API_KEY_FILE:
        try:
            with open(API_KEY_FILE) as f:
                content = f.read().strip()
            for line in content.splitlines():
                line = line.strip()
                if not line or line.startswith("#"):
                    continue
                if "=" in line:
                    _, val = line.split("=", 1)
                    return val.strip()
            # Plain key with no KEY= prefix
            return content
        except OSError:
            pass
    return os.environ.get("BABELTELE_API_KEY", os.environ.get("OPENAI_API_KEY", ""))


def call_api(system_prompt, user_content, model=None):
    """POST to an OpenAI-compatible chat-completions endpoint."""
    if model is None:
        model = DEFAULT_MODEL
    key = get_api_key()
    url = API_BASE_URL.rstrip("/") + "/chat/completions"
    payload = json.dumps({
        "model": model,
        "temperature": 0.2,
        "messages": [
            {"role": "system", "content": system_prompt},
            {"role": "user",   "content": user_content},
        ],
    }).encode()
    headers = {"Content-Type": "application/json"}
    if key:
        headers["Authorization"] = f"Bearer {key}"
    req = urllib.request.Request(url, data=payload, headers=headers, method="POST")
    try:
        with urllib.request.urlopen(req, timeout=120) as resp:
            data = json.loads(resp.read())
        return data["choices"][0]["message"]["content"]
    except urllib.error.HTTPError as exc:
        body = exc.read().decode(errors="replace")
        print(f"[babeltele] API HTTP {exc.code}: {body}", file=sys.stderr)
        sys.exit(1)
    except Exception as exc:
        print(f"[babeltele] error calling API: {exc}", file=sys.stderr)
        sys.exit(1)


def parse_jsonl_transcript(jsonl_text):
    """Parse JSONL from `entire session info --transcript` into a plain transcript.

    Handles message types: user, assistant (with tool_use blocks), tool_result, result.
    """
    parts = []
    for line in jsonl_text.splitlines():
        line = line.strip()
        if not line:
            continue
        try:
            obj = json.loads(line)
        except json.JSONDecodeError:
            continue
        t = obj.get("type", "")
        if t == "user":
            content = obj.get("content", "")
            if isinstance(content, list):
                content = " ".join(
                    c.get("text", "") for c in content if isinstance(c, dict)
                )
            parts.append(f"USER: {content}")
        elif t == "assistant":
            content = obj.get("content", "")
            if isinstance(content, list):
                texts = []
                for c in content:
                    if not isinstance(c, dict):
                        continue
                    if c.get("type") == "text":
                        texts.append(c.get("text", ""))
                    elif c.get("type") == "tool_use":
                        name = c.get("name", "?")
                        inp  = json.dumps(c.get("input", {}))
                        texts.append(f"[TOOL:{name} {inp}]")
                content = " ".join(texts)
            parts.append(f"ASSISTANT: {content}")
        elif t == "tool_result":
            content = obj.get("content", "")
            if isinstance(content, list):
                content = " ".join(
                    c.get("text", "") for c in content if isinstance(c, dict)
                )
            parts.append(f"TOOL_RESULT: {content}")
        elif t == "result":
            res = obj.get("result", "")
            parts.append(f"RESULT: {res}")
    return "\n".join(parts)


def cmd_compress(args):
    """compress [file] [--model MODEL]

    Reads from file path or stdin, writes BabelTele-compressed output to stdout.
    """
    model    = DEFAULT_MODEL
    filepath = None
    i = 0
    while i < len(args):
        if args[i] == "--model" and i + 1 < len(args):
            model = args[i + 1]
            i += 2
        else:
            filepath = args[i]
            i += 1
    if filepath:
        with open(filepath) as f:
            text = f.read()
    else:
        text = sys.stdin.read()
    if not text.strip():
        print("[babeltele] compress: empty input", file=sys.stderr)
        sys.exit(1)
    system_prompt = open(COMPRESS_PROMPT_FILE).read()
    result = call_api(system_prompt, text, model=model)
    print(result)


def cmd_transcript(args):
    """transcript <session-id-or-checkpoint-id> [--model MODEL]

    Tries `entire session info <id> --transcript` (JSONL) first;
    falls back to `entire checkpoint explain <id> --full --no-pager`.
    Outputs a BabelTele play-by-play of the session.
    """
    if not args:
        print("usage: babeltele transcript <id> [--model MODEL]", file=sys.stderr)
        sys.exit(1)
    session_id = args[0]
    model = DEFAULT_MODEL
    i = 1
    while i < len(args):
        if args[i] == "--model" and i + 1 < len(args):
            model = args[i + 1]
            i += 2
        else:
            i += 1

    transcript_text = None

    # Primary: entire session info <id> --transcript → JSONL
    try:
        proc = subprocess.run(
            [ENTIRE_BIN, "session", "info", session_id, "--transcript"],
            capture_output=True, text=True, timeout=30,
        )
        if proc.returncode == 0 and proc.stdout.strip():
            parsed = parse_jsonl_transcript(proc.stdout)
            if parsed.strip():
                transcript_text = parsed
    except Exception:
        pass

    # Fallback: entire checkpoint explain <id> --full --no-pager
    if not transcript_text:
        try:
            proc = subprocess.run(
                [ENTIRE_BIN, "checkpoint", "explain", session_id, "--full", "--no-pager"],
                capture_output=True, text=True, timeout=30,
            )
            if proc.returncode == 0 and proc.stdout.strip():
                transcript_text = proc.stdout
        except Exception:
            pass

    if not transcript_text:
        print(
            f"[babeltele] could not extract transcript for: {session_id}",
            file=sys.stderr,
        )
        sys.exit(1)

    system_prompt = open(TRANSCRIPT_PROMPT_FILE).read()
    compressed = call_api(system_prompt, transcript_text, model=model)
    print(compressed)


def cmd_prompt(args):
    """prompt [--type compress|transcript]

    Prints the BabelTele system prompt to stdout for agent injection.
    """
    prompt_type = "compress"
    i = 0
    while i < len(args):
        if args[i] == "--type" and i + 1 < len(args):
            prompt_type = args[i + 1]
            i += 2
        else:
            i += 1
    if prompt_type == "transcript":
        print(open(TRANSCRIPT_PROMPT_FILE).read(), end="")
    elif prompt_type == "compact":
        print(open(COMPACT_PROMPT_FILE).read(), end="")
    else:
        print(open(COMPRESS_PROMPT_FILE).read(), end="")


USAGE = (
    "babeltele -- BabelTele LLM context compression (arXiv:2606.19857)\n"
    "\n"
    "Subcommands:\n"
    "  compress [file] [--model MODEL]\n"
    "      Read stdin or file, compress to BabelTele via an OpenAI-compatible API\n"
    "\n"
    "  transcript <id> [--model MODEL]\n"
    "      Extract entire.io session/checkpoint as BabelTele play-by-play\n"
    "\n"
    "  prompt [--type compress|transcript]\n"
    "      Print the system prompt used for compression (for agent use)\n"
    "\n"
    "Environment:\n"
    "  BABELTELE_API_KEY       API key (fallback if the configured key file is unavailable)\n"
    "  OPENAI_API_KEY          Standard API key fallback\n"
)


def main():
    if len(sys.argv) < 2 or sys.argv[1] in ("-h", "--help"):
        print(USAGE)
        sys.exit(0)
    sub  = sys.argv[1]
    rest = sys.argv[2:]
    if sub == "compress":
        cmd_compress(rest)
    elif sub == "transcript":
        cmd_transcript(rest)
    elif sub == "prompt":
        cmd_prompt(rest)
    else:
        print(f"[babeltele] unknown subcommand: {sub}", file=sys.stderr)
        print(USAGE, file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
