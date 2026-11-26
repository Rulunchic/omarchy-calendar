#!/usr/bin/env bash
# Install the bobol.calendar Omarchy plugin and its local sync helpers.
set -euo pipefail

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ID='bobol.calendar'
PLUGIN_DIR="$HOME/.config/omarchy/plugins/$PLUGIN_ID"

install -Dm755 "$SRC/bin/omarchy-calendar-sync" "$HOME/.local/bin/omarchy-calendar-sync"
install -Dm755 "$SRC/bin/omarchy-calendar-auth" "$HOME/.local/bin/omarchy-calendar-auth"
install -Dm644 "$SRC/plugin/config.json" "$HOME/.config/omarchy-calendar/config.json"
for unit in omarchy-calendar-sync.service omarchy-calendar-sync.timer \
            omarchy-calendar-reminders.service omarchy-calendar-reminders.timer; do
  install -Dm644 "$SRC/systemd/$unit" "$HOME/.config/systemd/user/$unit"
done
mkdir -p "$PLUGIN_DIR"
cp "$SRC/plugin/manifest.json" "$SRC/plugin/Calendar.qml" "$SRC/plugin/WeekPanel.qml" "$SRC/plugin/README.md" "$PLUGIN_DIR/"

systemctl --user daemon-reload
systemctl --user enable --now omarchy-calendar-sync.timer omarchy-calendar-reminders.timer

if command -v omarchy-shell >/dev/null 2>&1; then
  omarchy-shell shell rescanPlugins || true
fi
if command -v omarchy >/dev/null 2>&1; then
  omarchy plugin enable "$PLUGIN_ID" || true
  omarchy bar move "$PLUGIN_ID" --section center || true
fi

echo 'Done. Google OAuth: run `omarchy-calendar-auth` once if the widget asks to log in.'
