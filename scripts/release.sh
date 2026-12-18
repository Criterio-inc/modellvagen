#!/bin/bash
# Gör en notariserad skivavbild av Modellvågen och lägger den på skrivbordet.
# Den startar utan varning från Gatekeeper på andra Macar.
#
# Kräver:
#   1. Ett Developer ID Application-certifikat i nyckelringen.
#   2. En notarytool-profil i nyckelringen, som standard critero-notary.
#      Skapa den en gång: xcrun notarytool store-credentials critero-notary
#      (Apple-id, team-id och ett appspecifikt lösenord). Annat namn: NOTARY_PROFILE=...
#      En profil som ligger i en vanlig nyckelringsfil anges med NOTARY_KEYCHAIN=...,
#      t.ex. ~/Library/Keychains/login.keychain-db. Den går att läsa även när skärmen är låst.
set -euo pipefail
cd "$(dirname "$0")/.."

PROFIL="${NOTARY_PROFILE:-critero-notary}"
NOTARY=(--keychain-profile "$PROFIL")
[ -n "${NOTARY_KEYCHAIN:-}" ] && NOTARY+=(--keychain "$NOTARY_KEYCHAIN")
fel() { echo "FEL: $1" >&2; exit 1; }

xcrun notarytool history "${NOTARY[@]}" >/dev/null 2>&1 ||
    fel "Notarytool-profilen «$PROFIL» saknas i nyckelringen eller så svarar inte Apple."

MODELLVAGEN_RELEASE=1 scripts/bygg-app.sh
APP="dist/Modellvagen.app"
# -dvv behövs för att signaturens utfärdare ska skrivas ut.
SIGNATUR="$(codesign -dvv "$APP" 2>&1 || true)"
[[ "$SIGNATUR" == *"Authority=Developer ID Application"* ]] ||
    fel "Appen är inte signerad med Developer ID och kan inte notariseras."

VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")"
ARBETE="$(mktemp -d)"

echo "→ notariserar appen"
ditto -c -k --keepParent "$APP" "$ARBETE/Modellvagen.zip"
xcrun notarytool submit "$ARBETE/Modellvagen.zip" "${NOTARY[@]}" --wait
xcrun stapler staple "$APP"

echo "→ skivavbild"
# Bara appen och en länk till Program, inget annat.
mkdir "$ARBETE/innehall"
ditto "$APP" "$ARBETE/innehall/Modellvagen.app"
ln -s /Applications "$ARBETE/innehall/Program"
DMG="$ARBETE/Modellvagen-$VERSION.dmg"
hdiutil create -volname "Modellvågen" -srcfolder "$ARBETE/innehall" -ov -format UDZO "$DMG" >/dev/null
HASH="$(codesign -dvv "$APP" 2>&1 | sed -n 's/^Authority=\(Developer ID Application.*\)$/\1/p' | head -1)"
codesign --sign "$HASH" --timestamp "$DMG" 2>/dev/null ||
    codesign --sign "$(security find-identity -v -p codesigning | grep 'Developer ID Application' | head -1 | awk '{print $2}')" --timestamp "$DMG"

echo "→ notariserar skivavbilden"
xcrun notarytool submit "$DMG" "${NOTARY[@]}" --wait
xcrun stapler staple "$DMG"

MAL="$HOME/Desktop/Modellvagen-$VERSION.dmg"
cp "$DMG" "$MAL"

# Provet som avgör: karantänflaggan som en nedladdning får, och samma fråga
# till Gatekeeper som mottagarens Mac ställer vid dubbelklick.
PROV="$ARBETE/prov.dmg"
cp "$MAL" "$PROV"
xattr -w com.apple.quarantine "0083;$(printf '%x' "$(date +%s)");Safari;" "$PROV"
echo "→ kontroll"
spctl -a -vv -t open --context context:primary-signature "$PROV" 2>&1 | sed 's/^/  /'
xcrun stapler validate "$MAL" 2>&1 | sed 's/^/  /'
echo "→ klart: $MAL"
