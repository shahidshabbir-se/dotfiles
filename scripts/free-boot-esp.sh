#!/usr/bin/env bash
# Free space on the 216M /boot ESP by dropping kernel/initrd copies that belong
# to generations other than the one currently running.
#
# Why: every NixOS generation copies <kernel> + <initrd> (~49M) into
# /boot/kernels. With the default configurationLimit the ESP fills up and
# install-grub fails with "No space left on device".
#
# Safe: the running generation's files are kept, and the next
# `nixos-rebuild switch` regenerates grub.cfg (with configurationLimit = 2),
# so the stale entries disappear for good.
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "error: run this as root" >&2
  exit 1
fi

if [ ! -d /boot/kernels ]; then
  echo "error: /boot/kernels not found" >&2
  exit 1
fi

echo "== before =="
df -h /boot | sed -n '1,2p'

# Store hashes backing the currently booted system.
cur_hashes=$(
  {
    readlink -f /run/current-system/kernel
    readlink -f /run/current-system/initrd
  } | while read -r p; do
      b=$(basename "$p")
      printf '%s\n' "${b%%-*}"
    done
)

echo
echo "keeping store hashes:"
printf '  %s\n' $cur_hashes
echo

freed=0
shopt -s nullglob
for f in /boot/kernels/*; do
  base=$(basename "$f")
  hash=${base%%-*}
  if printf '%s\n' $cur_hashes | grep -qxF "$hash"; then
    echo "keep   $base"
    continue
  fi
  size=$(stat -c %s "$f")
  rm -f -- "$f"
  freed=$((freed + size))
  printf 'delete %s (%.1fM)\n' "$base" "$(awk -v s="$size" 'BEGIN{print s/1048576}')"
done

echo
echo "freed: $(awk -v s="$freed" 'BEGIN{print s/1048576}')M"
echo

echo "== after =="
df -h /boot | sed -n '1,2p'
echo
echo "disk usage by entry in /boot:"
du -sh /boot/* 2>/dev/null | sort -h
echo
echo "leftover systemd-boot files (not used by GRUB, safe to delete if present):"
for d in /boot/loader /boot/EFI/systemd; do
  [ -e "$d" ] && du -sh "$d"
done || true
echo
echo "done. now re-run: sudo nixos-rebuild switch --flake ~/dotfiles#laptop"
