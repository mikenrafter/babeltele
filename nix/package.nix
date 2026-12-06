{ lib, runCommand, python3
, apiBaseUrl ? "http://127.0.0.1:20128/v1"
, defaultModel ? "fast"
, apiKeyFile ? "/run/secrets/babeltele_api_key"
}:

# The CLI is stdlib-only Python. Endpoint, model, key file and prompt paths are
# substituted at build time; the key itself is read at run time.
let
  prompts = ../assets/prompts;
in
runCommand "babeltele" {
  meta.mainProgram = "babeltele";
} ''
  install -Dm755 ${../bin/babeltele.py} $out/bin/babeltele
  substituteInPlace $out/bin/babeltele \
    --replace-fail "#!/usr/bin/env python3" "#!${python3}/bin/python3" \
    --replace-fail "@apiBaseUrl@" ${lib.escapeShellArg apiBaseUrl} \
    --replace-fail "@defaultModel@" ${lib.escapeShellArg defaultModel} \
    --replace-fail "@apiKeyFile@" ${lib.escapeShellArg apiKeyFile} \
    --replace-fail "@compressPrompt@" "${prompts}/compress.txt" \
    --replace-fail "@compactPrompt@" "${prompts}/compact.txt" \
    --replace-fail "@transcriptPrompt@" "${prompts}/transcript.txt"
''
