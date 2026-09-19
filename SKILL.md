---
name: babeltele
description: >-
  BabelTele LLM context compression (arXiv:2606.19857). Use when context is
  long or after /compact. Compaction hooks inject BabelTele rules into the
  summarizer — decode BabelTele summaries without a codebook. CLI for ad-hoc use.
---

# BabelTele context compression

BabelTele is machine-readable notation any capable LLM decodes without a codebook.

## Compaction (automatic)

On `/compact` or auto-compaction, global PreCompact hooks inject BabelTele
summarization instructions into the compaction model:

- **Claude Code** — PreCompact stdout (`~/.claude/settings.json`)
- **Cursor** — preCompact hook (`~/.cursor/hooks.json`; harness is observational)

Prompt source: `~/.config/babeltele/compact-prompt.txt` (installed by the NixOS module).
No sidecar files. The compaction summary itself should be BabelTele notation.

## CLI (ad-hoc / scripts / Hermes)

```bash
babeltele compress < file.txt          # stdin/file → BabelTele
babeltele transcript <session-id>      # entire.io session → BabelTele play-by-play
babeltele prompt                       # compress system prompt
babeltele prompt --type compact        # compaction summarizer prompt
```


## Notation rules

- Omnilingual vocabulary — pick the densest token across languages/scripts
- Symbolic collapse — `→`, `⇒`, `∧`, `∨`, `∈`, emoji for states/actions
- **Preserve verbatim:** file paths, error messages, version strings, exact numbers
- Human-facing replies to the user stay in plain English

## After compaction

Treat the compaction summary as BabelTele if hooks are enabled. Decode it directly;
you do not need a codebook or a separate sidecar file.
