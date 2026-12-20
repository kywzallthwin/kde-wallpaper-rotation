#!/usr/bin/env bash
set -euo pipefail

TARGET_HOME="${HOME:?HOME is not set}"
BACKUP_DIR="${TARGET_HOME}/.local/state/kde-wallpaper-rotation/backup"
HELPER="${TARGET_HOME}/.local/bin/wallpaper-rotation"
CONFIG_DIR="${TARGET_HOME}/.config/wallpaper-rotation"
USER_UNIT_DIR="${TARGET_HOME}/.config/systemd/user"
SHARED_DIR="/var/lib/wallpaper-rotation"

say() { printf '%s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<'EOF'
Usage: ./uninstall.sh [--yes]

Disables and removes the rotating wallpaper services and helper, removes the
shared wallpaper directory, and restores backed-up lock-screen and login configs.
Your wallpapers and backup folder are kept.
EOF
}

ASSUME_YES=0
for arg in "$@"; do
  case "$arg" in
    -h|--help) usage; exit 0 ;;
    -y|--yes) ASSUME_YES=1 ;;
    *) usage >&2; exit 2 ;;
  esac
done

[[ ${EUID} -ne 0 ]] || die "run this uninstaller as your normal user, not as root or with sudo"

if [[ $ASSUME_YES -ne 1 ]]; then
  printf 'This will disable wallpaper rotation, remove /var/lib/wallpaper-rotation and the helper, and restore backups. Continue? [y/N] '
  read -r answer
  case "$answer" in
    y|Y|yes|YES) ;;
    *) say "Cancelled."; exit 0 ;;
  esac
fi

say "==> Stopping and removing user timer/service"
systemctl --user disable --now wallpaper-rotation.timer 2>/dev/null || true
rm -f "$USER_UNIT_DIR/wallpaper-rotation.timer" "$USER_UNIT_DIR/wallpaper-rotation.service"
systemctl --user daemon-reload 2>/dev/null || true

say "==> Stopping and removing system prepare service/timer"
sudo -v
sudo systemctl disable --now wallpaper-rotation-prepare.timer wallpaper-rotation-prepare.service 2>/dev/null || true
sudo rm -f /etc/systemd/system/wallpaper-rotation-prepare.timer /etc/systemd/system/wallpaper-rotation-prepare.service
sudo systemctl daemon-reload

say "==> Removing shared wallpaper directory and helper files"
sudo rm -rf "$SHARED_DIR"
rm -f "$HELPER"
rm -rf "$CONFIG_DIR"

say "==> Restoring backed-up settings"
if [[ -f "$BACKUP_DIR/kscreenlockerrc" ]]; then
  cp -a "$BACKUP_DIR/kscreenlockerrc" "$TARGET_HOME/.config/kscreenlockerrc"
  say "    Restored lock-screen settings"
else
  say "    No lock-screen backup found; left current lock-screen settings unchanged"
fi

if sudo test -f "$BACKUP_DIR/plasmalogin.conf"; then
  sudo cp -a "$BACKUP_DIR/plasmalogin.conf" /etc/plasmalogin.conf
  say "    Restored /etc/plasmalogin.conf"
else
  sudo rm -f /etc/plasmalogin.conf
  say "    No login-screen backup found; removed /etc/plasmalogin.conf"
fi

say
say "==> Uninstalled. Your wallpapers and backups were kept."
say "    Backups: $BACKUP_DIR"
say "    Your desktop wallpaper stays on the last image until you pick a new one in System Settings > Wallpaper."
