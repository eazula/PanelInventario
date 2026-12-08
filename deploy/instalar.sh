#!/usr/bin/env bash
# Instala (o actualiza) el Panel de Inventario como servicio systemd en Linux.
#
#   tar xzf panel-inventario-*.tar.gz
#   cd panel-inventario
#   sudo ./deploy/instalar.sh            # instala en /opt/panel-inventario
#   sudo ./deploy/instalar.sh /otra/ruta # o en otra carpeta
#
# Se puede ejecutar todas las veces que haga falta: para actualizar, descomprime la
# versión nueva y vuelve a lanzarlo. Nunca sobrescribe un config.ini existente.
set -euo pipefail

DESTINO="${1:-/opt/panel-inventario}"
SERVICIO="panel-inventario"
USUARIO="panel"
ORIGEN="$(cd "$(dirname "$0")/.." && pwd)"

paso() { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
aviso() { printf '\033[1;33mAVISO: %s\033[0m\n' "$*"; }
fallo() { printf '\033[1;31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || fallo "ejecútalo con sudo (como root)."
command -v systemctl >/dev/null || fallo "este servidor no usa systemd."

# --- Python -------------------------------------------------------------------
paso "Comprobando Python"
PY="$(command -v python3 || true)"
[ -n "$PY" ] || fallo "no se encuentra python3. Instálalo (p. ej. 'apt install python3 python3-venv' o 'dnf install python3')."
"$PY" -c 'import sys; sys.exit(0 if sys.version_info >= (3, 9) else 1)' \
    || fallo "se necesita Python 3.9 o superior (encontrado $("$PY" -V 2>&1))."
"$PY" -c 'import venv, ensurepip' 2>/dev/null \
    || fallo "falta el módulo venv. En Debian/Ubuntu: apt install python3-venv"
echo "$("$PY" -V)"

# --- Ficheros -------------------------------------------------------------------
paso "Copiando el panel a $DESTINO"
id "$USUARIO" >/dev/null 2>&1 || useradd --system --home-dir "$DESTINO" --shell /usr/sbin/nologin "$USUARIO"
mkdir -p "$DESTINO"
if [ "$ORIGEN" != "$(cd "$DESTINO" && pwd)" ]; then
    # Copia todo menos config.ini, el entorno virtual y los registros
    tar -C "$ORIGEN" --exclude=./config.ini --exclude=./.venv --exclude=./logs --exclude=./__pycache__ -cf - . \
        | tar -C "$DESTINO" -xf -
fi
mkdir -p "$DESTINO/logs"

# --- Entorno virtual ------------------------------------------------------------
paso "Instalando dependencias"
[ -x "$DESTINO/.venv/bin/python" ] || "$PY" -m venv "$DESTINO/.venv"
if [ -d "$DESTINO/wheels" ]; then
    echo "Instalación sin conexión desde wheels/"
    "$DESTINO/.venv/bin/pip" install --no-index --find-links "$DESTINO/wheels" -r "$DESTINO/requirements.txt"
else
    "$DESTINO/.venv/bin/pip" install --upgrade pip
    "$DESTINO/.venv/bin/pip" install -r "$DESTINO/requirements.txt"
fi

# --- Configuración --------------------------------------------------------------
paso "Configuración"
if [ ! -f "$DESTINO/config.ini" ] && [ -f "$ORIGEN/config.ini" ]; then
    cp "$ORIGEN/config.ini" "$DESTINO/config.ini"   # config.ini traído junto al paquete
    echo "Copiado config.ini desde $ORIGEN"
fi
if [ ! -f "$DESTINO/config.ini" ]; then
    cp "$DESTINO/config.ini.example" "$DESTINO/config.ini"
    chown "$USUARIO:$USUARIO" "$DESTINO/config.ini"; chmod 600 "$DESTINO/config.ini"
    aviso "se ha creado $DESTINO/config.ini de ejemplo."
    echo "Edítalo con los datos de Oracle (sudo nano $DESTINO/config.ini) y vuelve a ejecutar este script."
    exit 1
fi
chown -R "$USUARIO:$USUARIO" "$DESTINO"
chmod 600 "$DESTINO/config.ini"   # contiene la contraseña de Oracle
PUERTO="$(sed -nE 's/^[[:space:]]*port[[:space:]]*=[[:space:]]*([0-9]+).*/\1/p' "$DESTINO/config.ini" | head -1)"
PUERTO="${PUERTO:-5000}"
HOST="$(sed -nE 's/^[[:space:]]*host[[:space:]]*=[[:space:]]*([^[:space:];]+).*/\1/p' "$DESTINO/config.ini" | head -1)"
HOST="${HOST:-127.0.0.1}"   # igual que el valor por defecto de app.py
echo "Escucha en: $HOST:$PUERTO"

# El puerto no puede estar ocupado por otro panel o servicio
if command -v ss >/dev/null && ss -ltnH "sport = :$PUERTO" | grep -q . \
   && ! systemctl is-active --quiet "$SERVICIO"; then
    ss -ltnpH "sport = :$PUERTO" || true
    fallo "el puerto $PUERTO ya está en uso. Cambia 'port' en $DESTINO/config.ini y vuelve a ejecutar."
fi

# --- Servicio systemd ----------------------------------------------------------
paso "Instalando el servicio $SERVICIO"
sed -e "s#/opt/panel-inventario#$DESTINO#g" -e "s#^User=.*#User=$USUARIO#" \
    "$DESTINO/deploy/panel-inventario.service" > "/etc/systemd/system/$SERVICIO.service"
# ProtectHome impediría arrancar si el panel está instalado dentro de /home
case "$DESTINO" in /home/*|/root/*) sed -i '/^ProtectHome=/d' "/etc/systemd/system/$SERVICIO.service" ;; esac
systemctl daemon-reload
systemctl enable "$SERVICIO" >/dev/null
systemctl restart "$SERVICIO"

# --- Firewall -------------------------------------------------------------------
paso "Firewall"
if [ "$HOST" = "127.0.0.1" ] || [ "$HOST" = "localhost" ]; then
    echo "Solo escucha en local (detrás de nginx): no se abre ningún puerto."
elif command -v ufw >/dev/null && ufw status | grep -q "Status: active"; then
    ufw allow "$PUERTO/tcp" comment "Panel de Inventario" >/dev/null && echo "ufw: abierto $PUERTO/tcp"
elif command -v firewall-cmd >/dev/null && firewall-cmd --state >/dev/null 2>&1; then
    firewall-cmd --permanent --add-port="$PUERTO/tcp" >/dev/null && firewall-cmd --reload >/dev/null && echo "firewalld: abierto $PUERTO/tcp"
else
    echo "No hay ufw ni firewalld activos; no se toca el firewall."
fi

# --- Comprobación ----------------------------------------------------------------
paso "Comprobando que responde"
command -v curl >/dev/null || { aviso "no hay curl; compruébalo en http://<servidor>:$PUERTO/api/salud"; exit 0; }
for _ in $(seq 1 20); do
    sleep 2
    CODIGO="$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$PUERTO/api/salud" || true)"
    [ "$CODIGO" = "200" ] && break
    [ "$CODIGO" = "503" ] && break
done
case "${CODIGO:-000}" in
    200) printf '\n\033[1;32mPanel instalado y funcionando en http://127.0.0.1:%s\033[0m\n' "$PUERTO"
         echo "Falta publicarlo en nginx: ver $DESTINO/deploy/nginx-panel-inventario.conf (proxy_pass al puerto $PUERTO)." ;;
    503) aviso "el panel arranca pero no conecta con Oracle. Revisa config.ini y $DESTINO/logs/panel.log" ;;
    *)   aviso "el panel no responde. Revisa: journalctl -u $SERVICIO -n 50" ;;
esac
