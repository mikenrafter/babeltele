{ config, lib, options, pkgs, ... }:

# BabelTele — LLM context compression CLI and system integration.
# Implements the BabelTele protocol (arXiv:2606.19857): omnilingual lexical
# selection + symbolic collapse + recoverable semantic density.
# Achieves ~28% of original token count at 99.5% semantic fidelity.
#
# Provides:
#   babeltele compress   — stdin/file → BabelTele via an OpenAI-compatible API
#   babeltele transcript — entire.io session/checkpoint → BabelTele play-by-play
#   babeltele prompt     — print system prompt (for agent injection)
#
# Integration:
#   injectIntoProxies     — prepend CONTEXT_HINT to claude/cursor/copilot proxies
#                           (forward-declares systemPromptExtra on proxy option sets)
#   agentBabelteleDialect — append BabelTele dialect to Hermes agent SOUL.md files

let
  cfg = config.v0id.babeltele;

  # ── Prompt store files ────────────────────────────────────────────────────
  # Read at Python runtime via open(path).read(); not embedded in the script.

  compressPromptFile = pkgs.writeText "babeltele-compress-prompt.txt"
    (builtins.readFile ../assets/prompts/compress.txt);

  # Instructions injected into agent compaction summarizers (PreCompact hooks).
  compactPromptFile = pkgs.writeText "babeltele-compact-prompt.txt"
    (builtins.readFile ../assets/prompts/compact.txt);

  transcriptPromptFile = pkgs.writeText "babeltele-transcript-prompt.txt"
    (builtins.readFile ../assets/prompts/transcript.txt);

  # Leading newline intentional: acts as separator when appended to SOUL.md.
  agentDialectFile = pkgs.writeText "babeltele-agent-dialect.txt" ''

    ---
    ## BabelTele communication protocol

    When sending outputs to other Hermes agents (machine-to-machine, not human-facing),
    use BabelTele encoding for context efficiency:
    - Omnilingual lexical selection — densest word across any language/script
    - Symbolic collapse — →⇒∧∨∈∉emoji for relationships, states, and actions
    - Recoverable semantic density — any LLM decodes without a codebook

    Compress via: `babeltele compress` (reads stdin, writes BabelTele to stdout)
    Human-facing responses always use plain English.
  '';

  # CONTEXT_HINT — injected into proxy system prompts when injectIntoProxies = true.
  contextHint = "CONTEXT WINDOW MANAGEMENT: When conversation history grows long, compress earlier exchanges using BabelTele (omnilingual lexical selection + symbolic collapse via →⇒∧∨∈∉emoji + recoverable semantic density without codebook). Preserve all exact numbers, file paths, and error messages verbatim. CLI available: babeltele compress (reads stdin).";

  homeDir = config.users.users.v0id.home or "/home/v0id";
  user = config.users.users.v0id.name or "v0id";
  hookInstallPath = "${homeDir}/.config/babeltele/hooks/babeltele-compact-inject.sh";
  compactPromptInstallPath = "${homeDir}/.config/babeltele/compact-prompt.txt";

  injectHookBody = lib.removePrefix "#!/usr/bin/env bash\n" (
    builtins.readFile ../assets/babeltele-compact-inject.sh
  );

  compactInjectHookScript = pkgs.writeShellScript "babeltele-compact-inject" (
    "BABELTELE_COMPACT_PROMPT_FILE=\"${compactPromptFile}\"\n"
    + "PYTHON3=\"${pkgs.python3}/bin/python3\"\n"
    + injectHookBody
  );

  proxyConfig = lib.optionalAttrs
    (options.v0id ? claudeCodeProxy
      && options.v0id ? cursorAgentProxy
      && options.v0id ? copilotCliProxy)
    (lib.mkIf (cfg.injectIntoProxies
      && !(if options.v0id ? agentPlugins then config.v0id.agentPlugins.enable else false)) {
      v0id.claudeCodeProxy.systemPromptExtra = contextHint;
      v0id.cursorAgentProxy.systemPromptExtra = contextHint;
      v0id.copilotCliProxy.systemPromptExtra = contextHint;
    });

  # ── Rules files (Claude Code + Cursor + Copilot CLI) ─────────────────────
  # These are loaded into every session and seen by the compaction summarizer.
  # Claude Code: ~/.claude/rules/ files survive /compact (re-read from disk after).
  # Cursor: ~/.cursor/rules/ alwaysApply rules are always in context.
  # Copilot CLI: ~/.copilot/copilot-instructions.md is read at session start.

  claudeCodeRuleFile = pkgs.writeText "babeltele-claude-rule.md" ''
    ## Compaction: BabelTele

    When compacting conversation history (auto-compact or /compact), write the compaction summary in BabelTele notation:
    - Omnilingual lexical selection — densest single token per concept, any language/script
    - Symbolic collapse — →⇒∧∨∈∉ + emoji for relationships/states/actions; drop filler grammar
    - Recoverable by any capable LLM without a codebook

    Preserve ALL verbatim: exact numbers, version strings, dates, file paths, error messages, entity names.
    Capture chronologically: user intent → tool calls (type→target→outcome) → file edits (path+change) → errors/pivots → final state.
    Output ONLY the BabelTele compaction summary. No preamble, no plain-English wrapper.
  '';

  cursorRuleFile = pkgs.writeText "babeltele-cursor-rule.mdc" ''
    ---
    description: BabelTele compaction for context window management
    alwaysApply: true
    ---

    ## Compaction: BabelTele

    When compacting conversation history, write the compaction summary in BabelTele notation:
    - Omnilingual lexical selection — densest single token per concept, any language/script
    - Symbolic collapse — →⇒∧∨∈∉ + emoji for relationships/states/actions; drop filler grammar
    - Recoverable by any capable LLM without a codebook

    Preserve ALL verbatim: exact numbers, version strings, dates, file paths, error messages, entity names.
    Capture chronologically: user intent → tool calls (type→target→outcome) → file edits (path+change) → errors/pivots → final state.
    Output ONLY the BabelTele compaction summary. No preamble, no plain-English wrapper.
  '';

  copilotInstructionsFile = pkgs.writeText "babeltele-copilot-instructions.md" ''
    ## Compaction: BabelTele

    When compacting conversation history, write the compaction summary in BabelTele notation:
    - Omnilingual lexical selection — densest single token per concept, any language/script
    - Symbolic collapse — →⇒∧∨∈∉ + emoji for relationships/states/actions; drop filler grammar
    - Recoverable by any capable LLM without a codebook

    Preserve ALL verbatim: exact numbers, version strings, dates, file paths, error messages, entity names.
    Capture chronologically: user intent → tool calls (type→target→outcome) → file edits (path+change) → errors/pivots → final state.
    Output ONLY the BabelTele compaction summary. No preamble, no plain-English wrapper.
  '';

  # ── CLI package ───────────────────────────────────────────────────────────
  # Pure stdlib Python — no third-party deps. API_BASE_URL, DEFAULT_MODEL, and
  # API_KEY_FILE are Nix-interpolated constants; everything else is plain Python.
  # Python f-strings use {var} (no $) so they are safe inside Nix ''...'' strings.
  babeltelePkg = pkgs.writeScriptBin "babeltele" ''
    #!${pkgs.python3}/bin/python3
    import sys, os, json, subprocess
    import urllib.request, urllib.error

    API_BASE_URL         = "${cfg.apiBaseUrl}"
    DEFAULT_MODEL        = "${cfg.defaultModel}"
    API_KEY_FILE         = "${cfg.apiKeyFile}"
    COMPRESS_PROMPT_FILE = "${compressPromptFile}"
    COMPACT_PROMPT_FILE = "${compactPromptFile}"
    TRANSCRIPT_PROMPT_FILE = "${transcriptPromptFile}"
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
  '';

in
{
  options = {

    # ── v0id.babeltele ────────────────────────────────────────────────────────
    v0id.babeltele = {

      enable = lib.mkEnableOption "BabelTele LLM context compression CLI";

      apiBaseUrl = lib.mkOption {
        type = lib.types.str;
        default = "http://127.0.0.1:20128/v1";
        description = "Base URL for the local 9router OpenAI-compatible API.";
      };

      defaultModel = lib.mkOption {
        type    = lib.types.str;
        default = "fast";
        description = ''
          Default model identifier sent to the configured OpenAI-compatible API.
        '';
      };

      apiKeyFile = lib.mkOption {
        type    = lib.types.str;
        default = "/run/secrets/babeltele_api_key";
        description = ''
          Path to a file containing the API bearer key.
          Supports plain key or dotenv format (KEY=value; first matching line used).
          Falls back to BABELTELE_API_KEY and OPENAI_API_KEY when empty or unavailable.
          When neither is available, requests are sent without Authorization header
          (the endpoint may reject unauthenticated requests).
        '';
      };

      contextHintText = lib.mkOption {
        type        = lib.types.str;
        readOnly    = true;
        default     = contextHint;
        description = "BabelTele CONTEXT_HINT string for agent proxy / plugin injection.";
      };

      injectIntoProxies = lib.mkOption {
        type    = lib.types.bool;
        default = false;
        description = ''
          When true, prepend the BabelTele CONTEXT_HINT to the systemPromptExtra of
          v0id.claudeCodeProxy, v0id.cursorAgentProxy, and v0id.copilotCliProxy.
          The proxy modules must read systemPromptExtra and apply it to their system prompt.
        '';
      };

      agentBabelteleDialect = lib.mkOption {
        type    = lib.types.bool;
        default = false;
        description = ''
          When true, append the BabelTele agent communication protocol block to
          each Hermes agent SOUL.md at activation time (after hermes-profiles).
          Idempotent — skips profiles already containing "BabelTele communication protocol".
          Symlinked SOUL.md files are replaced with regular files holding the augmented content.
          Requires v0id.hermes.enable = true.
        '';
      };

      deployUserHooks = lib.mkOption {
        type    = lib.types.bool;
        default = true;
        description = ''
          Install BabelTele compaction instructions globally for v0id (void):
          - ~/.claude/rules/babeltele.md — compaction rule for Claude Code (survives /compact)
          - ~/.cursor/rules/babeltele.mdc — compaction rule for Cursor background agent
          - ~/.copilot/copilot-instructions.md — compaction instructions for Copilot CLI
          - ~/.cursor/hooks.json — preCompact hook for Cursor (merged; coexists with tea/Entire)
          - ~/.claude/settings.json — PreCompact hook for Claude Code (supplemental)
          - ~/.config/babeltele/compact-prompt.txt — summarizer prompt (store path)
          Entire hooks remain project-local. No sidecar files; no CLI in the hook path.
        '';
      };
    };

  };

  config = lib.mkIf cfg.enable (lib.mkMerge [
    {
      # ── CLI tool ────────────────────────────────────────────────────────────
      environment.systemPackages = [ babeltelePkg ];
    }

    # ── Proxy injection (when agentPlugins is disabled) ───────────────────────
    proxyConfig

    # ── Hermes soul augmentation ──────────────────────────────────────────────
    (lib.mkIf cfg.agentBabelteleDialect {
      system.activationScripts.babeltele-soul-augment =
        lib.stringAfter [ "hermes-profiles" ] ''
          hermesProfiles="/var/lib/hermes/.hermes/profiles"
          agentDialect="${agentDialectFile}"

          if [ -d "$hermesProfiles" ]; then
            for profile_dir in "$hermesProfiles"/*/; do
              [ -d "$profile_dir" ] || continue
              soul="$profile_dir/SOUL.md"
              # Accept both regular files and dangling/valid symlinks
              [ -e "$soul" ] || [ -L "$soul" ] || continue
              # Idempotency — skip if already augmented
              if grep -qF "BabelTele communication protocol" "$soul" 2>/dev/null; then
                continue
              fi
              # Read current content (follows symlink to Nix store if present)
              content=$(cat "$soul")
              dialect=$(cat "$agentDialect")
              # Replace symlink (or file) with an augmented writable regular file
              rm -f "$soul"
              printf "%s\n%s\n" "$content" "$dialect" > "$soul"
              chown hermes:hermes "$soul"
              chmod 660 "$soul"
            done
          fi
        '';
    })

    # ── Global user rules + hooks (Claude Code + Cursor + Copilot CLI) ────────
    (lib.mkIf cfg.deployUserHooks {
      systemd.tmpfiles.rules = [
        # Shared hook script + compact prompt store path
        "d ${homeDir}/.config/babeltele 0755 ${user} users -"
        "d ${homeDir}/.config/babeltele/hooks 0755 ${user} users -"
        "L+ ${compactPromptInstallPath} - - - - ${compactPromptFile}"
        "L+ ${hookInstallPath} - - - - ${compactInjectHookScript}"
        # Claude Code — rules file (primary) + PreCompact hook (supplemental)
        "d ${homeDir}/.claude/rules 0755 ${user} users -"
        "L+ ${homeDir}/.claude/rules/babeltele.md - - - - ${claudeCodeRuleFile}"
        # Cursor — rules file (primary) + preCompact hook merged at activation
        "d ${homeDir}/.cursor/hooks 0755 ${user} users -"
        "L+ ${homeDir}/.cursor/hooks/babeltele-compact-inject.sh - - - - ${compactInjectHookScript}"
        "d ${homeDir}/.cursor/rules 0755 ${user} users -"
        "L+ ${homeDir}/.cursor/rules/babeltele.mdc - - - - ${cursorRuleFile}"
        # Copilot CLI — user-level instructions file (primary)
        "L+ ${homeDir}/.copilot/copilot-instructions.md - - - - ${copilotInstructionsFile}"
      ];

      system.activationScripts.babeltele-claude-hooks = lib.stringAfter [ "users" ] ''
        settings="${homeDir}/.claude/settings.json"
        mkdir -p "${homeDir}/.claude"
        if [ ! -f "$settings" ]; then
          echo '{}' > "$settings"
        fi
        if ! ${pkgs.jq}/bin/jq empty "$settings" 2>/dev/null; then
          echo '{}' > "$settings"
        fi
        ${pkgs.jq}/bin/jq \
          --arg babel "${hookInstallPath}" \
          '
            .hooks //= {} |
            if any(.hooks.PreCompact[]?.hooks[]?; .command | contains("babeltele-compact-inject")) then
              .
            elif (.hooks.PreCompact // [] | length) == 0 then
              .hooks.PreCompact = [
                {
                  "matcher": "",
                  "hooks": [
                    {"type": "command", "command": $babel}
                  ]
                }
              ]
            else
              .hooks.PreCompact[0].hooks += [
                {"type": "command", "command": $babel}
              ]
            end
          ' "$settings" > "$settings.new"
        if [ -s "$settings.new" ]; then
          mv "$settings.new" "$settings"
          chown ${user}:users "$settings"
          chmod 644 "$settings"
        else
          rm -f "$settings.new"
        fi
      '';

      # Merge preCompact into ~/.cursor/hooks.json (do not L+ the whole file —
      # tea / Entire / other tools also own entries there).
      system.activationScripts.babeltele-cursor-hooks = lib.stringAfter [ "users" ] ''
        settings="${homeDir}/.cursor/hooks.json"
        mkdir -p "${homeDir}/.cursor"
        if [ -L "$settings" ]; then
          tmp=$(mktemp)
          cp -L "$settings" "$tmp"
          mv "$tmp" "$settings"
        fi
        if [ ! -f "$settings" ] || ! ${pkgs.jq}/bin/jq empty "$settings" 2>/dev/null; then
          printf '%s\n' '{"version":1,"hooks":{}}' > "$settings"
        fi
        ${pkgs.jq}/bin/jq \
          --arg babel "${homeDir}/.cursor/hooks/babeltele-compact-inject.sh" \
          '
            .version //= 1 |
            .hooks //= {} |
            .hooks.preCompact //= [] |
            if any(.hooks.preCompact[]?; (.command // "") | contains("babeltele-compact-inject")) then
              .
            else
              .hooks.preCompact += [ {"command": $babel} ]
            end
          ' "$settings" > "$settings.new"
        if [ -s "$settings.new" ]; then
          mv "$settings.new" "$settings"
          chown ${user}:users "$settings"
          chmod 644 "$settings"
        else
          rm -f "$settings.new"
        fi
      '';
    })
  ]);
}
