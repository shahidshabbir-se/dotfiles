{ inputs, pkgs, ... }:

let
  inherit (pkgs.stdenv.hostPlatform) system;
  qaWalk = "${inputs.terminal-browser-qa-walk}/terminal-browser-qa/mods/terminal-browser-qa";
in
{
  home.packages = [ inputs.llm-agents.packages.${system}.terminal-browser ];

  # Link only the mod files so Herdr App can write its generated files alongside them.
  xdg.configFile = {
    "herdr-app/mods/terminal-browser-qa/main.js".source = "${qaWalk}/main.js";
    "herdr-app/mods/terminal-browser-qa/mod.json".source = "${qaWalk}/mod.json";
  };
}
