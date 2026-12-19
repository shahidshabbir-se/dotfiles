#!/usr/bin/env bash
# Bootstrap script for Arch Linux on WSL with standalone Home Manager.

set -euo pipefail

usage() {
  printf '%s\n' \
    'Usage: scripts/bootstrap-wsl.sh [--linux] [--extras] [--windows]' \
    '  No flags   Run Linux, extras, and Windows setup.' \
    '  --linux    Set up Arch Nix, restore SSH, and apply Home Manager.' \
    '  --extras   Install Pi and clone wallpapers; do not restore SSH.' \
    '  --windows  Set up Windows apps, configs, and key policy only.' \
    '  Combine flags to run just those sections.'
}

fail() {
  printf '%s\n' "$*" >&2
  exit 1
}

with_linux=false
with_extras=false
with_windows=false
if (($# == 0)); then
  with_linux=true
  with_extras=true
  with_windows=true
fi

while (($#)); do
  case "$1" in
    --linux) with_linux=true ;;
    --extras) with_extras=true ;;
    --windows) with_windows=true ;;
    -h|--help) usage; exit 0 ;;
    *) fail "Unknown option: $1 (see --help)" ;;
  esac
  shift
done

USER_NAME=shahid
DOTFILES="$HOME/dotfiles"
WALLPAPERS_DIR="$HOME/Pictures/Wallpapers"

[[ $(id -un) == "$USER_NAME" && $HOME == "/home/$USER_NAME" ]] ||
  fail "Run this as $USER_NAME, not with sudo."
grep -qi microsoft /proc/sys/kernel/osrelease || fail 'Run this inside WSL.'

if "$with_linux"; then
  [[ -r "$DOTFILES/flake.nix" && -r "$DOTFILES/hosts/wsl/home.nix" ]] ||
    fail "Expected the dotfiles checkout in $DOTFILES."
  # shellcheck source=/etc/os-release
  . /etc/os-release
  [[ $ID == arch ]] || fail 'Linux setup requires Arch Linux.'
  [[ $(ps -p 1 -o comm=) == systemd ]] ||
    fail 'Set systemd=true under [boot] in /etc/wsl.conf, then run wsl --shutdown from Windows and reopen WSL.'
fi

if "$with_windows"; then
  WSL_DISTRO=${WSL_DISTRO_NAME:?WSL_DISTRO_NAME is required for Windows setup}
  [[ -d /mnt/c/Users/$USER_NAME ]] || fail "Windows profile not found at /mnt/c/Users/$USER_NAME."
fi

if "$with_linux" || "$with_extras"; then
  export NIX_CONFIG="${NIX_CONFIG:+$NIX_CONFIG$'\n'}extra-experimental-features = nix-command flakes"
fi

if "$with_linux"; then
  if ! pacman -Q nix >/dev/null 2>&1; then
    sudo pacman -Syu --needed nix
  fi
  if ! systemctl is-enabled --quiet nix-daemon.socket || ! systemctl is-active --quiet nix-daemon.socket; then
    sudo systemctl enable --now nix-daemon.socket
  fi

  ssh_key="$HOME/.ssh/id_ed25519"
  encrypted_key="$DOTFILES/secrets/id_ed25519.age"
  if [[ ! -e $ssh_key && -r $encrypted_key ]]; then
    if [[ -t 0 ]]; then
      (
        umask 077
        mkdir -p "$HOME/.ssh"
        nix shell --inputs-from "$DOTFILES" nixpkgs#age --command age --decrypt -o "$ssh_key" "$encrypted_key"
      )
    else
      printf '%s\n' 'Skipping SSH key restore: no interactive terminal.' >&2
    fi
  fi
  if [[ -f $ssh_key ]]; then
    chmod 700 "$HOME/.ssh"
    chmod 600 "$ssh_key"
    if [[ ! -e $ssh_key.pub ]]; then
      ssh-keygen -y -f "$ssh_key" > "$ssh_key.pub"
    fi
  fi

  printf '%s\n' 'Applying the WSL Home Manager profile...'
  nix run "$DOTFILES#home-manager" -- switch --flake "$DOTFILES#wsl" -b backup
  printf '%s\n' 'WSL Home Manager is ready. Reopen the terminal; run hms for Linux-only updates.'
fi

ensure_repo() {
  local repo="$1" dir="$2"
  [[ ! -d "$dir/.git" ]] || return 0

  mkdir -p "$(dirname "$dir")"
  git clone "git@github.com:shahidshabbir-se/$repo.git" "$dir" ||
    GIT_TERMINAL_PROMPT=0 git clone "https://github.com/shahidshabbir-se/$repo.git" "$dir" ||
    printf 'Could not clone %s. Skipping.\n' "$repo" >&2
}

if "$with_extras"; then
  ensure_repo wallpapers "$WALLPAPERS_DIR"
  if ! command -v pi >/dev/null 2>&1 && [[ ! -x "$HOME/.npm-global/bin/pi" && ! -x "$HOME/.local/bin/pi" && ! -x "$HOME/.pi/agent/bin/pi" ]]; then
    printf '%s\n' 'Installing Pi...'
    if command -v nix >/dev/null 2>&1 && [[ -r "$DOTFILES/flake.nix" ]]; then
      nix shell --inputs-from "$DOTFILES" nixpkgs#nodejs_24 --command \
        npm install --global --ignore-scripts --prefix "$HOME/.npm-global" @earendil-works/pi-coding-agent
    else
      curl -fsSL https://pi.dev/install.sh | sh
    fi
  fi
fi

# Windows setup runs only for --windows or the no-flags default.
"$with_windows" || exit 0

WINDOWS_WALLPAPERS_DIR="/mnt/c/Users/$USER_NAME/Pictures/Wallpapers"
WINDOWS_AHK_DIR="/mnt/c/Users/$USER_NAME/.config/autohotkey"
WINDOWS_AHK_SCRIPT="$WINDOWS_AHK_DIR/wsl.ahk"
WINDOWS_STARTUP_DIR="/mnt/c/Users/$USER_NAME/AppData/Roaming/Microsoft/Windows/Start Menu/Programs/Startup"
WINDOWS_HOME_LINK="/mnt/c/home"

POWERSHELL_EXE="$(command -v powershell.exe || true)"
WINGET_EXE="$(command -v winget.exe || true)"
SUDO_EXE="$(command -v sudo.exe || true)"

if [ -z "$POWERSHELL_EXE" ] && [ -x /mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe ]; then
  POWERSHELL_EXE="/mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe"
fi

if [ -z "$WINGET_EXE" ] && [ -x "/mnt/c/Users/$USER_NAME/AppData/Local/Microsoft/WindowsApps/winget.exe" ]; then
  WINGET_EXE="/mnt/c/Users/$USER_NAME/AppData/Local/Microsoft/WindowsApps/winget.exe"
fi

if [ -z "$SUDO_EXE" ] && [ -x /mnt/c/Windows/System32/sudo.exe ]; then
  SUDO_EXE="/mnt/c/Windows/System32/sudo.exe"
fi

install_windows_app() {
  local name="$1"
  local winget_id="$2"
  local check_path="$3"

  if [ -z "$POWERSHELL_EXE" ] || [ -z "$WINGET_EXE" ]; then
    echo "Skipping $name install because Windows PowerShell or winget is unavailable."
    return 0
  fi

  if "$POWERSHELL_EXE" -NoProfile -NonInteractive -Command "Test-Path '$check_path'" | grep -qi true; then
    echo "$name already installed."
    return 0
  fi

  echo "Installing $name on Windows..."
  "$WINGET_EXE" install --id "$winget_id" --exact --silent --accept-package-agreements --accept-source-agreements || {
    echo "Could not install $name with winget. Skipping."
    return 0
  }
}

install_windows_raycast() {
  if [[ -n $POWERSHELL_EXE ]] && "$POWERSHELL_EXE" -NoProfile -NonInteractive -Command \
    'if (Get-AppxPackage -Name "Raycast.Raycast") { exit 0 }; exit 1'; then
    echo 'Raycast already installed.'
    return 0
  fi

  if [[ -z $WINGET_EXE ]]; then
    echo 'Skipping Raycast install because winget is unavailable.'
    return 0
  fi

  echo 'Installing Raycast from the Microsoft Store...'
  "$WINGET_EXE" install --id 9PFXXSHC64H3 --exact --source msstore \
    --accept-package-agreements --accept-source-agreements --disable-interactivity ||
    printf '%s\n' 'Could not install Raycast with winget. Skipping.' >&2
}

install_windows_exe() {
  local name="$1" url="$2" path_expressions="$3" sha256="${4:-}" installer_args="${5:-}"

  if [ -z "$POWERSHELL_EXE" ]; then
    echo "Skipping $name install because Windows PowerShell is unavailable."
    return 0
  fi

  "$POWERSHELL_EXE" -NoProfile -Command "
    \$ErrorActionPreference = 'Stop'
    \$ProgressPreference = 'SilentlyContinue'
    foreach (\$path in @($path_expressions)) {
      if (Test-Path -LiteralPath \$path -PathType Leaf) {
        Write-Output '$name already installed.'
        exit 0
      }
    }
    \$installer = Join-Path \$env:TEMP ('dotfiles-' + [guid]::NewGuid().ToString() + '.exe')
    try {
      Write-Output 'Downloading $name...'
      Invoke-WebRequest -UseBasicParsing '$url' -OutFile \$installer
      if ('$sha256' -and (Get-FileHash -LiteralPath \$installer -Algorithm SHA256).Hash -ne '$sha256') {
        throw '$name installer checksum mismatch.'
      }
      \$options = @{ FilePath = \$installer; Wait = \$true; PassThru = \$true }
      if ('$installer_args') { \$options.ArgumentList = '$installer_args' }
      \$process = Start-Process @options
      if (\$process.ExitCode -ne 0) { throw ('$name installer exited with code ' + \$process.ExitCode) }
    } catch {
      [Console]::Error.WriteLine(\$_.Exception.Message)
      exit 1
    } finally {
      Remove-Item -LiteralPath \$installer -Force -ErrorAction SilentlyContinue
    }
  " || printf 'Could not install %s. Skipping.\n' "$name" >&2
}

install_windows_app "Zen Browser" "Zen-Team.Zen-Browser" "C:\\Program Files\\Zen Browser\\zen.exe"
install_windows_app "AutoHotkey" "AutoHotkey.AutoHotkey" "C:\\Users\\$USER_NAME\\AppData\\Local\\Programs\\AutoHotkey\\v2\\AutoHotkey64.exe"
# VirtualDesktopAccessor.dll dynamically links against the x64 VC++ runtime.
install_windows_app "Microsoft Visual C++ Runtime (x64)" "Microsoft.VCRedist.2015+.x64" "C:\\Windows\\System32\\vcruntime140.dll"
install_windows_app "VLC" "VideoLAN.VLC" "C:\\Program Files\\VideoLAN\\VLC\\vlc.exe"
install_windows_raycast

install_windows_exe "Rex" \
  'https://blob.superlogical.com/download/rex-win32/preview/latest.exe' \
  '"$env:ProgramFiles\Superlogical\Rex\rexapp.exe", "$env:LOCALAPPDATA\Superlogical\Rex\rexapp.exe"' \
  '' '--install'

# Windows x64 release from limusic.app's official GitHub repository.
install_windows_exe "Limusic" \
  'https://github.com/SimoHypers/limusic/releases/download/v1.5.0/limusic_1.5.0_x64-setup.exe' \
  '"$env:ProgramFiles\limusic\limusic-app.exe", "$env:LOCALAPPDATA\limusic\limusic-app.exe", "$env:LOCALAPPDATA\Programs\limusic\limusic-app.exe"' \
  'b44b5a1f55faf8d73d54aa58d16f8c6d229d5fa361daefd0c0b0f3eef0a02ade'

ensure_windows_key_policy() {
  local ps_script

  ps_script="\
    \$ErrorActionPreference = 'Stop'; \
    \$systemPath = 'HKCU:\\Software\\Microsoft\\Windows\\CurrentVersion\\Policies\\System'; \
    \$explorerPath = 'HKCU:\\Software\\Microsoft\\Windows\\CurrentVersion\\Policies\\Explorer'; \
    New-Item -Path \$systemPath -Force | Out-Null; \
    New-Item -Path \$explorerPath -Force | Out-Null; \
    New-ItemProperty -Path \$systemPath -Name DisableLockWorkstation -Value 1 -PropertyType DWord -Force | Out-Null; \
    New-ItemProperty -Path \$explorerPath -Name NoWinKeys -Value 1 -PropertyType DWord -Force | Out-Null"

  if [ -z "$POWERSHELL_EXE" ]; then
    echo "Skipping Windows key policy because PowerShell is unavailable."
    return 0
  fi

  if "$POWERSHELL_EXE" -NoProfile -NonInteractive -Command "\
    \$system = Get-ItemProperty -Path 'HKCU:\\Software\\Microsoft\\Windows\\CurrentVersion\\Policies\\System' -Name DisableLockWorkstation -ErrorAction SilentlyContinue; \
    \$explorer = Get-ItemProperty -Path 'HKCU:\\Software\\Microsoft\\Windows\\CurrentVersion\\Policies\\Explorer' -Name NoWinKeys -ErrorAction SilentlyContinue; \
    if (\$system.DisableLockWorkstation -eq 1 -and \$explorer.NoWinKeys -eq 1) { exit 0 } else { exit 1 }" >/dev/null 2>&1; then
    return 0
  fi

  echo "Configuring Windows key policy. Approve the Windows sudo/UAC prompt if shown."
  "$POWERSHELL_EXE" -NoProfile -NonInteractive -Command "$ps_script" >/dev/null 2>&1 || \
    { [ -n "$SUDO_EXE" ] && "$SUDO_EXE" --new-window "$POWERSHELL_EXE" -NoProfile -NonInteractive -Command "$ps_script" >/dev/null 2>&1; } || true
}

ensure_windows_key_policy

ensure_windows_symlink() {
  local link_path="$1"
  local target_path="$2"
  local link_path_win="$3"
  local target_path_win="$4"
  local ps_script

  if [ ! -e "$target_path" ]; then
    echo "Skipping symlink $link_path: $target_path is missing." >&2
    return 1
  fi

  if [ -z "$POWERSHELL_EXE" ]; then
    echo "Could not create symlink $link_path because PowerShell is unavailable; falling back where possible."
    return 1
  fi

  if "$POWERSHELL_EXE" -NoProfile -NonInteractive -Command "\
    \$link = '$link_path_win'; \
    \$target = '$target_path_win'; \
    \$item = Get-Item -LiteralPath \$link -Force -ErrorAction SilentlyContinue; \
    if (\$item -and ((\$item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) -and (([string]\$item.Target).Replace('UNC\\', '\\\\') -eq \$target)) { exit 0 } else { exit 1 }" >/dev/null 2>&1; then
    return 0
  fi

  ps_script="\
    \$ErrorActionPreference = 'Stop'; \
    \$link = '$link_path_win'; \
    \$target = '$target_path_win'; \
    \$parent = Split-Path -Parent \$link; \
    if (\$parent -and -not (Test-Path -LiteralPath \$parent)) { New-Item -ItemType Directory -Force \$parent | Out-Null; } \
    if (Get-Item -LiteralPath \$link -Force -ErrorAction SilentlyContinue) { \
      throw 'The existing path was left untouched.'; \
    } \
    New-Item -ItemType SymbolicLink -Path \$link -Target \$target | Out-Null"

  local error
  if ! error=$("$POWERSHELL_EXE" -NoProfile -NonInteractive -Command "$ps_script" 2>&1); then
    if [[ $error == *NewItemSymbolicLinkElevationRequired* || $error == *UnauthorizedAccessException* || $error == *'Administrator privilege required'* ]]; then
      local encoded
      encoded=$(printf '%s' "$ps_script" | iconv -f UTF-8 -t UTF-16LE | base64 -w0) || return 1
      printf 'Approve the Windows UAC prompt to create %s.\n' "$link_path_win"
      if "$POWERSHELL_EXE" -NoProfile -NonInteractive -Command "
        try {
          \$child = Start-Process -FilePath (Join-Path \$PSHOME 'powershell.exe') -Verb RunAs \
            -ArgumentList '-NoProfile', '-NonInteractive', '-EncodedCommand', '$encoded' \
            -WindowStyle Hidden -Wait -PassThru -ErrorAction Stop
          exit \$child.ExitCode
        } catch {
          [Console]::Error.WriteLine(\$_.Exception.Message)
          exit 1
        }"; then
        printf 'Created %s -> %s\n' "$link_path_win" "$target_path_win"
        return 0
      fi
      printf 'Skipping optional %s link. Use %s directly.\n' "$link_path_win" "$target_path_win" >&2
      return 1
    fi
    printf 'Skipping optional %s link. Use %s directly.\n' "$link_path_win" "$target_path_win" >&2
    [[ -z $error ]] || printf '%s\n' "$error" >&2
    return 1
  fi
}

copy_windows_file() {
  local source_path="$1"
  local target_path="$2"

  if [[ ! -f $source_path ]] || cmp -s -- "$source_path" "$target_path"; then
    return 0
  fi
  if [[ -e $target_path || -L $target_path ]]; then
    local backup="$target_path.backup" suffix=0
    while [[ -e $backup || -L $backup ]]; do
      ((suffix += 1))
      backup="$target_path.backup.$suffix"
    done
    if [[ -d $target_path && ! -L $target_path ]] || ! mv -T -- "$target_path" "$backup"; then
      echo "Could not back up $target_path. Skipping." >&2
      return 0
    fi
  fi
  cp -T -- "$source_path" "$target_path" || {
    echo "Could not copy $source_path to $target_path. Skipping."
    return 0
  }
}

install_virtual_desktop_accessor() (
  # x64 DLL used by config/wsl/autohotkey.ahk (Windows 11 24H2 or later).
  dll="/mnt/c/Users/$USER_NAME/AppData/Local/AutoHotkey/VirtualDesktopAccessor/VirtualDesktopAccessor.dll"
  [[ ! -e "$dll" && ! -L "$dll" ]] || exit 0

  mkdir -p -- "$(dirname -- "$dll")" || exit 1
  temp=$(mktemp -- "$dll.XXXXXX") || exit 1
  trap 'rm -f -- "$temp"' EXIT

  url='https://github.com/Ciantic/VirtualDesktopAccessor/releases/download/2024-12-16-windows11/VirtualDesktopAccessor.dll'
  sha256='8740c572a1c000e3b87ffeb1e4c397eae9af3bd4a2abdc3bcffacab4493f8ff5'
  curl --fail --silent --show-error --location --max-time 60 --output "$temp" "$url" || exit 1
  if ! printf '%s  %s\n' "$sha256" "$temp" | sha256sum --check --status; then
    printf '%s\n' 'VirtualDesktopAccessor.dll checksum mismatch.' >&2
    exit 1
  fi
  mv -T --no-clobber -- "$temp" "$dll"
)

# Retained for reference. The Windows bootstrap uses Limusic and does not call this.
configure_windows_spicetify() {
  echo "Setting up Spicetify on Windows..."
  if [ -n "$POWERSHELL_EXE" ]; then
  "$POWERSHELL_EXE" -NoProfile -ExecutionPolicy Bypass -Command "\
    \$ErrorActionPreference = 'Continue'; \
    \$spotify = 'C:\\Users\\$USER_NAME\\AppData\\Roaming\\Spotify\\Spotify.exe'; \
    \$spotifyDir = 'C:\\Users\\$USER_NAME\\AppData\\Roaming\\Spotify'; \
    \$prefs = 'C:\\Users\\$USER_NAME\\AppData\\Roaming\\Spotify\\prefs'; \
    \$spicetifyExe = 'C:\\Users\\$USER_NAME\\AppData\\Local\\spicetify\\spicetify.exe'; \
    \$spicetifyVersion = 'lucid-adblock-hidepodcasts-keyboard-shuffle-newreleases-ncs-rotating-v1'; \
    \$spicetifyMarker = Join-Path \$env:APPDATA 'spicetify\\.dotfiles-applied'; \
    if (Test-Path \$spotify) { \
      if (-not (Test-Path \$spicetifyExe)) { \
        try { Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/spicetify/cli/main/install.ps1' | Invoke-Expression } catch { Write-Output \$_.Exception.Message }; \
      } \
      \$env:PATH = \$env:PATH + ';' + \$env:LOCALAPPDATA + '\\spicetify'; \
      if (Test-Path \$spicetifyExe) { \
        if ((Test-Path \$spicetifyMarker) -and ((Get-Content \$spicetifyMarker -Raw).Trim() -eq \$spicetifyVersion)) { \
          Write-Output 'Spicetify already applied; skipping.'; \
        } else { \
        if (-not (Test-Path \$prefs)) { \
          Write-Output 'Starting Spotify once so it can create prefs...'; \
          Start-Process -FilePath \$spotify; \
          for (\$i = 0; \$i -lt 30 -and -not (Test-Path \$prefs); \$i++) { Start-Sleep -Seconds 2 }; \
          Stop-Process -Name Spotify -Force -ErrorAction SilentlyContinue; \
        } \
        if (Test-Path \$prefs) { \
          & \$spicetifyExe config spotify_path \$spotifyDir; \
          & \$spicetifyExe config prefs_path \$prefs; \
          & \$spicetifyExe config current_theme marketplace; \
          if (-not (Test-Path (Join-Path \$env:APPDATA 'spicetify\\CustomApps\\marketplace'))) { \
            try { Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/spicetify/spicetify-marketplace/main/resources/install.ps1' | Invoke-Expression } catch { Write-Output \$_.Exception.Message }; \
          } \
          \$themeDir = Join-Path \$env:APPDATA 'spicetify\\Themes\\Lucid'; \
          New-Item -ItemType Directory -Force \$themeDir | Out-Null; \
          Invoke-WebRequest -UseBasicParsing 'https://spicetify-lucid.sanooj.uk/spice/user.css' -OutFile (Join-Path \$themeDir 'user.css'); \
          Invoke-WebRequest -UseBasicParsing 'https://spicetify-lucid.sanooj.uk/spice/color.ini' -OutFile (Join-Path \$themeDir 'color.ini'); \
          Invoke-WebRequest -UseBasicParsing 'https://spicetify-lucid.sanooj.uk/spice/theme.js' -OutFile (Join-Path \$themeDir 'theme.js'); \
          Add-Content -Path (Join-Path \$themeDir 'user.css') -Value '@keyframes rotating {from {transform: rotate(0deg);}to {transform: rotate(360deg);}}.cover-art, .main-nowPlayingView-coverArtContainer::after, .main-nowPlayingView-coverArtContainer::before {animation: rotating 10s linear infinite;border-radius: 50%;}.cover-art {clip-path: circle(50% at 50% 50%);} .main-nowPlayingBar-left button {background: transparent;} .main-nowPlayingView-coverArt {box-shadow:none; filter: drop-shadow(0 9px 9px rgba(0,0,0,.271));}'; \
          \$extensionDir = Join-Path \$env:APPDATA 'spicetify\\Extensions'; \
          New-Item -ItemType Directory -Force \$extensionDir | Out-Null; \
          Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/spicetify/cli/main/Extensions/keyboardShortcut.js' -OutFile (Join-Path \$extensionDir 'keyboardShortcut.js'); \
          Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/spicetify/cli/main/Extensions/shuffle%2B.js' -OutFile (Join-Path \$extensionDir 'shuffle+.js'); \
          Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/rxri/spicetify-extensions/main/adblock/adblock.js' -OutFile (Join-Path \$extensionDir 'adblock.js'); \
          Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/theRealPadster/spicetify-hide-podcasts/main/hidePodcasts.js' -OutFile (Join-Path \$extensionDir 'hidePodcasts.js'); \
          \$tmp = Join-Path \$env:TEMP 'spicetify-cli-main.zip'; \
          \$extract = Join-Path \$env:TEMP 'spicetify-cli-main'; \
          Remove-Item -Recurse -Force \$extract -ErrorAction SilentlyContinue; \
          try { \
            Invoke-WebRequest -UseBasicParsing 'https://github.com/spicetify/cli/archive/refs/heads/main.zip' -OutFile \$tmp; \
            Expand-Archive -Force \$tmp \$extract; \
            \$newReleases = Join-Path \$extract 'cli-main\\CustomApps\\new-releases'; \
            if (Test-Path \$newReleases) { Copy-Item -Recurse -Force \$newReleases (Join-Path \$env:APPDATA 'spicetify\\CustomApps\\new-releases') } \
          } catch { Write-Output ('Skipping new-releases refresh: ' + \$_.Exception.Message) }; \
          Remove-Item -Force \$tmp -ErrorAction SilentlyContinue; \
          Remove-Item -Recurse -Force \$extract -ErrorAction SilentlyContinue; \
          \$ncsDir = Join-Path \$env:APPDATA 'spicetify\\CustomApps\\ncs-visualizer'; \
          New-Item -ItemType Directory -Force \$ncsDir | Out-Null; \
          try { \
            Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/Konsl/spicetify-ncs-visualizer/dist/manifest.json' -OutFile (Join-Path \$ncsDir 'manifest.json'); \
            Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/Konsl/spicetify-ncs-visualizer/dist/index.js' -OutFile (Join-Path \$ncsDir 'index.js'); \
            Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/Konsl/spicetify-ncs-visualizer/dist/style.css' -OutFile (Join-Path \$ncsDir 'style.css'); \
          } catch { Write-Output ('Skipping ncs-visualizer refresh: ' + \$_.Exception.Message) }; \
          & \$spicetifyExe config current_theme Lucid; \
          & \$spicetifyExe config color_scheme dark; \
          & \$spicetifyExe config inject_css 1 inject_theme_js 1 replace_colors 1; \
          & \$spicetifyExe config extensions 'adblock.js|hidePodcasts.js|keyboardShortcut.js|shuffle+.js'; \
          & \$spicetifyExe config custom_apps 'marketplace|new-releases|ncs-visualizer'; \
          & \$spicetifyExe backup apply; \
          & \$spicetifyExe apply; \
          Set-Content -Path \$spicetifyMarker -Value \$spicetifyVersion; \
        } else { \
          Write-Output 'Spotify prefs still missing; open Spotify once, wait for it to finish first launch, then rerun bootstrap.'; \
        } \
        } \
      } \
    } else { \
      Write-Output 'Spotify executable not found yet; rerun bootstrap after Spotify finishes installing.'; \
    }" || true
  else
    echo "Skipping Spicetify setup because PowerShell is unavailable."
  fi
}

if [ -d "/mnt/c/Users/$USER_NAME" ]; then
  echo "Copying Windows config files from WSL dotfiles..."
  ensure_windows_symlink \
    "$WINDOWS_HOME_LINK" \
    "$HOME" \
    "C:\\home" \
    "$(wslpath -w "$HOME")" || true

  mkdir -p "/mnt/c/Users/$USER_NAME/AppData/Roaming/rex"
  copy_windows_file "$DOTFILES/config/wsl/rex.lua" "/mnt/c/Users/$USER_NAME/AppData/Roaming/rex/init.lua"

  install_virtual_desktop_accessor ||
    printf '%s\n' 'Could not install VirtualDesktopAccessor.dll; desktop hotkeys require it.' >&2

  mkdir -p "$WINDOWS_AHK_DIR"
  copy_windows_file "$DOTFILES/config/wsl/autohotkey.ahk" "$WINDOWS_AHK_SCRIPT"

  if [ -f "$WINDOWS_STARTUP_DIR/autohotkey.ahk" ]; then
    echo 'Existing autohotkey.ahk in Windows Startup; not adding a second entry.'
  elif [ -d "$WINDOWS_STARTUP_DIR" ]; then
    copy_windows_file "$DOTFILES/config/wsl/autohotkey.ahk" "$WINDOWS_STARTUP_DIR/wsl.ahk"
    echo "AutoHotkey startup file: C:\\Users\\$USER_NAME\\AppData\\Roaming\\Microsoft\\Windows\\Start Menu\\Programs\\Startup\\wsl.ahk"
  fi
  echo "AutoHotkey file: C:\\Users\\$USER_NAME\\.config\\autohotkey\\wsl.ahk"

  if [ -n "$POWERSHELL_EXE" ]; then
  "$POWERSHELL_EXE" -NoProfile -NonInteractive -Command "\
    \$script = 'C:\\Users\\$USER_NAME\\.config\\autohotkey\\wsl.ahk'; \
    \$exe = 'C:\\Users\\$USER_NAME\\AppData\\Local\\Programs\\AutoHotkey\\v2\\AutoHotkey64.exe'; \
    \$running = Get-Process -Name 'AutoHotkey*' -ErrorAction SilentlyContinue; \
    if (\$running) { \
      Write-Output 'Reloading AutoHotkey script if permissions allow.'; \
      Stop-Process -Name 'AutoHotkey*' -Force -ErrorAction SilentlyContinue; \
      Start-Sleep -Milliseconds 300; \
      \$stillRunning = Get-Process -Name 'AutoHotkey*' -ErrorAction SilentlyContinue; \
      if (\$stillRunning) { \
        Write-Output 'AutoHotkey is still running, likely elevated. Skipping duplicate launch.'; \
      } elseif ((Test-Path \$exe) -and (Test-Path \$script)) { \
        Start-Process -FilePath \$exe -ArgumentList ('\"' + \$script + '\"'); \
      } \
    } elseif ((Test-Path \$exe) -and (Test-Path \$script)) { \
      Start-Process -FilePath \$exe -ArgumentList ('\"' + \$script + '\"'); \
    }" || true
  else
    echo "Skipping AutoHotkey launch because PowerShell is unavailable."
  fi
fi

if [ -d "$WALLPAPERS_DIR" ] && [ -d "/mnt/c/Users/$USER_NAME/Pictures" ]; then
  echo "Syncing wallpapers to Windows Pictures..."
  mkdir -p "$WINDOWS_WALLPAPERS_DIR"
  for item in "$WALLPAPERS_DIR"/* "$WALLPAPERS_DIR"/.[!.]* "$WALLPAPERS_DIR"/..?*; do
    [ -e "$item" ] || continue
    [ "$(basename "$item")" = ".git" ] && continue
    cp -a "$item" "$WINDOWS_WALLPAPERS_DIR"/
  done
fi

echo '=== Windows setup complete ==='
