{ pkgs }:

let
  inherit (pkgs) lib;
  appId = "com.t3tools.T3Code";
in
pkgs.stdenv.mkDerivation (finalAttrs: {
  pname = "t3code";
  version = "0.1.15";

  src = pkgs.fetchurl {
    url = "https://github.com/pingdotgg/t3code/releases/download/v${finalAttrs.version}/T3-Code-${finalAttrs.version}-amd64.deb";
    hash = "sha256-1sWxK5jcefalft9J9BTH0VFnEC2ih7wlagvwg+AWvYU=";
  };

  nativeBuildInputs = with pkgs; [
    autoPatchelfHook
    dpkg
    makeBinaryWrapper
  ];

  buildInputs = with pkgs; [
    alsa-lib
    at-spi2-core
    cairo
    cups
    dbus
    expat
    fontconfig
    freetype
    gdk-pixbuf
    glib
    gtk3
    libdrm
    libGL
    libnotify
    libsecret
    libx11
    libxcb
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxkbcommon
    libxkbfile
    libxrandr
    libxshmfence
    mesa
    nspr
    nss
    pango
    stdenv.cc.cc.lib
    systemd
    zlib
  ];

  autoPatchelfIgnoreMissingDeps = [
    "libc.musl-x86_64.so.1"
    "libvips-cpp.so.8.17.3"
  ];

  unpackPhase = ''
    runHook preUnpack
    dpkg-deb --extract "$src" .
    runHook postUnpack
  '';

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    app="$out/opt/t3code"
    mkdir -p "$out/opt" "$out/share"
    mv 'opt/T3 Code (Beta)' "$app"
    cp -r usr/share/{applications,icons} "$out/share/"

    launcher="$out/bin/t3code-desktop"
    commonArgs=(
      --prefix PATH : ${lib.makeBinPath (with pkgs; [ codex gh git ])}
      --set-default T3CODE_CLOUDFLARED_PATH ${lib.getExe pkgs.cloudflared}
      --set-default T3CODE_RESOURCE_MONITOR_PATH "$app/resources/resource-monitor/t3-resource-monitor"
      --set-default T3CODE_TELEMETRY_ENABLED false
    )
    makeWrapper "$app/t3code" "$launcher" "''${commonArgs[@]}" \
      --set-default T3CODE_DESKTOP_LAUNCHER_PATH "$launcher"
    ln -s t3code-desktop "$out/bin/t3code"
    makeWrapper "$app/t3code" "$out/bin/t3" "''${commonArgs[@]}" \
      --set ELECTRON_RUN_AS_NODE 1 \
      --add-flags "$app/resources/app.asar/apps/server/dist/bin.mjs"

    icons="$out/share/icons/hicolor"
    for icon in "$icons"/*/apps/t3code.png; do
      ln -s t3code.png "''${icon%/*}/${appId}.png"
    done
    # Match the Wayland app ID and avoid relying on the icon theme lookup.
    substituteInPlace "$out/share/applications/t3code.desktop" \
      --replace-fail 'Exec="/opt/T3 Code (Beta)/t3code"' "Exec=$launcher" \
      --replace-fail 'Icon=t3code' "Icon=$icons/512x512/apps/t3code.png"

    runHook postInstall
  '';

  meta = {
    inherit (pkgs.t3code.meta) description homepage license;
    changelog = "https://github.com/pingdotgg/t3code/releases/tag/v${finalAttrs.version}";
    mainProgram = "t3code-desktop";
    platforms = [ "x86_64-linux" ];
  };
})
