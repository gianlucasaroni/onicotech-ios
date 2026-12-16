#!/usr/bin/env bash
# setup-auto-resign.sh
# Installa (o rimuove) un LaunchAgent macOS che esegue automaticamente
# scripts/resign-and-install.sh ogni Lunedì e Giovedì alle 20:00 (2x/settimana)
# così la firma gratuita da 7 giorni non scade mai.
#
# Uso:
#   ./scripts/setup-auto-resign.sh
#   ./scripts/setup-auto-resign.sh --uninstall

set -euo pipefail

LABEL="cc.gslab.onicotech.autoresign"
PLIST_PATH="${HOME}/Library/LaunchAgents/${LABEL}.plist"
LOG_PATH="${HOME}/Library/Logs/onicotech-autoresign.log"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RESIGN_SCRIPT="${SCRIPT_DIR}/resign-and-install.sh"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "Errore: questo script va eseguito su macOS." >&2
  exit 1
fi

if [[ "${1:-}" == "--uninstall" ]]; then
  launchctl bootout "gui/$(id -u)" "$PLIST_PATH" 2>/dev/null || true
  rm -f "$PLIST_PATH"
  echo "Auto-rinnovo rimosso (${LABEL})."
  exit 0
fi

mkdir -p "${HOME}/Library/LaunchAgents" "${HOME}/Library/Logs"
chmod +x "$RESIGN_SCRIPT"

cat > "$PLIST_PATH" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>${LABEL}</string>
    <key>ProgramArguments</key>
    <array>
        <string>/bin/bash</string>
        <string>${RESIGN_SCRIPT}</string>
    </array>
    <key>StartCalendarInterval</key>
    <array>
        <dict>
            <key>Weekday</key>
            <integer>1</integer>
            <key>Hour</key>
            <integer>20</integer>
            <key>Minute</key>
            <integer>0</integer>
        </dict>
        <dict>
            <key>Weekday</key>
            <integer>4</integer>
            <key>Hour</key>
            <integer>20</integer>
            <key>Minute</key>
            <integer>0</integer>
        </dict>
    </array>
    <key>StandardOutPath</key>
    <string>${LOG_PATH}</string>
    <key>StandardErrorPath</key>
    <string>${LOG_PATH}</string>
    <key>EnvironmentVariables</key>
    <dict>
        <key>PATH</key>
        <string>/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>
    </dict>
</dict>
</plist>
EOF

launchctl bootout "gui/$(id -u)" "$PLIST_PATH" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PLIST_PATH"

echo "Auto-rinnovo attivato!"
echo "  Schedule : ogni Lunedì e Giovedì alle 20:00 (e al risveglio del Mac se saltato)"
echo "  Log      : ${LOG_PATH}"
echo "  Rimozione: ./scripts/setup-auto-resign.sh --uninstall"
