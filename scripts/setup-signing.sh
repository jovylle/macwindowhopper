#!/bin/sh
# Creates a local, self-signed code signing identity named "MacWindowHopper Local Signing" in your login keychain, once.
# scripts/build-app.sh signs with it, so every build, beta or release, has the same code identity and macOS keeps the
# Accessibility approval you gave the app. It is for your own Mac. It is not a Developer ID certificate and it does not
# make the app trusted on other Macs (see docs/RELEASING.md).
#
# - The private key is generated here, stays in your login keychain, and is never printed or written to the repo.
# - Temporary files live in a private temp folder that is removed on exit.
# - The first sign may ask macOS for permission to use the key; choose "Always Allow".
# - To remove the identity later: Keychain Access, "login" keychain, search the name, delete the certificate and key.
set -eu

NAME="${MWH_SIGN_IDENTITY:-MacWindowHopper Local Signing}"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

if security find-identity -p codesigning 2>/dev/null | grep -q "\"$NAME\""; then
    echo "setup-signing: \"$NAME\" already exists, nothing to do."
    exit 0
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
MWH_P12_PASS="$(/usr/bin/openssl rand -hex 16)"
export MWH_P12_PASS

cat > "$TMP/openssl.cnf" <<CNF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CNF

/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
    -config "$TMP/openssl.cnf" -keyout "$TMP/key.pem" -out "$TMP/cert.pem" 2>/dev/null
/usr/bin/openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" \
    -out "$TMP/identity.p12" -passout env:MWH_P12_PASS
security import "$TMP/identity.p12" -k "$KEYCHAIN" -P "$MWH_P12_PASS" -T /usr/bin/codesign >/dev/null

if security find-identity -p codesigning 2>/dev/null | grep -q "\"$NAME\""; then
    echo "setup-signing: created \"$NAME\" in the login keychain."
else
    echo "setup-signing: the identity was not found after import." >&2
    exit 1
fi
