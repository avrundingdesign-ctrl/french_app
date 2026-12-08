#!/bin/bash
# Vertont alle Texte, die die App vorlesen kann — ein Befehl für alles.
#
#   tools/vertonen.sh --dry-run        nur zählen und Kosten schätzen
#   tools/vertonen.sh                  fehlende Aufnahmen erzeugen, prüfen, aufräumen
#   tools/vertonen.sh --samples        Hörproben mehrerer Stimmen (kein Export nötig)
#   tools/vertonen.sh --report         ausführlicher Bericht (Sprechformen, Ausnahmen)
#
# Ablauf: 1. Katalog aus der App exportieren (Test SpeechCatalogTests/testExportCatalog
# auf einem eigenen, danach gelöschten Simulator), 2. tools/generate_speech.py.
# Alle weiteren Optionen gehen an generate_speech.py (--help zeigt sie).
# --skip-export nimmt den letzten Export (tools/speech/.catalog.json).
# Details: docs/AUDIO.md
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
CATALOG="$ROOT/tools/speech/.catalog.json"

ARGS=()
NEEDS_EXPORT=1
for arg in "$@"; do
    case "$arg" in
        --skip-export) NEEDS_EXPORT=0 ;;
        --samples|--list-models|--list-voices|--help|-h) NEEDS_EXPORT=0; ARGS+=("$arg") ;;
        *) ARGS+=("$arg") ;;
    esac
done

if [[ $NEEDS_EXPORT == 1 ]]; then
    # Nie zwei Xcode-Builds gleichzeitig (16 GB RAM).
    while pgrep -x xcodebuild >/dev/null; do
        echo "Warte, bis ein anderer xcodebuild-Lauf fertig ist …"
        sleep 20
    done

    WORK="$(mktemp -d "${TMPDIR:-/tmp}/vertonen.XXXXXX")"
    UDID=""
    cleanup() {
        if [[ -n "$UDID" ]]; then
            xcrun simctl shutdown "$UDID" >/dev/null 2>&1 || true
            xcrun simctl delete "$UDID" >/dev/null 2>&1 || true
        fi
        rm -rf "$WORK"
    }
    trap cleanup EXIT

    if [[ ! -d FrenchApp.xcodeproj || project.yml -nt FrenchApp.xcodeproj ]]; then
        echo "Xcode-Projekt erzeugen …"
        xcodegen generate --quiet
    fi

    # Eigenes Simulator-Gerät: neueste iOS-Laufzeit, iPhone 17 Pro oder erstes iPhone.
    read -r RUNTIME DEVICE_TYPE < <(xcrun simctl list -j runtimes devicetypes | python3 -c '
import json, sys
data = json.load(sys.stdin)
runtimes = [r for r in data["runtimes"] if r.get("isAvailable") and r["identifier"].startswith("com.apple.CoreSimulator.SimRuntime.iOS")]
if not runtimes:
    sys.exit("keine iOS-Simulator-Laufzeit installiert")
runtime = max(runtimes, key=lambda r: [int(p) for p in r["version"].split(".")])
types = [t["identifier"] for t in data["devicetypes"] if t["name"].startswith("iPhone")]
preferred = "com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro"
print(runtime["identifier"], preferred if preferred in types else types[-1])
')
    UDID="$(xcrun simctl create "Vertonen-$$" "$DEVICE_TYPE" "$RUNTIME")"

    echo "Katalog aus der App exportieren (Build + Test, dauert ein paar Minuten) …"
    rm -f "$CATALOG"
    mkdir -p "$(dirname "$CATALOG")"
    if ! TEST_RUNNER_SPEECH_EXPORT="$CATALOG" xcodebuild test \
        -project FrenchApp.xcodeproj -scheme FrenchApp \
        -destination "id=$UDID" -derivedDataPath "$WORK/DerivedData" \
        -only-testing:FrenchAppTests/SpeechCatalogTests/testExportCatalog \
        > "$WORK/xcodebuild.log" 2>&1; then
        tail -40 "$WORK/xcodebuild.log"
        echo "Export fehlgeschlagen (Log oben)."
        exit 1
    fi
    # Konnte der Simulator nicht direkt schreiben, steht der Katalog im Log.
    if [[ ! -s "$CATALOG" ]]; then
        python3 - "$WORK/xcodebuild.log" "$CATALOG" <<'PY'
import sys
log = open(sys.argv[1], encoding="utf-8", errors="replace").read()
start, end = log.find("SPEECH_EXPORT_BEGIN"), log.find("SPEECH_EXPORT_END")
if start < 0 or end < 0:
    sys.exit("Katalog weder geschrieben noch im Log gefunden")
open(sys.argv[2], "w", encoding="utf-8").write(log[start + len("SPEECH_EXPORT_BEGIN"):end].strip() + "\n")
PY
    fi
    echo "Katalog: $CATALOG"
fi

python3 "$ROOT/tools/generate_speech.py" ${ARGS[@]+"${ARGS[@]}"}
