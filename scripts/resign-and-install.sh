#!/usr/bin/env bash
# resign-and-install.sh
# Compila in Release, rinnova automaticamente la firma (7 giorni Personal Team)
# e reinstalla Onicotech su iPhone (e Apple Watch se collegato) SENZA aprire Xcode.
#
# Uso:
#   ./scripts/resign-and-install.sh
#   ./scripts/resign-and-install.sh --device "<ID_O_NOME_IPHONE>"
#   ./scripts/resign-and-install.sh --no-watch
#   ./scripts/resign-and-install.sh --team "<TEAM_ID>"

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
PROJECT_PATH="${REPO_DIR}/Onicotech.xcodeproj"
DERIVED_DATA="${REPO_DIR}/build/AutoResignDerivedData"
CONFIGURATION="Release"

DEVICE_ARG="${ONICOTECH_DEVICE_ID:-}"
WATCH_ARG="${ONICOTECH_WATCH_ID:-}"
TEAM_OVERRIDE="${ONICOTECH_TEAM_ID:-}"
INSTALL_WATCH=true

while [[ $# -gt 0 ]]; do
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

if [[ "$(uname -s)" != "Darwin" ]]; then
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

echo "[1/4] Ricerca dispositivi iOS/watchOS connessi (USB o Wi-Fi)..."
xcrun devicectl list devices --json-output "$TMP_JSON" >/dev/null

detect_device() {
  local platform_filter="$1"
  local preferred="$2"
  python3 - "$TMP_JSON" "$platform_filter" "$preferred" <<'PY'
import json, sys

json_path, platform_filter, preferred = sys.argv[1], sys.argv[2].lower(), sys.argv[3].strip().lower()
with open(json_path, "r", encoding="utf-8") as f:
    data = json.load(f)

devices = data.get("result", {}).get("devices", [])

def is_connected(d):
    conn = d.get("connectionProperties", {})
    tunnel = (conn.get("tunnelState") or "").lower()
    transport = (conn.get("transportType") or "").lower()
    pairing = (conn.get("pairingState") or "").lower()
    return pairing == "paired" and (tunnel in ("connected", "available") or transport in ("wired", "localnetwork"))

matches = []
for d in devices:
    hw = d.get("hardwareProperties", {})
    dev = d.get("deviceProperties", {})
    platform = (hw.get("platform") or "").lower()
    if platform_filter not in platform:
        continue
    identifier = d.get("identifier", "")
    udid = hw.get("udid", "")
    name = dev.get("name", "")
    if preferred:
        if preferred in (identifier.lower(), udid.lower(), name.lower()):
            print(f"{identifier}\t{udid}\t{name}")
            sys.exit(0)
        continue
    matches.append((is_connected(d), identifier, udid, name))

if not preferred and matches:
    matches.sort(key=lambda x: (not x[0], x[3]))
    _, identifier, udid, name = matches[0]
    print(f"{identifier}\t{udid}\t{name}")
PY
}

IPHONE_LINE="$(detect_device "ios" "$DEVICE_ARG" || true)"
if [[ -z "$IPHONE_LINE" ]]; then
  echo "Nessun iPhone trovato. Collega l'iPhone via USB o assicurati che sia sulla stessa Wi-Fi del Mac (sbloccato)." >&2
  notify_mac "Onicotech Rinnovo" "iPhone non trovato su USB/Wi-Fi. Riprova con iPhone sbloccato."
  exit 1
fi

IFS=$'\t' read -r IPHONE_DEVCTL_ID IPHONE_UDID IPHONE_NAME <<< "$IPHONE_LINE"
echo "    iPhone rilevato: ${IPHONE_NAME} (UDID: ${IPHONE_UDID})"

EXTRA_BUILD_FLAGS=()
if [[ -n "$TEAM_OVERRIDE" ]]; then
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
  "${EXTRA_BUILD_FLAGS[@]}" \
  build

IOS_APP_PATH="${DERIVED_DATA}/Build/Products/${CONFIGURATION}-iphoneos/Onicotech.app"
if [[ ! -d "$IOS_APP_PATH" ]]; then
  echo "Errore: bundle compilato non trovato in ${IOS_APP_PATH}" >&2
  exit 1
fi

echo "[3/4] Installazione Onicotech su ${IPHONE_NAME}..."
xcrun devicectl device install app --device "$IPHONE_DEVCTL_ID" "$IOS_APP_PATH"

if [[ "$INSTALL_WATCH" == "true" ]]; then
  WATCH_LINE="$(detect_device "watchos" "$WATCH_ARG" || true)"
  if [[ -n "$WATCH_LINE" ]]; then
    IFS=$'\t' read -r WATCH_DEVCTL_ID WATCH_UDID WATCH_NAME <<< "$WATCH_LINE"
    echo "[4/4] Apple Watch rilevato (${WATCH_NAME}) — compilazione e installazione OnicotechWatch..."
    if xcodebuild \
      -project "$PROJECT_PATH" \
      -scheme "OnicotechWatch" \
      -configuration "$CONFIGURATION" \
      -destination "platform=watchOS,id=${WATCH_UDID}" \
      -derivedDataPath "$DERIVED_DATA" \
      -allowProvisioningUpdates \
      "${EXTRA_BUILD_FLAGS[@]}" \
      build; then
      WATCH_APP_PATH="${DERIVED_DATA}/Build/Products/${CONFIGURATION}-watchos/OnicotechWatch.app"
      if [[ -d "$WATCH_APP_PATH" ]]; then
        xcrun devicectl device install app --device "$WATCH_DEVCTL_ID" "$WATCH_APP_PATH" || \
          echo "Avviso: installazione diretta Watch non riuscita (l'app Watch è comunque aggiornata nel bundle iOS)."
      fi
    else
      echo "Avviso: build diretta OnicotechWatch non riuscita (l'app iOS è comunque aggiornata)."
    fi
  else
    echo "[4/4] Apple Watch non raggiungibile direttamente — l'app Watch è inclusa nel bundle iOS appena installato."
  fi
else
  echo "[4/4] Installazione diretta Watch saltata (--no-watch)."
fi

echo "Completato! Firma rinnovata per altri 7 giorni su ${IPHONE_NAME}."
notify_mac "Onicotech Rinnovata" "Firma rinnovata per 7 giorni su ${IPHONE_NAME}."
