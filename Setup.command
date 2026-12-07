#!/bin/bash
# One-time setup: stable signing certificate, reset Grablin's screen permission, build and install.
cd "$(dirname "$0")" || exit 1
exec > >(tee setup.log) 2>&1
set -euo pipefail
NAME="Snap Dev"
KC="$HOME/Library/Keychains/login.keychain-db"

echo "STEP quit"
pkill -x Grablin || true; pkill -x Snap || true

echo "STEP certificate"
if ! security find-identity -v -p codesigning | grep -q "\"$NAME\""; then
  TMP=$(mktemp -d)
  trap 'rm -rf "$TMP"' EXIT
  cat > "$TMP/cert.cnf" <<CNF
[req]
distinguished_name=dn
x509_extensions=ext
prompt=no
[dn]
CN=$NAME
[ext]
basicConstraints=critical,CA:false
keyUsage=critical,digitalSignature
extendedKeyUsage=critical,codeSigning
CNF
  PASS=$(/usr/bin/openssl rand -hex 16)
  /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$TMP/cert.cnf" \
    -keyout "$TMP/key.pem" -out "$TMP/cert.pem"
  /usr/bin/openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" -name "$NAME" \
    -out "$TMP/id.p12" -passout "pass:$PASS"
  security import "$TMP/id.p12" -k "$KC" -P "$PASS" -T /usr/bin/codesign
  echo "STEP trust (enter your password if macOS asks)"
  security add-trusted-cert -r trustRoot -p codeSign -k "$KC" "$TMP/cert.pem"
fi
security find-identity -v -p codesigning | grep "\"$NAME\""

echo "STEP build (choose Always Allow if macOS asks about codesign)"
SIGN_ID="$NAME" bash build.sh
codesign -d -r- Grablin.app

echo "STEP install"
rm -rf /Applications/Snap.app /Applications/Grablin.app
ditto Grablin.app /Applications/Grablin.app

echo "STEP reset screen permission for Grablin only"
tccutil reset ScreenCapture local.grablin.app

open /Applications/Grablin.app
echo "SETUP OK"
