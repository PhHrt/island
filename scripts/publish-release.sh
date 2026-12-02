#!/bin/zsh
# Prépare (et, avec --publish, publie) une version de Phare pour GitHub et les mises à jour Sparkle :
#   1. DMG universel (make-dmg.sh) avec la version et le numéro de build donnés ;
#   2. signature EdDSA du DMG avec sign_update (clé privée du trousseau, ou SPARKLE_KEY_FILE) ;
#   3. appcast.xml : la liste que Phare consulte, jointe à la release (…/releases/latest/download/appcast.xml).
#
# Usage : scripts/publish-release.sh <version> [--publish]
#   SPARKLE_BIN       dossier bin/ des outils Sparkle 2.10.1 (sign_update) — obligatoire
#   SPARKLE_KEY_FILE  clé privée EdDSA dans un fichier (sinon : celle du trousseau, créée par generate_keys)
#   PHARE_DOWNLOAD_PREFIX  adresse du dossier des DMG (test local) ; défaut : la release GitHub de la version
# Sans --publish, rien ne part : tout est rangé dans build/release/<version>/.
set -e
cd "$(dirname "$0")/.."
VERSION="$1"
[[ -n "$VERSION" ]] || { echo "usage : $0 <version> [--publish]"; exit 2; }
[[ -x "$SPARKLE_BIN/sign_update" ]] || { echo "SPARKLE_BIN doit pointer vers le dossier bin/ des outils Sparkle"; exit 2; }
BUILD="${PHARE_BUILD:-$(git rev-list --count HEAD)}"
PREFIX="${PHARE_DOWNLOAD_PREFIX:-https://github.com/PhHrt/phare/releases/download/v$VERSION}"

PHARE_VERSION="$VERSION" PHARE_BUILD="$BUILD" ./scripts/make-dmg.sh | tail -1
DMG="build/Phare-$VERSION.dmg"
OUT="build/release/$VERSION"
rm -rf "$OUT"; mkdir -p "$OUT"
cp "$DMG" "$OUT/"

KEY_ARGS=()
[[ -n "$SPARKLE_KEY_FILE" ]] && KEY_ARGS=(--ed-key-file "$SPARKLE_KEY_FILE")
SIG=$("$SPARKLE_BIN/sign_update" "${KEY_ARGS[@]}" "$OUT/Phare-$VERSION.dmg")
[[ "$SIG" == *edSignature* ]] || { echo "signature EdDSA en échec : $SIG"; exit 1; }

cat > "$OUT/appcast.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Phare</title>
    <item>
      <title>Phare $VERSION</title>
      <pubDate>$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")</pubDate>
      <sparkle:version>$BUILD</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>26.0</sparkle:minimumSystemVersion>
      <sparkle:releaseNotesLink>https://github.com/PhHrt/phare/releases/tag/v$VERSION</sparkle:releaseNotesLink>
      <enclosure url="$PREFIX/Phare-$VERSION.dmg" $SIG type="application/octet-stream"/>
    </item>
  </channel>
</rss>
XML
echo "OK : $OUT (Phare $VERSION, build $BUILD)"

if [[ "$2" == "--publish" ]]; then
  # Phare.dmg : même fichier sous un nom fixe, pour le bouton de la page (…/releases/latest/download/Phare.dmg).
  cp "$OUT/Phare-$VERSION.dmg" "$OUT/Phare.dmg"
  gh release create "v$VERSION" "$OUT/Phare-$VERSION.dmg" "$OUT/Phare.dmg" "$OUT/appcast.xml" --repo PhHrt/phare \
    --title "Phare $VERSION" --notes-file "${PHARE_NOTES:-/dev/null}"
  echo "Publiée : https://github.com/PhHrt/phare/releases/tag/v$VERSION"
else
  echo "Rien n'est publié. Pour publier : $0 $VERSION --publish (PHARE_NOTES=notes.md pour les notes)"
fi
