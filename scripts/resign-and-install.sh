#!/usr/bin/env bash
# resign-and-install.sh
# Compila in Release, rinnova automaticamente la firma (7 giorni Personal Team)
# e reinstalla Onicotech su iPhone/iPad (e Apple Watch se collegato) SENZA aprire Xcode.
#
# Uso:
#   ./scripts/resign-and-install.sh
#   ./scripts/resign-and-install.sh --device "<ID_O_NOME_DEVICE>"
#   ./scripts/resign-and-install.sh --no-watch
#   ./scripts/resign-and-install.sh --team "<TEAM_ID>"
#   ./scripts/resign-and-install.sh --non-interactive

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
PROJECT_PATH="${REPO_DIR}/Onicotech.xcodeproj"
DERIVED_DATA="${REPO_DIR}/build/AutoResignDerivedData"
CONFIGURATION="Release"

DEVICE_ARG="${ONICOTECH_DEVICE_ID:-}"
WATCH_ARG="${ONICOTECH_WATCH_ID:-}"
TEAM_OVERRIDE="${ONICOTECH_TEAM_ID:-}"
INSTALL_WATCH=true
NON_INTERACTIVE=false

while [ $# -gt 0 ]; do
  case "$1" in
    --device)
      DEVICE_ARG="$2"
      shift 2
      ;;
    --watch-device)
      WATCH_ARG="$2"
      shift 2
      ;;
    --no-watch)
      INSTALL_WATCH=false
      shift
      ;;
    --team)
      TEAM_OVERRIDE="$2"
      shift 2
      ;;
    --debug)
      CONFIGURATION="Debug"
      shift
      ;;
    --non-interactive)
      NON_INTERACTIVE=true
      shift
      ;;
    -h|--help)
      sed -n '2,12p' "$0"
      exit 0
      ;;
    *)
      echo "Argomento sconosciuto: $1" >&2
      exit 1
      ;;
  esac
done

notify_mac() {
  local title="$1"
  local msg="$2"
  if command -v osascript >/dev/null 2>&1; then
    osascript -e "display notification \"${msg}\" with title \"${title}\"" >/dev/null 2>&1 || true
  fi
}

if [ "$(uname -s)" != "Darwin" ]; then
  echo "Errore: questo script va eseguito su macOS con Xcode installato." >&2
  exit 1
fi

for cmd in xcodebuild xcrun python3; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "Errore: comando richiesto non trovato: $cmd" >&2
    exit 1
  fi
done

TMP_JSON="$(mktemp -t onicotech-devices.XXXXXX.json)"
trap 'rm -f "$TMP_JSON"' EXIT

echo "[1/4] Ricerca dispositivi iOS/watchOS abbinati (USB o Wi-Fi)..."
xcrun devicectl list devices --json-output "$TMP_JSON" >/dev/null

list_devices() {
  local platform_filter="$1"
  local preferred="$2"
  python3 - "$TMP_JSON" "$platform_filter" "$preferred" <<'PY'
import json, sys

json_path, platform_filter, preferred = sys.argv[1], sys.argv[2].lower(), sys.argv[3].strip().lower()
with open(json_path, "r", encoding="utf-8") as f:
    data = json.load(f)

devices = data.get("result", {}).get("devices", [])

def connection_status(d):
    conn = d.get("connectionProperties", {})
    tunnel = (conn.get("tunnelState") or "").lower()
    transport = (conn.get("transportType") or "").lower()
    pairing = (conn.get("pairingState") or "").lower()
    if pairing != "paired":
        return (False, "non abbinato")
    if tunnel in ("connected", "available") or transport in ("wired", "localnetwork"):
        label = "USB" if transport == "wired" else ("Wi-Fi" if transport == "localnetwork" else "connesso")
        return (True, label)
    return (False, "offline")

matches = []
for d in devices:
    hw = d.get("hardwareProperties", {})
    dev = d.get("deviceProperties", {})
    platform = (hw.get("platform") or "").lower()
    if platform_filter not in platform:
        continue
    identifier = d.get("identifier", "")
    udid = hw.get("udid", "")
    name = dev.get("name", "Dispositivo")
    connected, status_label = connection_status(d)
    if preferred:
        if preferred in (identifier.lower(), udid.lower(), name.lower()):
            print(f"{identifier}\t{udid}\t{name}\t{status_label}")
            sys.exit(0)
        continue
    matches.append((connected, identifier, udid, name, status_label))

if not preferred:
    matches.sort(key=lambda x: (not x[0], x[3].lower()))
    for _, identifier, udid, name, status_label in matches:
        print(f"{identifier}\t{udid}\t{name}\t{status_label}")
PY
}

IOS_DEVICES_RAW="$(list_devices "ios" "$DEVICE_ARG" || true)"
if [ -z "$IOS_DEVICES_RAW" ]; then
  echo "Nessun iPhone/iPad trovato. Collega il dispositivo via USB o assicurati che sia sulla stessa Wi-Fi del Mac (sbloccato)." >&2
  notify_mac "Onicotech Rinnovo" "Dispositivo iOS non trovato su USB/Wi-Fi. Riprova con dispositivo sbloccato."
  exit 1
fi

IOS_LINES=()
while IFS= read -r line; do
  [ -n "$line" ] && IOS_LINES+=("$line")
done <<< "$IOS_DEVICES_RAW"

SELECTED_LINE=""
if [ -n "$DEVICE_ARG" ] || [ "$NON_INTERACTIVE" = "true" ] || [ ! -t 0 ]; then
  SELECTED_LINE="${IOS_LINES[0]}"
else
  echo ""
  echo "Seleziona il dispositivo iOS su cui installare:"
  idx=1
  for entry in "${IOS_LINES[@]}"; do
    IFS=$'\t' read -r _d_id d_udid d_name d_status <<< "$entry"
    printf "  [%d] %s (%s) — UDID: %s\n" "$idx" "$d_name" "$d_status" "$d_udid"
    idx=$((idx + 1))
  done
  echo ""
  printf "Scegli numero [1-%d] (Invio = 1): " "${#IOS_LINES[@]}"
  read -r choice || choice=""
  if [ -z "$choice" ]; then
    choice=1
  fi
  if ! printf '%s' "$choice" | grep -Eq '^[0-9]+$' || [ "$choice" -lt 1 ] || [ "$choice" -gt "${#IOS_LINES[@]}" ]; then
    echo "Scelta non valida: $choice" >&2
    exit 1
  fi
  SELECTED_LINE="${IOS_LINES[$((choice - 1))]}"
fi

IFS=$'\t' read -r IPHONE_DEVCTL_ID IPHONE_UDID IPHONE_NAME IPHONE_STATUS <<< "$SELECTED_LINE"
echo "    Dispositivo selezionato: ${IPHONE_NAME} (${IPHONE_STATUS}, UDID: ${IPHONE_UDID})"

EXTRA_BUILD_FLAGS=()
if [ -n "$TEAM_OVERRIDE" ]; then
  EXTRA_BUILD_FLAGS+=("DEVELOPMENT_TEAM=${TEAM_OVERRIDE}")
fi

echo "[2/4] Compilazione e firma Onicotech (${CONFIGURATION})..."
xcodebuild \
  -project "$PROJECT_PATH" \
  -scheme "Onicotech" \
  -configuration "$CONFIGURATION" \
  -destination "platform=iOS,id=${IPHONE_UDID}" \
  -derivedDataPath "$DERIVED_DATA" \
  -allowProvisioningUpdates \
  ${EXTRA_BUILD_FLAGS[@]+"${EXTRA_BUILD_FLAGS[@]}"} \
  build

IOS_APP_PATH="${DERIVED_DATA}/Build/Products/${CONFIGURATION}-iphoneos/Onicotech.app"
if [ ! -d "$IOS_APP_PATH" ]; then
  echo "Errore: bundle compilato non trovato in ${IOS_APP_PATH}" >&2
  exit 1
fi

echo "[3/4] Installazione Onicotech su ${IPHONE_NAME}..."
xcrun devicectl device install app --device "$IPHONE_DEVCTL_ID" "$IOS_APP_PATH"

if [ "$INSTALL_WATCH" = "true" ]; then
  WATCH_RAW="$(list_devices "watchos" "$WATCH_ARG" || true)"
  WATCH_LINE="$(printf '%s\n' "$WATCH_RAW" | head -n 1)"
  if [ -n "$WATCH_LINE" ]; then
    IFS=$'\t' read -r WATCH_DEVCTL_ID WATCH_UDID WATCH_NAME WATCH_STATUS <<< "$WATCH_LINE"
    if [ "$WATCH_STATUS" != "offline" ] && [ "$WATCH_STATUS" != "non abbinato" ]; then
      echo "[4/4] Apple Watch rilevato (${WATCH_NAME}, ${WATCH_STATUS}) — compilazione e installazione OnicotechWatch..."
      if xcodebuild \
        -project "$PROJECT_PATH" \
        -scheme "OnicotechWatch" \
        -configuration "$CONFIGURATION" \
        -destination "platform=watchOS,id=${WATCH_UDID}" \
        -derivedDataPath "$DERIVED_DATA" \
        -allowProvisioningUpdates \
        ${EXTRA_BUILD_FLAGS[@]+"${EXTRA_BUILD_FLAGS[@]}"} \
        build; then
        WATCH_APP_PATH="${DERIVED_DATA}/Build/Products/${CONFIGURATION}-watchos/OnicotechWatch.app"
        if [ -d "$WATCH_APP_PATH" ]; then
          xcrun devicectl device install app --device "$WATCH_DEVCTL_ID" "$WATCH_APP_PATH" || \
            echo "Avviso: installazione diretta Watch non riuscita (l'app Watch è comunque aggiornata nel bundle iOS)."
        fi
      else
        echo "Avviso: build diretta OnicotechWatch non riuscita (l'app iOS è comunque aggiornata)."
      fi
    else
      echo "[4/4] Apple Watch (${WATCH_NAME}) offline — l'app Watch è comunque inclusa nel bundle iOS appena installato."
    fi
  else
    echo "[4/4] Nessun Apple Watch abbinato rilevato — completato su iOS."
  fi
else
  echo "[4/4] Installazione diretta Watch saltata (--no-watch)."
fi

echo "Completato! Firma rinnovata per altri 7 giorni su ${IPHONE_NAME}."
notify_mac "Onicotech Rinnovata" "Firma rinnovata per 7 giorni su ${IPHONE_NAME}."
