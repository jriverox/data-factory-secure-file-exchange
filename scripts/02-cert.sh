#!/usr/bin/env bash
set -euo pipefail

KV_NAME="${1:-kv-poc-pb3ke}"
CERT_NAME="cifrado-compartido-dev"
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

echo "Key Vault destino: $KV_NAME"
echo "Directorio temporal: $WORK_DIR"

openssl req -x509 -newkey rsa:2048 -nodes \
  -keyout "$WORK_DIR/private.key" \
  -out "$WORK_DIR/cert.pem" \
  -days 365 \
  -subj "/CN=${CERT_NAME}" \
  -addext "keyUsage=keyEncipherment,dataEncipherment"

PFX_PASSWORD="$(openssl rand -base64 24)"
openssl pkcs12 -export \
  -inkey "$WORK_DIR/private.key" \
  -in "$WORK_DIR/cert.pem" \
  -out "$WORK_DIR/cert.pfx" \
  -passout "pass:${PFX_PASSWORD}"

cat > "$WORK_DIR/policy.json" <<POLICY
{
  "issuerParameters": { "name": "Unknown" },
  "keyProperties": {
    "exportable": false,
    "keySize": 2048,
    "keyType": "RSA",
    "reuseKey": false
  },
  "secretProperties": { "contentType": "application/x-pkcs12" },
  "x509CertificateProperties": {
    "subject": "CN=${CERT_NAME}",
    "validityInMonths": 12
  }
}
POLICY

az keyvault certificate import \
  --vault-name "$KV_NAME" \
  --name "$CERT_NAME" \
  --file "$WORK_DIR/cert.pfx" \
  --password "$PFX_PASSWORD" \
  --policy "@$WORK_DIR/policy.json" \
  -o none

mkdir -p "$REPO_ROOT/test-data"
rm -f "$REPO_ROOT/test-data/compartido.pem"
az keyvault certificate download \
  --vault-name "$KV_NAME" \
  --name "$CERT_NAME" \
  --file "$REPO_ROOT/test-data/compartido.pem" \
  --encoding PEM

echo "Certificado importado. Pública exportada a test-data/compartido.pem"
echo "Propiedades de la llave en Key Vault:"
az keyvault certificate show --vault-name "$KV_NAME" --name "$CERT_NAME" \
  --query "{exportable: policy.keyProperties.exportable, keyType: policy.keyProperties.keyType, keySize: policy.keyProperties.keySize}" \
  -o json
