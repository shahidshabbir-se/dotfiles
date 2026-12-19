{ pkgs }: {
  enable = true;
  enableZshIntegration = true;
  tmux.enableShellIntegration = false;
  # use fd for speed
  defaultCommand = "fd --type f --hidden --exclude .git";
  changeDirWidget.command = "fd --type d --hidden --exclude .git";
  fileWidget.command = "fd --type f --hidden --exclude .git";
}
