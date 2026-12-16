#!/usr/bin/env bash
# setup-auto-resign.sh
# Installa (o rimuove) un LaunchAgent macOS che esegue automaticamente
# scripts/resign-and-install.sh ogni Lunedì e Giovedì alle 21:00 (2x/settimana)
# così la firma gratuita da 7 giorni non scade mai.
#
# Uso:
#   ./scripts/setup-auto-resign.sh
#   ./scripts/setup-auto-resign.sh --device "iPhone di Gianluca"
#   ./scripts/setup-auto-resign.sh --uninstall

set -euo pipefail

LABEL="cc.gslab.onicotech.autoresign"
PLIST_PATH="${HOME}/Library/LaunchAgents/${LABEL}.plist"
LOG_PATH="${HOME}/Library/Logs/onicotech-autoresign.log"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
RESIGN_SCRIPT="${SCRIPT_DIR}/resign-and-install.sh"
TARGET_DEVICE=""

if [ "$(uname -s)" != "Darwin" ]; then
  echo "Errore: questo script va eseguito su macOS." >&2
  exit 1
fi

while [ $# -gt 0 ]; do
  case "$1" in
    --uninstall)
      launchctl bootout "gui/$(id -u)" "$PLIST_PATH" 2>/dev/null || true
      rm -f "$PLIST_PATH"
      echo "Auto-rinnovo rimosso (${LABEL})."
      exit 0
      ;;
    --device)
      TARGET_DEVICE="$2"
      shift 2
      ;;
    -h|--help)
      sed -n '2,10p' "$0"
      exit 0
      ;;
    *)
      echo "Argomento sconosciuto: $1" >&2
      exit 1
      ;;
  esac
done

mkdir -p "${HOME}/Library/LaunchAgents" "${HOME}/Library/Logs"
chmod +x "$RESIGN_SCRIPT"

DEVICE_XML=""
if [ -n "$TARGET_DEVICE" ]; then
  DEVICE_XML="        <string>--device</string>
        <string>${TARGET_DEVICE}</string>"
fi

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
        <string>--non-interactive</string>
${DEVICE_XML}
    </array>
    <key>StartCalendarInterval</key>
    <array>
        <dict>
            <key>Weekday</key>
            <integer>1</integer>
            <key>Hour</key>
            <integer>21</integer>
            <key>Minute</key>
            <integer>0</integer>
        </dict>
        <dict>
            <key>Weekday</key>
            <integer>4</integer>
            <key>Hour</key>
            <integer>21</integer>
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
echo "  Schedule : ogni Lunedì e Giovedì alle 21:00 (e al risveglio del Mac se saltato)"
if [ -n "$TARGET_DEVICE" ]; then
  echo "  Device   : ${TARGET_DEVICE}"
fi
echo "  Log      : ${LOG_PATH}"
echo "  Rimozione: ./scripts/setup-auto-resign.sh --uninstall"
