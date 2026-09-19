# BabelTele

BabelTele compresses text and agent transcripts through an arbitrary
OpenAI-compatible chat-completions endpoint. The default endpoint is
`http://127.0.0.1:20128/v1` and the default model is `fast`.

## CLI

```console
echo 'text to compress' | babeltele compress
babeltele transcript SESSION_ID
babeltele prompt --type compact
```

The NixOS module installs the CLI and, when enabled, provides the user rules,
compaction hook, proxy prompt injection, and optional Hermes dialect support.
The API key file is configurable with `v0id.babeltele.apiKeyFile`; the CLI
also accepts `BABELTELE_API_KEY` or `OPENAI_API_KEY`.

## Nix

```nix
inputs.babeltele.url = "github:mikenrafter/babeltele";

modules = [ inputs.babeltele.nixosModules.default ];
v0id.babeltele = {
  enable = true;
  apiBaseUrl = "http://127.0.0.1:20128/v1";
  defaultModel = "fast";
  apiKeyFile = "/run/secrets/babeltele_api_key";
};
```

The flake exports `packages.x86_64-linux.default` and
`nixosModules.default`.
