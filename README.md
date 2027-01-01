# KDE Wallpaper Rotation

Keep the KDE Plasma desktop, lock screen, and Plasma Login Manager (`plasmalogin`) login screen on the same wallpaper. A curated folder of wallpapers is shuffled into a playlist and rotated on a schedule — by default, one wallpaper every **3 calendar days at 00:00 local time**.

> **Scope:** KDE Plasma 6.8+ with **Plasma Login Manager** (`plasmalogin.service`). Tested on Fedora 45 (Plasma 6.8.4, systemd 262, Python 3.15). Not a GNOME or SDDM solution.

## Compatibility

- **Tested:** Fedora 45, KDE Plasma 6.8.4 on Wayland, systemd 262, Python 3.15.
- **Expected to work:** systemd-based distributions with KDE Plasma 6.8+ using **Plasma Login Manager** (`plasmalogin.service`) and the required KDE CLI tools (`plasma-apply-wallpaperimage`, `kwriteconfig6`). This includes newer Fedora KDE releases; other distributions work only if configured with Plasma Login Manager.
- **Desktop environments:** KDE Plasma only. Not GNOME, XFCE, Cinnamon, MATE, LXQt, or other desktop environments.
- **Not supported as-is:** Plasma versions below 6.8, SDDM-based setups (regardless of distribution) unless configured to use Plasma Login Manager, non-systemd distributions, NixOS/Guix or nonstandard `/usr/bin` paths, and non-Linux systems.

Only Fedora 45 KDE Plasma 6.8.4 Wayland has been tested; other setups are expected to work only where the requirements above are met.

## Features

- Desktop, lock screen, and login screen share one active image.
- Curated flat folder; supports `.jpg`, `.jpeg`, `.png`, `.webp`.
- Shuffled playlist, no repeats until every image has been used.
- Configurable interval (default 3 days).
- Boot-time prepare service ordered before `plasmalogin.service`, so the login screen is correct even after a missed rotation while the PC was off.
- User timer applies the desktop wallpaper at login and at midnight.
- CLI helper: `status`, `apply`, `reshuffle`.
- Installer with first-run backups and an uninstaller.

## How it works

```text
~/Pictures/Wallpapers/rotation/
        │  shuffled playlist + 3-day slot
        ▼
/var/lib/wallpaper-rotation/active/slot-<slot>-<hash>.<ext>
        ▲
/var/lib/wallpaper-rotation/current  (relative symlink)
        ├── desktop: plasma-apply-wallpaperimage → active path
        ├── lock:    ~/.config/kscreenlockerrc → file:///var/lib/wallpaper-rotation/current
        └── login:   /etc/plasmalogin.conf      → file:///var/lib/wallpaper-rotation/current
```

- **Playlist:** all supported images in the source folder are shuffled once and stored in `config.json`. With `N` images, the cycle lasts `N × interval_days` days.
- **Slot:** the active slot is the number of complete `interval_days` periods since `anchor` (local midnight).
- **Shared copy:** only the current and previous active files are kept. `current` is updated atomically, so readers never see a half-written image.
- **System prepare service:** `/etc/systemd/system/wallpaper-rotation-prepare.service` runs as you before `plasmalogin.service` at boot. Its timer triggers a daily check at 00:00 and catches up missed runs.
- **User service:** `wallpaper-rotation.service` runs `wallpaper-rotation apply` shortly after login and at midnight to update the running Plasma desktop.
- Both services are daily no-ops when the slot hasn't changed. File locking keeps concurrent runs safe.

## Requirements

- KDE Plasma 6.8+ using **Plasma Login Manager** (`plasmalogin.service`)
- systemd user manager (normal Plasma Wayland session)
- Python 3.9+ (standard library only)
- `plasma-apply-wallpaperimage`, `kwriteconfig6`, `sudo`
- Optional for verification: `gdbus`, `loginctl`

## Installation

> The repository is private. `gh repo clone` requires GitHub CLI authentication.

```bash
gh repo clone kywzallthwin/kde-wallpaper-rotation
cd kde-wallpaper-rotation
chmod +x install.sh uninstall.sh wallpaper-rotation

mkdir -p ~/Pictures/Wallpapers/rotation
# Add your .jpg/.jpeg/.png/.webp files directly to that folder, then:
./install.sh
```

The installer must be run as your **normal user**, not with `sudo`. It will:

1. Verify Plasma Login Manager and required commands exist.
2. Verify the wallpaper folder contains at least one supported image.
3. Back up existing configs (first run only) to `~/.local/state/kde-wallpaper-rotation/backup/`.
4. Copy the helper to `~/.local/bin/wallpaper-rotation` and initialize `~/.config/wallpaper-rotation/config.json`.
5. Ask for sudo once to:
   - create `/var/lib/wallpaper-rotation` owned by you,
   - install `/etc/plasmalogin.conf`,
   - install and enable the system prepare service and timer.
6. Point `~/.config/kscreenlockerrc` at the shared image.
7. Install the user service and timer, apply today's wallpaper, and enable the user timer.

Run it from your Plasma desktop session so the initial desktop apply can talk to `plasmashell`.

## Usage

| Command | Purpose |
| --- | --- |
| `wallpaper-rotation status` | Show current image, playlist position, next change, shared link, and timer health |
| `wallpaper-rotation apply` | Prepare today's image and apply it to the desktop (also resyncs shared link) |
| `wallpaper-rotation reshuffle` | Rebuild a shuffled playlist from the source folder, restart the schedule from today, and apply |
| `wallpaper-rotation prepare` | Internal: update shared copy and symlink only (used by the system prepare service) |

After adding or removing wallpapers in `~/Pictures/Wallpapers/rotation`, run:

```bash
wallpaper-rotation reshuffle
```

To preview the next playlist item without waiting:

```bash
WALLPAPER_ROTATION_SLOT=1 wallpaper-rotation apply   # forced test slot
wallpaper-rotation apply                            # restore today's scheduled image
```

## Configuration

`~/.config/wallpaper-rotation/config.json` is created automatically (mode `0600`):

```json
{
  "source_dir": "/home/you/Pictures/Wallpapers/rotation",
  "shared_dir": "/var/lib/wallpaper-rotation",
  "interval_days": 3,
  "anchor": "2026-12-20",
  "playlist": ["abstract-swirls.jpg", "aesthetic.jpg"]
}
```

- `interval_days` — days per wallpaper (positive integer, default `3`).
- `anchor` — local date when the schedule starts (`YYYY-MM-DD`). The first change happens at `anchor + interval_days` at 00:00. `reshuffle` resets it to today.
- `source_dir` — flat wallpaper folder. Hidden files, subfolders, and unsupported formats are ignored.
- `shared_dir` — shared runtime folder; change only if you also update `/etc/plasmalogin.conf` and `kscreenlockerrc`.
- `playlist` — filenames in play order. Edit only via `reshuffle`, or hand-edit if you know what you're doing.

To change the interval, edit `interval_days`, set `"anchor"` to today's date, save, then run `wallpaper-rotation apply`.

## Installed files

| Path | Purpose |
| --- | --- |
| `~/.local/bin/wallpaper-rotation` | CLI helper |
| `~/.config/wallpaper-rotation/config.json` | Settings and shuffled playlist |
| `~/.config/systemd/user/wallpaper-rotation.service` | Applies wallpaper to the running desktop |
| `~/.config/systemd/user/wallpaper-rotation.timer` | Triggers user service at login and 00:00 |
| `~/.config/kscreenlockerrc` | Lock-screen settings (modified) |
| `/etc/plasmalogin.conf` | Login-screen wallpaper config |
| `/etc/systemd/system/wallpaper-rotation-prepare.service` | Prepares shared image before login screen |
| `/etc/systemd/system/wallpaper-rotation-prepare.timer` | Daily check/catch-up for the prepare service |
| `/var/lib/wallpaper-rotation/current` | Stable symlink to the active image |
| `/var/lib/wallpaper-rotation/active/` | Active copy and previous active copy |

Backups made on first install live in `~/.local/state/kde-wallpaper-rotation/backup/`.

## Verification

```bash
wallpaper-rotation status
```

Check the live desktop config:

```bash
gdbus call --session --dest org.kde.plasmashell --object-path /PlasmaShell --method org.kde.PlasmaShell.evaluateScript 'var ds=desktops(); var out=[]; for (var i=0;i<ds.length;i++){var d=ds[i]; d.currentConfigGroup=["Wallpaper","org.kde.image","General"]; out.push(d.wallpaperPlugin+" | "+d.readConfig("Image"));} print(out.join(" || "));'
```

Every entry should be `org.kde.image | file:///var/lib/wallpaper-rotation/active/slot-...`.

Check the greeter can read the shared image:

```bash
sudo -u plasmalogin test -r /var/lib/wallpaper-rotation/current && echo "greeter can read the wallpaper"
```

Check timers:

```bash
systemctl list-timers --all --no-pager | grep wallpaper-rotation
systemctl --user list-timers --all --no-pager | grep wallpaper-rotation
```

Visual checks:

1. `loginctl lock-session` (or `Super+L`): lock screen should match the desktop.
2. Log out or reboot: login screen should match. Log back in afterward.

For a one-shot service, `inactive (dead)` with `status=0/SUCCESS` is normal. The timer line shows the next *check* (often the next midnight); the wallpaper changes only when the 3-day slot changes, shown by `Next scheduled change` in `wallpaper-rotation status`.

## Limitations

- **KDE Plasma / Plasma Login Manager only.** GNOME, SDDM, and other display managers need a different backend.
- Don't click **Apply** in System Settings → Login Screen. That module overwrites `/etc/plasmalogin.conf` and copies a single static image, breaking the rotation.
- Don't change desktop or lock-screen wallpapers individually via Settings; use `wallpaper-rotation apply` to resync.
- If rotation happens while the screen is already locked or sitting on the login screen, that visible screen keeps the old image until the next lock, logout, or greeter start. The running desktop updates within about a minute.
- The shared image is world-readable under `/var/lib/wallpaper-rotation` so the unprivileged `plasmalogin` greeter account can load it.
- The installer replaces `/etc/plasmalogin.conf` with the wallpaper-only config (backed up first). Merge custom Plasma Login settings manually if you have any.

## Troubleshooting

- **Shared folder missing / not writable:**
  ```bash
  ls -ld /var/lib/wallpaper-rotation
  ```
  It should be owned by you with mode `0755`. Re-run `./install.sh` or fix with `sudo install -d -m 0755 -o "$USER" -g "$(id -gn)" /var/lib/wallpaper-rotation`.

- **System prepare service failed:**
  ```bash
  systemctl status wallpaper-rotation-prepare.service --no-pager
  journalctl -u wallpaper-rotation-prepare.service -n 50 --no-pager
  ```

- **Desktop didn't update:**
  ```bash
  wallpaper-rotation apply
  journalctl --user -u wallpaper-rotation.service -n 30 --no-pager
  ```
  Make sure you're in a Plasma session and `plasmashell` is running.

- **Login screen shows the old wallpaper:** log out/reboot again after checking:
  ```bash
  cat /etc/plasmalogin.conf
  readlink -f /var/lib/wallpaper-rotation/current
  systemctl status wallpaper-rotation-prepare.service --no-pager
  ```

- **Lock screen is stale:** unlock and lock again; the lock screen loads the image when it starts.

## Uninstall

```bash
./uninstall.sh        # asks for confirmation
./uninstall.sh --yes  # no prompt
```

It disables and removes the user and system units, removes `/var/lib/wallpaper-rotation`, the helper, and its config, and restores `kscreenlockerrc` and `/etc/plasmalogin.conf` from `~/.local/state/kde-wallpaper-rotation/backup/`. Your wallpapers and backups are kept. The desktop remains on the last image until you choose another one in System Settings → Wallpaper.

## License

MIT — see [LICENSE](LICENSE).
