#!/usr/bin/env bash
# Crea o renueva el certificado SSL del panel firmado con la CA interna de Dikar.
#
#   sudo ./deploy/certificado.sh                      # panel-inventario.dikar.es, CA en /root/ca
#   sudo ./deploy/certificado.sh otro.dikar.es        # otro dominio
#   sudo CA_DIR=/ruta/ca ./deploy/certificado.sh      # CA en otra carpeta
#
# Si la clave del dominio ya existe se reutiliza (renovación); si no, se crea.
# Al terminar recarga nginx y muestra la nueva fecha de caducidad.
set -euo pipefail

D="${1:-panel-inventario.dikar.es}"
CA_DIR="${CA_DIR:-/root/ca}"
CA_CRT="$CA_DIR/ca.crt"
CA_KEY="$CA_DIR/ca.key"
CRT="${CERT_DIR:-/etc/ssl/certs}/$D.crt"
KEY="${KEY_DIR:-/etc/ssl/private}/$D.key"
DIAS=825   # máximo que aceptan Chrome y Safari para certificados de servidor

fallo() { printf '\033[1;31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || fallo "ejecútalo con sudo."
[ -f "$CA_CRT" ] || fallo "no existe $CA_CRT (indica la carpeta con CA_DIR=...)."
[ -f "$CA_KEY" ] || fallo "no existe $CA_KEY."
[ "$(openssl x509 -in "$CA_CRT" -noout -modulus | openssl md5)" = "$(openssl rsa -in "$CA_KEY" -noout -modulus | openssl md5)" ] \
    || fallo "la clave $CA_KEY no corresponde a $CA_CRT."
openssl x509 -in "$CA_CRT" -noout -checkend $((DIAS * 86400)) >/dev/null \
    || echo "AVISO: la CA caduca antes que el certificado ($(openssl x509 -in "$CA_CRT" -noout -enddate | cut -d= -f2))."

echo "CA:      $(openssl x509 -in "$CA_CRT" -noout -subject | sed 's/^subject=//')"
echo "Dominio: $D"
[ -f "$CRT" ] && echo "Caducidad actual: $(openssl x509 -in "$CRT" -noout -enddate | cut -d= -f2)"

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
if [ -f "$KEY" ]; then
    echo "Reutilizando la clave $KEY"
else
    openssl genrsa -out "$KEY" 2048 2>/dev/null
    echo "Creada la clave $KEY"
fi
chmod 600 "$KEY"

openssl req -new -key "$KEY" -out "$TMP/$D.csr" -subj "/CN=$D"
printf 'subjectAltName=DNS:%s\nkeyUsage=critical,digitalSignature,keyEncipherment\nextendedKeyUsage=serverAuth\nbasicConstraints=CA:FALSE\n' "$D" > "$TMP/$D.ext"
openssl x509 -req -in "$TMP/$D.csr" -CA "$CA_CRT" -CAkey "$CA_KEY" -CAcreateserial \
    -days "$DIAS" -sha256 -extfile "$TMP/$D.ext" -out "$TMP/$D.crt" 2>/dev/null
openssl verify -CAfile "$CA_CRT" "$TMP/$D.crt" >/dev/null || fallo "el certificado generado no valida contra la CA."

install -m 644 "$TMP/$D.crt" "$CRT"
echo "Certificado: $CRT"
echo "Válido hasta: $(openssl x509 -in "$CRT" -noout -enddate | cut -d= -f2)"

if command -v nginx >/dev/null; then
    nginx -t 2>/dev/null && systemctl reload nginx && echo "nginx recargado." \
        || echo "AVISO: 'nginx -t' falla; revisa la configuración antes de recargar."
fi
