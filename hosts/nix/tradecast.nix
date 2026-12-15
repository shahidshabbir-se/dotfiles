{ pkgs }:
let
  openwebstart = pkgs.stdenvNoCC.mkDerivation {
    pname = "openwebstart";
    version = "1.14.1";
    src = pkgs.fetchurl {
      url = "https://github.com/karakun/OpenWebStart/releases/download/v1.14.1/OpenWebStart_linux_1_14_1.deb";
      hash = "sha256-M/dAtCxAza/qW1VxDt3TQ6QNssH6K6IcWypHXCnRglg=";
    };
    dontUnpack = true;
    dontStrip = true;
    nativeBuildInputs = with pkgs; [
      autoPatchelfHook
      dpkg
    ];
    buildInputs = with pkgs; [
      alsa-lib
      libx11
      libxext
      libxi
      libxrender
      libxtst
    ];
    installPhase = ''
      dpkg-deb -x "$src" unpacked
      mv unpacked/opt/OpenWebStart "$out"
    '';
  };
  deployment = pkgs.writeText "tradecast-deployment.properties" ''
    ows.jvm.manager.searchLocalAtStartup=true
    ows.jvm.manager.customSearchLocation=${pkgs.jdk8.jre}
    ows.jvm.manager.versionRange=1.8*
    ows.jvm.manager.updateStrategy=DO_NOTHING_ON_LOCAL_MATCH
  '';
  launcher = pkgs.writeShellScriptBin "ahl-tradecast" ''
    set -eu
    state="''${XDG_STATE_HOME:-$HOME/.local/state}/ahl-tradecast"
    mkdir -p "$state"
    properties="$state/${baseNameOf deployment}"
    if [ ! -f "$properties" ]; then
      install -m 600 ${deployment} "$properties"
    fi
    # Java 8 loads GTK and libgthread by name before it enables Desktop.browse.
    export LD_LIBRARY_PATH="${
      pkgs.lib.makeLibraryPath [
        pkgs.fontconfig
        pkgs.gtk3
        pkgs.glib
      ]
    }''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    export JAVA_TOOL_OPTIONS="''${JAVA_TOOL_OPTIONS:+$JAVA_TOOL_OPTIONS }\"-DlocalDeploymentPropertiesFilePath=$properties\" -Djdk.gtk.version=3 -Dawt.useSystemAAFontSettings=on -Dswing.aatext=true"
    # Use the target from launch(2).jnlp directly; Java can echo failed Analytics URLs.
    exec ${openwebstart}/javaws 'https://online.ahletrade.com//TradeCast/TC.jnlp' >/dev/null 2>&1
  '';
in
pkgs.symlinkJoin {
  name = "ahl-tradecast";
  paths = [
    launcher
    (pkgs.makeDesktopItem {
      name = "ahl-tradecast";
      desktopName = "AHL TradeCast";
      exec = "${launcher}/bin/ahl-tradecast";
      icon = "${./tradecast.png}";
      categories = [
        "Office"
        "Finance"
      ];
    })
  ];
}
