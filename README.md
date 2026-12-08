# Panel de Inventario

Panel web para seguir en tiempo real el inventario físico del almacén. Consulta Oracle cada 30 segundos y muestra:

- **Resumen**: avance del inventario, líneas con grandes diferencias frente al stock original y lista de ubicaciones sin contar.
- **Mapa del almacén**: planta por pasillos con el estado de cada posición (contada, a medias, con diferencia, pendiente), el alzado de cada estantería y un ranking de pasillos para repartir a los equipos.

Se abre desde cualquier navegador de la red (PC, tablet o pantalla del almacén), sin instalar nada en los puestos.

| Documento | Para quién |
|---|---|
| [docs/INSTALACION.md](docs/INSTALACION.md) | Sistemas: instalar el panel en el servidor Linux, certificado SSL, nginx y mantenimiento |
| [docs/MANUAL_USUARIO.md](docs/MANUAL_USUARIO.md) | Responsables del inventario: cómo leer y usar el panel |

## Producción

| | |
|---|---|
| URL | **https://panel-inventario.dikar.es** |
| Servidor | Linux `192.168.200.11`, carpeta `/opt/panel-inventario` |
| Servicio | `panel-inventario` (systemd, usuario `panel`), escucha en `127.0.0.1:5000` |
| Proxy | nginx: `/etc/nginx/sites-available/panel-inventario` |
| Certificado | `/etc/ssl/certs/panel-inventario.dikar.es.crt`, firmado por "Dikar - CA interna" (`/root/ca`), válido 825 días |
| Base de datos | Oracle `192.168.200.195:1521/LBRSTP` |

Instalar o actualizar, en el servidor (detalle en [docs/INSTALACION.md](docs/INSTALACION.md)):

```bash
tar xzf panel-inventario-AAAAMMDD.tar.gz && cd panel-inventario
sudo ./deploy/instalar.sh          # servicio (la primera vez pide rellenar config.ini)
sudo ./deploy/certificado.sh       # certificado SSL (crear o renovar)
sudo cp deploy/nginx-panel-inventario.conf /etc/nginx/sites-available/panel-inventario
sudo ln -sf /etc/nginx/sites-available/panel-inventario /etc/nginx/sites-enabled/
sudo nginx -t && sudo systemctl reload nginx
```

**Certificado:** caduca a los 825 días (2 años y 3 meses). Renovar un mes antes con `sudo /opt/panel-inventario/deploy/certificado.sh`. Para ver la fecha: `openssl x509 -in /etc/ssl/certs/panel-inventario.dikar.es.crt -noout -enddate`.

## Puesta en marcha rápida (equipo de desarrollo)

```powershell
pip install -r requirements.txt
copy config.ini.example config.ini   # y rellenar los datos de Oracle
python app.py
```

Abrir `http://localhost:5000`. En producción va en un servidor Linux como servicio systemd detrás de nginx (ver [docs/INSTALACION.md](docs/INSTALACION.md)). Con `demo = true` en `config.ini` funciona con datos inventados, sin Oracle.

## Cómo funciona

```
Navegador ──(cada 30 s)──► app.py (Flask + waitress) ──► Oracle
   index.html                 /api/datos   diferencias + pendientes + total
                              /api/mapa    posiciones (al abrir la página)
                              /api/salud   comprobación para monitorización
```

- **app.py**: servidor web. Lee las consultas de la carpeta `sql/`, las ejecuta con un pool de conexiones `python-oracledb` (modo *thin*, no necesita Oracle Client) y devuelve JSON.
- **static/index.html**: toda la interfaz (HTML, CSS y JavaScript en un solo fichero, sin dependencias externas salvo las fuentes de Google). Los cálculos de desviación, umbral y estado del mapa se hacen en el navegador.
- **sql/**: una consulta por fichero. Se leen en cada petición, así que **se pueden modificar sin reiniciar el servidor**.

### Consultas (`sql/`)

Todas reciben `:empresa`, `:almacen` y `:zona` desde `[filtros]` de `config.ini` (cada consulta usa solo las que necesita).

| Fichero | Qué devuelve | Tablas |
|---|---|---|
| `diferencias.sql` | Líneas inventariadas con cantidad contada, stock original y diferencia | `dk_v_inventdik2026` |
| `no_inventariadas.sql` | Ubicaciones previstas en el inventario que aún no tienen ninguna línea contada | `stocks_detallado`, `dk_dik_inventario`, `dk_dik_inventario_ubi` |
| `total_ubicaciones.sql` | Número de ubicaciones previstas (base del % de avance) | `stocks_detallado`, `dk_dik_inventario_ubi` |
| `mapa.sql` | Pasillo, profundidad y altura de cada ubicación no bloqueada | `ubicaciones_mapa` |

**Ámbito del inventario**: una ubicación entra en el inventario si tiene registro en `stocks_detallado` y está cargada en `dk_dik_inventario_ubi` (mismo almacén y zona). Se considera contada en cuanto tiene alguna línea en `dk_dik_inventario`.

### Reglas de negocio (en `static/index.html`)

- **Desviación %** = (contado − stock original) / stock original × 100.
- **Gran diferencia**: |desviación| ≥ umbral **y** |diferencia| ≥ mínimo de unidades (los dos se ajustan en pantalla; por defecto ±20 % y 1 ud).
- **Sin stock previo**: stock original 0 (o vacío) y se ha contado algo. Siempre cuenta como gran diferencia.
- **Mapa**: cada celda es una profundidad de un pasillo (todas sus alturas). Su color es el peor estado de sus ubicaciones: *con gran diferencia* > *a medias* > *pendiente* / *contada*. Las ubicaciones que no están en el inventario se pintan como *fuera del inventario* y no cuentan en los indicadores.

### API

| Ruta | Respuesta |
|---|---|
| `GET /api/datos` | `{actualizado, demo, filtros, refresco, total_ubicaciones, diferencias[], pendientes[]}` |
| `GET /api/mapa` | `[{ubicacion, pasillo, profundidad, altura}]` |
| `GET /api/salud` | `200 {"ok": true}` si Oracle responde; `503` si no |

Si Oracle falla, la API devuelve `500 {"error": "..."}`. El panel muestra el aviso y lo reintenta en el siguiente refresco, y el error queda en `logs/panel.log`.

## Configuración (`config.ini`)

| Sección | Clave | Descripción |
|---|---|---|
| `[oracle]` | `user`, `password` | Credenciales (se admite usuario proxy, p. ej. `ODBC[CONTA]`) |
| | `dsn` | `servidor:puerto/servicio` |
| | `timeout` | Segundos máximos por consulta (60) |
| `[filtros]` | `empresa`, `almacen`, `zona` | Ámbito del inventario |
| `[panel]` | `host`, `port` | Dirección y puerto de escucha (`127.0.0.1`, `5000`). En el servidor se publica con nginx |
| | `refresco` | Segundos entre actualizaciones (mínimo 5) |
| | `demo` | `true` = datos inventados, sin Oracle |

`config.ini` contiene la contraseña: no se sube al control de versiones (`.gitignore`).

## Estructura

```
app.py                  servidor web y API
config.ini.example      plantilla de configuración
requirements.txt        dependencias (flask, oracledb, waitress)
sql/                    consultas Oracle
static/                 interfaz (index.html, logos)
deploy/                 instalación en servidor
  instalar.sh             instala/actualiza el servicio systemd
  certificado.sh          crea/renueva el certificado SSL con la CA interna
  nginx-panel-inventario.conf   sitio nginx (HTTPS + proxy)
  panel-inventario.service      plantilla del servicio systemd
  desinstalar.sh          quita el servicio
  *.ps1                   equivalentes para Windows
docs/                   documentación
logs/                   registro del servidor (se crea solo)
```
