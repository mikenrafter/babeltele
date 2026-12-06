{ config, lib, pkgs, ... }:

# BabelTele (arXiv:2606.19857): notation any capable LLM decodes without a
# codebook. This module installs the CLI and the compaction rule files that
# the agent harnesses read at session start. Hook wiring belongs to whatever
# owns the harness hooks (assets/babeltele-compact-inject.sh is the shared
# hook body).

let
  cfg = config.v0id.babeltele;

  babeltelePkg = pkgs.callPackage ./package.nix {
    inherit (cfg) apiBaseUrl defaultModel apiKeyFile;
  };

  ruleText = builtins.readFile ../assets/prompts/rule.md;
  claudeRuleFile = pkgs.writeText "babeltele-claude-rule.md" ruleText;
  cursorRuleFile = pkgs.writeText "babeltele-cursor-rule.mdc" ''
    ---
    description: BabelTele compaction for context window management
    alwaysApply: true
    ---

    ${ruleText}'';
  copilotInstructionsFile = pkgs.writeText "babeltele-copilot-instructions.md" ruleText;

  homeDir = config.users.users.v0id.home or "/home/v0id";
  user = config.users.users.v0id.name or "v0id";
in
{
  options.v0id.babeltele = {
    enable = lib.mkEnableOption "BabelTele LLM context compression CLI";

    apiBaseUrl = lib.mkOption {
      type = lib.types.str;
      default = "http://127.0.0.1:20128/v1";
      description = "Base URL of the OpenAI-compatible API the CLI calls.";
    };

    defaultModel = lib.mkOption {
      type = lib.types.str;
      default = "fast";
      description = "Default model identifier sent to the API.";
    };

    apiKeyFile = lib.mkOption {
      type = lib.types.str;
      default = "/run/secrets/babeltele_api_key";
      description = ''
        File holding the API bearer key (plain, or dotenv KEY=value). Falls
        back to BABELTELE_API_KEY, then OPENAI_API_KEY.
      '';
    };

    deployUserRules = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Link the compaction rule into ~/.claude/rules/babeltele.md,
        ~/.cursor/rules/babeltele.mdc and ~/.copilot/copilot-instructions.md.
      '';
    };
  };

  config = lib.mkIf cfg.enable (lib.mkMerge [
    { environment.systemPackages = [ babeltelePkg ]; }

    (lib.mkIf cfg.deployUserRules {
      systemd.tmpfiles.rules = [
        "d ${homeDir}/.claude/rules 0755 ${user} users -"
        "L+ ${homeDir}/.claude/rules/babeltele.md - - - - ${claudeRuleFile}"
        "d ${homeDir}/.cursor/rules 0755 ${user} users -"
        "L+ ${homeDir}/.cursor/rules/babeltele.mdc - - - - ${cursorRuleFile}"
        "L+ ${homeDir}/.copilot/copilot-instructions.md - - - - ${copilotInstructionsFile}"
      ];
    })
  ]);
}
