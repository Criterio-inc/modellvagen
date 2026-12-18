#!/bin/bash
# Bygger Modellvagen.app i dist/. Kräver Xcode eller Command Line Tools med Swift 6.2.
#
#   scripts/bygg-app.sh               bygger, kör testerna och signerar
#   scripts/bygg-app.sh --installera  lägger dessutom appen i /Applications
#
# Signeringen: finns ett Developer ID Application-certifikat i nyckelringen
# används det (anges med MODELLVAGEN_SIGNERING om det finns flera namn).
# Annars signeras appen ad hoc, vilket räcker för att köra den på den egna datorn.
# MODELLVAGEN_UTAN_PROV=1 hoppar över testerna.
set -euo pipefail
cd "$(dirname "$0")/.."

INSTALLERA=0
for arg in "$@"; do
    case "$arg" in
        --installera) INSTALLERA=1 ;;
        *) echo "Okänt val: $arg"; exit 1 ;;
    esac
done

# .app-namnet är ASCII. Namnet med å syns i Finder via CFBundleDisplayName.
MAL="dist/Modellvagen.app"
APP="dist/.bygge/Modellvagen.app"
mkdir -p dist/.bygge

IDENTITET="${MODELLVAGEN_SIGNERING:-}"
# «|| true» överallt: under set -e stoppar en grep utan träff annars skriptet.
GILTIGA="$(security find-identity -v -p codesigning 2>/dev/null | grep 'Developer ID Application' || true)"
if [ -z "$IDENTITET" ]; then
    NAMN="$(printf '%s\n' "$GILTIGA" | grep -o '"Developer ID Application: [^"]*"' | tr -d '"' | sort -u || true)"
    if [ -n "$NAMN" ] && [ "$(printf '%s\n' "$NAMN" | grep -c . || true)" -eq 1 ]; then
        IDENTITET="$NAMN"
    fi
fi
# Signera med certifikatets hash. Samma certifikat kan ligga två gånger i
# nyckelringen, och då svarar codesign «ambiguous» på namnet.
HASH=""
if [ -n "$IDENTITET" ]; then
    HASH="$(printf '%s\n' "$GILTIGA" | grep -F "\"$IDENTITET\"" | head -1 | awk '{print $2}' || true)"
fi

if [ -z "${MODELLVAGEN_UTAN_PROV:-}" ]; then
    echo "→ testerna"
    PROVLOGG="$(mktemp -t modellvagen-prov)"
    if swift test --disable-sandbox > "$PROVLOGG" 2>&1; then
        grep -E "Test run with" "$PROVLOGG" | tail -1 | sed 's/^/  /' || true
    else
        echo "  testerna föll, appen byggs inte. Sista raderna:"
        grep -E "✘|error:|failed" "$PROVLOGG" | grep -v "builtin-Swift" | tail -25 | sed 's/^/  /' || true
        exit 1
    fi
fi

echo "→ kompilerar"
# Universell binär när verktygen klarar det, så att appen går även på Intel-Macar.
if swift build -c release --disable-sandbox --arch arm64 --arch x86_64 >/dev/null 2>&1; then
    BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/Modellvagen"
else
    echo "  (universell binär gick inte, bygger för arm64)"
    swift build -c release --disable-sandbox
    BIN="$(swift build -c release --show-bin-path)/Modellvagen"
fi

echo "→ paketerar"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Modellvagen"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/Modellvagen.icns "$APP/Contents/Resources/Modellvagen.icns"
cp -R Resources/Typsnitt "$APP/Contents/Resources/Typsnitt"
printf 'APPL????' > "$APP/Contents/PkgInfo"

# Filnamn med å, ä eller ö inuti appen byter form när Finder kopierar dem,
# och då räknas appen som skadad.
KONSTIGA="$(LC_ALL=C find "$APP/Contents" -name '*[! -~]*' | head -5)"
if [ -n "$KONSTIGA" ]; then
    echo "  filnamn som inte är ASCII inuti appen:"; echo "$KONSTIGA"; exit 1
fi

xattr -cr "$APP"

echo "→ signerar"
TIDSSTAMPEL="--timestamp=none"
[ -n "${MODELLVAGEN_RELEASE:-}" ] && TIDSSTAMPEL="--timestamp"
if [ -n "$HASH" ]; then
    echo "  med $IDENTITET"
    codesign --force --options runtime $TIDSSTAMPEL --sign "$HASH" "$APP"
else
    echo "  ad hoc (inget Developer ID-certifikat hittades)"
    codesign --force --options runtime --sign - "$APP"
fi
codesign --verify --strict --verbose=1 "$APP" 2>&1 | sed 's/^/  /'

rm -rf "$MAL"
mv "$APP" "$MAL"
echo "→ klart: $MAL ($(lipo -archs "$MAL/Contents/MacOS/Modellvagen"))"

if [ "$INSTALLERA" -eq 1 ]; then
    echo "→ installerar i /Applications"
    pkill -x Modellvagen 2>/dev/null && sleep 1 || true
    rm -rf /Applications/Modellvagen.app
    ditto "$MAL" /Applications/Modellvagen.app
    codesign --verify /Applications/Modellvagen.app && echo "  /Applications/Modellvagen.app"
fi
