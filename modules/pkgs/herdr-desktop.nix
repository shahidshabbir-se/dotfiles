{
  pkgs,
  lib ? pkgs.lib,
}:

let
  inherit (pkgs.stdenv) hostPlatform;
  inherit (hostPlatform) system;

  appVersion = "0.1.20";
  coreVersion = "0.1.23";

  targets = {
    x86_64-linux = {
      appTarget = "linux-x86_64";
      appHash = "sha256-1Supe3KzGeBFe8z5dInL6ltjb9v7+OUHMvt9F8K80tQ=";
      coreTarget = "linux-x86_64";
      coreHash = "sha256-wneaGD2NrlGD4Io0krf8sk6V1domOGQoNlqISpwCBm0=";
    };

    aarch64-linux = {
      appTarget = "linux-aarch64";
      appHash = "sha256-3tJ61/weI5MqTblR9Ctrj3kZvVdHf+PL3IovaZIqb/Q=";
      coreTarget = "linux-aarch64";
      coreHash = "sha256-fqLUo+0dW4uTMx9yZmqr9uIZ3HPBeRqEq0/0pu+TSD0=";
    };

    aarch64-darwin = {
      appTarget = "macos-aarch64";
      appHash = "sha256-G2dN7LG9S3VfntuUYwbqHqLly4WU/+zB/p8bhAc+fPs=";
      coreTarget = "macos-aarch64";
      coreHash = "sha256-QmJ8uTKNGBuAqqgvZOT0BP198S+fjHIyadcgjV6nbQk=";
    };
  };

  target = targets.${system} or (throw "herdr-desktop: unsupported system ${system}");

  appSrc = pkgs.fetchurl {
    url = "https://releases.herdr.dev/app/${appVersion}/herdr-app-${target.appTarget}.tar.gz";
    hash = target.appHash;
  };

  coreSrc = pkgs.fetchurl {
    url = "https://releases.herdr.dev/core/${coreVersion}/herdr-core-${target.coreTarget}.tar.gz";
    hash = target.coreHash;
  };

  desktopEntry = pkgs.writeText "herdr-app.desktop" ''
    [Desktop Entry]
    Name=Herdr
    Comment=Persistent terminals and coding agents
    Exec=herdr-app
    Icon=@icon@
    Type=Application
    Terminal=false
    StartupNotify=true
    StartupWMClass=herdr-app
    Categories=Development;
  '';

  darwinAppPath = "/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin";

  meta = with lib; {
    description = "Herdr desktop app and herdr-core (official prebuilt binaries)";
    homepage = "https://herdr.dev";
    license = with licenses; [
      asl20
      mit
      ofl
    ];
    sourceProvenance = with sourceTypes; [ binaryNativeCode ];
    platforms = builtins.attrNames targets;
    mainProgram = "herdr-app";
  };

  linux = pkgs.stdenv.mkDerivation {
    pname = "herdr-desktop";
    version = appVersion;

    src = appSrc;

    nativeBuildInputs = with pkgs; [
      autoPatchelfHook
      makeWrapper
    ];

    buildInputs = with pkgs; [
      stdenv.cc.cc.lib
      libxcb
      libxkbcommon
      fontconfig
      freetype
      libGL
      vulkan-loader
      wayland
    ];

    runtimeDependencies = with pkgs; [
      libGL
      vulkan-loader
      wayland
    ];

    dontConfigure = true;
    dontBuild = true;
    dontStrip = true;

    unpackPhase = ''
      runHook preUnpack

      tar -xzf ${appSrc}
      mkdir core
      tar -xzf ${coreSrc} -C core

      runHook postUnpack
    '';

    installPhase = ''
      runHook preInstall

      mkdir -p "$out/opt/herdr-app" "$out/bin" "$out/libexec"
      cp -a herdr-app/. "$out/opt/herdr-app/"

      install -m755 core/herdr-core "$out/libexec/herdr-core"
      ln -s ../libexec/herdr-core "$out/bin/herdr-core"
      ln -s herdr-core "$out/bin/hc"

      makeWrapper "$out/opt/herdr-app/herdr-app" "$out/bin/herdr-app" \
        --prefix PATH : "$out/bin:${lib.makeBinPath [ pkgs.xdg-utils ]}" \
        --set-default HC_INSTALL_DIR "$out/bin"

      icon="$out/share/icons/hicolor/scalable/apps/herdr-app.svg"
      install -Dm644 herdr-app/herdr-app.svg "$icon"
      mkdir -p "$out/share/applications"
      substitute ${desktopEntry} "$out/share/applications/herdr-app.desktop" \
        --replace-fail '@icon@' "$icon"

      runHook postInstall
    '';

    inherit meta;
  };

  darwin = pkgs.stdenvNoCC.mkDerivation {
    pname = "herdr-desktop";
    version = appVersion;

    src = appSrc;

    dontConfigure = true;
    dontBuild = true;
    dontPatch = true;
    dontStrip = true;

    unpackPhase = ''
      runHook preUnpack

      tar -xzf ${appSrc}
      mkdir core
      tar -xzf ${coreSrc} -C core

      runHook postUnpack
    '';

    installPhase = ''
      runHook preInstall

      mkdir -p "$out/Applications" "$out/bin"

      cp -R Herdr.app "$out/Applications/Herdr.app"
      cp -R "core/Herdr Core.app" "$out/Applications/Herdr Core.app"

      ln -s "../Applications/Herdr Core.app/Contents/MacOS/herdr-core" "$out/bin/herdr-core"
      ln -s herdr-core "$out/bin/hc"
      ln -s ../Applications/Herdr.app/Contents/MacOS/Herdr "$out/bin/herdr-app"

      plist="$out/Applications/Herdr.app/Contents/Info.plist"
      setPlist() {
        /usr/bin/plutil -insert "$1" -string "$2" "$plist" 2>/dev/null \
          || /usr/bin/plutil -replace "$1" -string "$2" "$plist"
      }
      setPlist LSEnvironment.HC_INSTALL_DIR "$out/bin"
      setPlist LSEnvironment.PATH "${darwinAppPath}"

      runHook postInstall
    '';

    postFixup = ''
      sign() {
        rm -rf "$1/Contents/_CodeSignature"
        /usr/bin/codesign --force --deep --sign - "$1"
      }

      sign "$out/Applications/Herdr.app"
      sign "$out/Applications/Herdr Core.app"
    '';

    inherit meta;
  };
in
if hostPlatform.isDarwin then darwin else linux
