#!/usr/bin/env bash
set -Eeuo pipefail

PANEL_DIR="${PANEL_DIR:-/var/www/pterodactyl}"
ARCHIVE="${1:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/HELL-CLOUD-THEME.tar.gz}"
BACKUP_DIR="/root/hell-cloud-backups"

[[ $EUID -eq 0 ]] || { echo 'Run with sudo: sudo bash install.sh'; exit 1; }
[[ -f "$PANEL_DIR/artisan" && -d "$PANEL_DIR/resources" ]] || { echo "Pterodactyl panel not found: $PANEL_DIR"; exit 1; }
[[ -f "$ARCHIVE" ]] || { echo "Archive missing: $ARCHIVE"; exit 1; }
command -v tar >/dev/null || { echo 'tar is required'; exit 1; }

# Only allow the four expected top-level theme directories, with no traversal paths.
if ! tar -tzf "$ARCHIVE" | awk '
  /^\// || /(^|\/)\.\.($|\/)/ {bad=1}
  !/^(public\/css|public\/hell-cloud|resources\/views|resources\/scripts)(\/|$)/ {bad=1}
  END {exit bad}
'; then
  echo 'Archive contains unexpected paths. Aborting.'; exit 1
fi

echo 'This replaces theme-related files in the EXISTING panel.'
echo 'It does not install Pterodactyl, migrate the database, or install custom PHP controllers/routes.'
read -r -p 'Continue? Type INSTALL: ' ANSWER
[[ "$ANSWER" == INSTALL ]] || { echo 'Cancelled.'; exit 1; }

mkdir -p "$BACKUP_DIR"
STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP="$BACKUP_DIR/before-hell-cloud-$STAMP.tar.gz"
(cd "$PANEL_DIR" && tar -czf "$BACKUP" public/css public/hell-cloud resources/views resources/scripts 2>/dev/null) || {
  echo 'Backup failed. No files changed.'; exit 1;
}
echo "Backup saved: $BACKUP"

tar -xzf "$ARCHIVE" -C "$PANEL_DIR" --no-same-owner
cd "$PANEL_DIR"
if command -v yarn >/dev/null && [[ -f package.json ]]; then
  echo 'Building frontend assets...'
  if ! yarn build:production; then
    echo 'Frontend build failed. Check your Pterodactyl version and dependencies.'
    echo "Original theme files backup: $BACKUP"
    exit 1
  fi
else
  echo 'WARNING: yarn unavailable; frontend assets not rebuilt. React theme changes may not appear.'
fi

if command -v php >/dev/null; then
  sudo -u www-data php artisan view:clear || true
  sudo -u www-data php artisan optimize:clear || true
fi

echo 'Theme files applied. Verify the panel in a browser.'
echo "Backup: $BACKUP"
echo 'To restore files: sudo tar -xzf BACKUP_PATH -C /var/www/pterodactyl'
