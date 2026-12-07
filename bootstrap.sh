#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "==> 1. Ensuring at least 8GB swap..."
SWAP_MB=$(free -m | awk "/^Swap:/ {print \$2}")
if [[ "${SWAP_MB:-0}" -lt 7500 ]]; then
  sudo swapoff -a || true
  sudo rm -f /swapfile
  sudo sed -i "\|^/swapfile |d" /etc/fstab
  if [[ "$(findmnt -no FSTYPE /)" == "btrfs" ]]; then
    sudo btrfs filesystem mkswapfile --size 8G --uuid clear /swapfile
  else
    sudo dd if=/dev/zero of=/swapfile bs=1M count=8192 status=progress
    sudo chmod 600 /swapfile
    sudo mkswap /swapfile
  fi
  sudo swapon /swapfile
  echo "/swapfile none swap defaults 0 0" | sudo tee -a /etc/fstab >/dev/null
fi

echo "==> 2. Installing git, base-devel, yay, and AUR packages..."
sudo pacman -S --needed --noconfirm git base-devel
if ! command -v yay >/dev/null 2>&1; then
  tmpdir="$(mktemp -d)"
  git clone https://aur.archlinux.org/yay.git "$tmpdir/yay"
  (cd "$tmpdir/yay" && makepkg -si --noconfirm)
  rm -rf "$tmpdir"
fi
if [[ -f "$REPO_DIR/aur-packages.txt" ]]; then
  yay -S --needed --noconfirm - < "$REPO_DIR/aur-packages.txt"
fi

echo "==> 3. Installing end-4 illogical-impulse dotfiles..."
bash <(curl -s https://ii.clsty.link/get)

echo "==> 4. Layering custom rice overrides on top..."
if [[ -d "$REPO_DIR/overrides/.config" ]]; then
  mkdir -p "$HOME/.config"
  cp -rT "$REPO_DIR/overrides/.config" "$HOME/.config"
fi

echo "==> 5. Installing GRUB theme..."
if [[ -d "$REPO_DIR/grub-theme" ]]; then
  sudo mkdir -p /boot/grub/themes/lain
  sudo cp -rT "$REPO_DIR/grub-theme" /boot/grub/themes/lain
  sudo sed -i "/^GRUB_THEME=/d" /etc/default/grub
  echo "GRUB_THEME=\"/boot/grub/themes/lain/theme.txt\"" | sudo tee -a /etc/default/grub >/dev/null
  sudo grub-mkconfig -o /boot/grub/grub.cfg
fi

echo "All done! Reboot to load your GRUB theme and full rice."
