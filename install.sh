#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
TARGET_USER="$(id -un)"
TARGET_GROUP="$(id -gn)"
TARGET_HOME="${HOME:?HOME is not set}"

SHARED_DIR="/var/lib/wallpaper-rotation"
SOURCE_DIR="${TARGET_HOME}/Pictures/Wallpapers/rotation"
HELPER="${TARGET_HOME}/.local/bin/wallpaper-rotation"
CONFIG_DIR="${TARGET_HOME}/.config/wallpaper-rotation"
BACKUP_DIR="${TARGET_HOME}/.local/state/kde-wallpaper-rotation/backup"
USER_UNIT_DIR="${TARGET_HOME}/.config/systemd/user"
SYSTEM_UNIT_DIR="/etc/systemd/system"

say() { printf '%s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<'EOF'
Usage: ./install.sh

Installs the KDE wallpaper rotation helper for the current user.
Run as your normal desktop user, NOT with sudo. The script asks for sudo
only when writing system files.
EOF
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi
if [[ $# -gt 0 ]]; then
  usage >&2
  exit 2
fi
if [[ ${EUID} -eq 0 ]]; then
  die "run this installer as your normal user, not as root or with sudo"
fi

for cmd in python3 systemctl kwriteconfig6 plasma-apply-wallpaperimage sudo; do
  command -v "$cmd" >/dev/null 2>&1 || die "required command not found: $cmd"
done

systemctl cat plasmalogin.service >/dev/null 2>&1 \
  || die "plasmalogin.service not found; this project requires KDE Plasma Login Manager"

[[ -f "${REPO_DIR}/wallpaper-rotation" ]] || die "missing ${REPO_DIR}/wallpaper-rotation"
[[ -f "${REPO_DIR}/templates/plasmalogin.conf" ]] || die "missing templates/plasmalogin.conf"

if [[ "${XDG_CURRENT_DESKTOP:-}" != *KDE* ]]; then
  say "Warning: XDG_CURRENT_DESKTOP is '${XDG_CURRENT_DESKTOP:-unset}', not KDE."
  say "         Run the installer from your Plasma desktop session so the first apply works."
fi

mkdir -p "$SOURCE_DIR"
shopt -s nullglob nocaseglob
images=("$SOURCE_DIR"/*.jpg "$SOURCE_DIR"/*.jpeg "$SOURCE_DIR"/*.png "$SOURCE_DIR"/*.webp)
shopt -u nullglob nocaseglob
if [[ ${#images[@]} -eq 0 ]]; then
  cat >&2 <<EOF
error: no supported wallpapers found in:
  $SOURCE_DIR

Add at least one .jpg, .jpeg, .png, or .webp file directly to that folder
(subfolders are not scanned), then run ./install.sh again.
EOF
  exit 1
fi

say "==> Backing up existing configs to $BACKUP_DIR"
mkdir -p "$BACKUP_DIR" "${TARGET_HOME}/.local/bin" "$CONFIG_DIR" "$USER_UNIT_DIR"

backup_user_file() {
  local src="$1" name
  name="$(basename "$src")"
  if [[ -e "$src" && ! -e "${BACKUP_DIR}/${name}" ]]; then
    cp -a "$src" "${BACKUP_DIR}/${name}"
  fi
}
backup_user_file "${TARGET_HOME}/.config/kscreenlockerrc"
backup_user_file "${TARGET_HOME}/.config/plasma-org.kde.plasma.desktop-appletsrc"
backup_user_file "${TARGET_HOME}/.config/plasmarc"

say "==> Copying helper and initializing configuration"
install -m 0755 "${REPO_DIR}/wallpaper-rotation" "$HELPER"
"$HELPER" status >/dev/null

render() {
  sed -e "s|@USER@|${TARGET_USER}|g" \
      -e "s|@GROUP@|${TARGET_GROUP}|g" \
      -e "s|@HOME@|${TARGET_HOME}|g" \
      "$1" > "$2"
}

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT
render "${REPO_DIR}/templates/system/wallpaper-rotation-prepare.service.in" \
  "${TMP_DIR}/wallpaper-rotation-prepare.service"

say "==> Requesting sudo for system-level setup"
sudo -v

if sudo test -e /etc/plasmalogin.conf && ! sudo test -e "${BACKUP_DIR}/plasmalogin.conf"; then
  sudo cp -a /etc/plasmalogin.conf "${BACKUP_DIR}/plasmalogin.conf"
fi

say "==> Creating shared wallpaper directory and login-screen config"
sudo install -d -m 0755 -o "$TARGET_USER" -g "$TARGET_GROUP" "$SHARED_DIR"
sudo install -o root -g root -m 0644 "${REPO_DIR}/templates/plasmalogin.conf" /etc/plasmalogin.conf

say "==> Installing system prepare service and timer"
sudo install -o root -g root -m 0644 "${TMP_DIR}/wallpaper-rotation-prepare.service" \
  "${SYSTEM_UNIT_DIR}/wallpaper-rotation-prepare.service"
sudo install -o root -g root -m 0644 "${REPO_DIR}/templates/system/wallpaper-rotation-prepare.timer" \
  "${SYSTEM_UNIT_DIR}/wallpaper-rotation-prepare.timer"
sudo systemctl daemon-reload
sudo systemctl enable --now wallpaper-rotation-prepare.service wallpaper-rotation-prepare.timer

say "==> Configuring lock screen"
kwriteconfig6 --file kscreenlockerrc --group Greeter --key WallpaperPlugin org.kde.image
kwriteconfig6 --file kscreenlockerrc --group Greeter --group Wallpaper --group org.kde.image --group General --key Image file:///var/lib/wallpaper-rotation/current
kwriteconfig6 --file kscreenlockerrc --group Greeter --group Wallpaper --group org.kde.image --group General --key FillMode 2
chmod 600 "${TARGET_HOME}/.config/kscreenlockerrc"

say "==> Installing user service and timer"
render "${REPO_DIR}/templates/user/wallpaper-rotation.service.in" \
  "${USER_UNIT_DIR}/wallpaper-rotation.service"
install -m 0644 "${REPO_DIR}/templates/user/wallpaper-rotation.timer" \
  "${USER_UNIT_DIR}/wallpaper-rotation.timer"
systemctl --user daemon-reload

say "==> Applying today's wallpaper to the desktop"
"$HELPER" apply

systemctl --user enable --now wallpaper-rotation.timer

say
say "==> Installed."
say "    Backups: $BACKUP_DIR"
say "    Add/remove wallpapers later, then run: wallpaper-rotation reshuffle"
say "    Do not click Apply in System Settings > Login Screen; it overwrites the shared login config."
say
"$HELPER" status
