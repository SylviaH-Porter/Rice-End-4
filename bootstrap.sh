#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
EVA_PROFILE="1080p" # Change to 720p or 1440p if needed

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

echo "==> 3. Installing end-4 illogical-impulse base..."
bash <(curl -s https://ii.clsty.link/get)

echo "==> 4. Installing pctrade/end4-pC and setting it as default..."
END4_PC_DIR="$HOME/.config/quickshell/end4-pC"
mkdir -p "$HOME/.config/quickshell"
if [[ -d "$END4_PC_DIR/.git" ]]; then
  # Reset our local QUICKSHELL_CONFIG_NAME patch before pulling, then re-apply below
  git -C "$END4_PC_DIR" checkout -- scripts/
  git -C "$END4_PC_DIR" pull --ff-only
else
  rm -rf "$END4_PC_DIR"
  git clone https://github.com/pctrade/end4-pC.git "$END4_PC_DIR"
fi

# Patch end4-pC's own theming/wallpaper scripts so they target end4-pC instead of ii
grep -rlZ 'QUICKSHELL_CONFIG_NAME="ii"' "$END4_PC_DIR/scripts" \
  | xargs -0 -r sed -i 's/QUICKSHELL_CONFIG_NAME="ii"/QUICKSHELL_CONFIG_NAME="end4-pC"/g'
if grep -rq 'QUICKSHELL_CONFIG_NAME="ii"' "$END4_PC_DIR/scripts"; then
  echo "WARNING: Some end4-pC scripts still reference QUICKSHELL_CONFIG_NAME=\"ii\"" >&2
fi

# Switch start-hyprland's default Quickshell config from ii to end4-pC
VARS_FILE="$HOME/.config/hypr/hyprland/variables.lua"
if [[ -f "$VARS_FILE" ]]; then
  sed -i 's/hl\.env("qsConfig",[[:space:]]*"ii")/hl.env("qsConfig", "end4-pC")/' "$VARS_FILE"
fi
if [[ ! -f "$VARS_FILE" ]] || ! grep -q 'qsConfig", "end4-pC"' "$VARS_FILE"; then
  echo "ERROR: qsConfig swap to end4-pC did not apply in $VARS_FILE" >&2
  exit 1
fi

echo "==> 5. Layering custom rice overrides on top..."
if [[ -d "$REPO_DIR/overrides/.config" ]]; then
  mkdir -p "$HOME/.config"
  cp -rT "$REPO_DIR/overrides/.config" "$HOME/.config"
fi

echo "==> 6. Installing all Evangelion GRUB themes + shutdown randomizer..."
if [[ -x "$REPO_DIR/evangelion-project/install.sh" ]]; then
  sudo "$REPO_DIR/evangelion-project/install.sh" eva01 "$EVA_PROFILE"
else
  eva_tmpdir="$(mktemp -d)"
  git clone https://github.com/Aleph1-9012/Evangelion.git "$eva_tmpdir/Evangelion"
  sudo "$eva_tmpdir/Evangelion/install.sh" eva01 "$EVA_PROFILE"
  rm -rf "$eva_tmpdir"
fi

sudo install -Dm755 /dev/stdin /usr/local/bin/eva-random-theme << 'EOF'
#!/usr/bin/env bash
set -euo pipefail

EVA=/usr/local/bin/eva
[[ -x "$EVA" ]] || exit 0

current_theme="$("$EVA" status | awk -F': ' '/^Configured theme:/ {print $2}')"
current_profile="$("$EVA" status | awk -F': ' '/^Display profile:/ {print $2}')"
profile="${current_profile:-1080p}"

mapfile -t themes < <("$EVA" list | awk '{print $1}')
candidates=()
for t in "${themes[@]}"; do
  [[ "$t" == "$current_theme" ]] || candidates+=("$t")
done

if ((${#candidates[@]} == 0)); then
  candidates=("${themes[@]}")
fi

((${#candidates[@]} > 0)) || exit 0
next_theme="${candidates[RANDOM % ${#candidates[@]}]}"
exec "$EVA" set "$next_theme" "$profile"
EOF

sudo install -Dm644 /dev/stdin /etc/systemd/system/eva-random-theme.service << 'EOF'
[Unit]
Description=Randomize Evangelion GRUB theme on shutdown
DefaultDependencies=no
Before=shutdown.target reboot.target halt.target poweroff.target umount.target
RequiresMountsFor=/boot /var/lib/evangelion-grub /usr/local/share/evangelion

[Service]
Type=oneshot
ExecStart=/usr/local/bin/eva-random-theme
TimeoutStartSec=60

[Install]
WantedBy=halt.target reboot.target poweroff.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable eva-random-theme.service

echo "All done! Reboot to load your Evangelion GRUB theme and end4-pC rice."
