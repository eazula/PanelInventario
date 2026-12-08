#!/usr/bin/env bash
# Detiene y elimina el servicio del Panel de Inventario. No borra la carpeta ni config.ini.
#   sudo ./deploy/desinstalar.sh
set -euo pipefail
SERVICIO="panel-inventario"

[ "$(id -u)" -eq 0 ] || { echo "Ejecútalo con sudo." >&2; exit 1; }
systemctl disable --now "$SERVICIO" 2>/dev/null || true
rm -f "/etc/systemd/system/$SERVICIO.service"
systemctl daemon-reload
echo "Servicio $SERVICIO eliminado. La carpeta del panel se conserva."
echo "Si se abrió el puerto en el firewall, ciérralo a mano (ufw delete allow <puerto>/tcp)."
