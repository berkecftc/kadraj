#!/bin/bash
# Creates a self-signed code signing certificate in your login keychain.
#
# Ad-hoc signed builds get a new identity on every build, so macOS forgets the
# Screen Recording permission each time. Signing every build with the same local
# certificate keeps the permission across rebuilds.
#
#   ./scripts/create-signing-cert.sh            # creates "Kadraj Local Signing"
#   ./scripts/create-signing-cert.sh "My Name"  # custom certificate name
#
# The private key never leaves your Mac. Remove it any time from Keychain Access.
set -euo pipefail

NAME="${1:-Kadraj Local Signing}"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

if security find-certificate -c "$NAME" "$KEYCHAIN" >/dev/null 2>&1; then
  echo "✓ Certificate \"$NAME\" already exists in the login keychain"
  exit 0
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
chmod 700 "$WORK"

cat > "$WORK/cert.cnf" <<EOF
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
subjectKeyIdentifier = hash
EOF

echo "▸ Generating key and certificate (valid for 10 years)…"
openssl req -x509 -newkey rsa:2048 -sha256 -nodes -days 3650 \
  -config "$WORK/cert.cnf" -keyout "$WORK/key.pem" -out "$WORK/cert.pem" 2>/dev/null

# Throwaway password that only protects the temporary .p12 file.
P12PASS="$(openssl rand -hex 16)"
LEGACY=()
if openssl version | grep -q "^OpenSSL 3"; then LEGACY=(-legacy); fi
openssl pkcs12 -export ${LEGACY[@]+"${LEGACY[@]}"} \
  -inkey "$WORK/key.pem" -in "$WORK/cert.pem" -name "$NAME" \
  -out "$WORK/cert.p12" -passout "pass:$P12PASS"

echo "▸ Importing into the login keychain…"
security import "$WORK/cert.p12" -k "$KEYCHAIN" -P "$P12PASS" -T /usr/bin/codesign >/dev/null

echo "✓ Created \"$NAME\". ./scripts/build.sh will now sign with it."
echo "  If macOS asks whether codesign may use the key, choose \"Always Allow\"."
