# Instalación en servidor Linux

Guía para instalar el Panel de Inventario en el servidor Linux de Dikar (`192.168.200.11`) como servicio **systemd**, publicado con **nginx** en **https://panel-inventario.dikar.es**. El servicio arranca solo con el servidor y se reinicia si se cae.

```
navegador ──► https://panel-inventario.dikar.es  nginx ──► 127.0.0.1:5000  servicio panel-inventario (usuario panel) ──► Oracle :1521
```

El panel escucha solo en local. Es nginx quien lo expone con el dominio, así que no hace falta abrir ningún puerto más.

## Resumen de pasos

1. [Subir y descomprimir el paquete](#1-subir-y-descomprimir-el-paquete)
2. [Configurar `config.ini`](#2-configurar-configini)
3. [Instalar el servicio](#3-instalar-el-servicio)
4. [Crear el certificado SSL](#4-crear-el-certificado-ssl)
5. [Publicarlo en nginx](#5-publicarlo-en-nginx)
6. [Comprobar](#6-comprobar)

## Requisitos

- Linux con **systemd** (Debian 11+, Ubuntu 20.04+, RHEL/Rocky/Alma 8+…).
- **Python 3.9 o superior** con el módulo `venv`:
  - Debian/Ubuntu: `sudo apt install python3 python3-venv curl`
  - RHEL/Rocky/Alma: `sudo dnf install python3 curl`
- Acceso por red al Oracle `192.168.200.195:1521`. **No hace falta Oracle Client.**
- Un usuario de Oracle con permiso de lectura sobre `dk_v_inventdik2026`, `dk_dik_inventario`, `dk_dik_inventario_ubi`, `stocks_detallado` y `ubicaciones_mapa`.
- **nginx** instalado (proxy inverso).
- Un puerto local libre para el panel (por defecto **5000**). Si otro panel ya lo usa, cambia `port` en `config.ini`. El instalador avisa si está ocupado.
- El usuario de sistema **`panel`**. Si ya existe porque lo usan otros paneles, se reutiliza; si no, el instalador lo crea.
- El DNS interno resuelve `panel-inventario.dikar.es` → `192.168.200.11` (ya configurado).
- La CA interna **"Dikar - CA interna"** en `/root/ca/ca.crt` y `/root/ca/ca.key` (ya existe; es la que firma `horas.dikar.es`).

## 1. Subir y descomprimir el paquete

Desde tu PC:

```bash
scp panel-inventario-AAAAMMDD.tar.gz usuario@192.168.200.11:/tmp/
```

En el servidor:

```bash
cd /tmp
tar xzf panel-inventario-AAAAMMDD.tar.gz
cd panel-inventario
```

El paquete **no incluye `config.ini`**, porque contiene la contraseña de Oracle. Si ya tienes uno preparado, súbelo y déjalo dentro de esta carpeta `panel-inventario` antes del paso 3; el instalador lo copiará solo.

### Servidor sin internet

El instalador descarga las dependencias de internet. Si el servidor no tiene salida, prepáralas en otra máquina Linux **con la misma versión de Python**:

```bash
python3 -m pip download -r requirements.txt -d wheels
```

Copia la carpeta `wheels` dentro de `panel-inventario`. El instalador la detecta e instala sin conexión.

## 2. Configurar `config.ini`

Si no has traído uno, lánzalo una primera vez: crea `/opt/panel-inventario/config.ini` de ejemplo y se para.

```bash
sudo ./deploy/instalar.sh
sudo nano /opt/panel-inventario/config.ini
```

```ini
[oracle]
user = USUARIO
password = CONTRASEÑA
dsn = 192.168.200.195:1521/LBRSTP
timeout = 60

[filtros]
empresa = 001
almacen = 01
zona = 01

[panel]
; solo local: lo publica nginx
host = 127.0.0.1
; un puerto que no use otro panel
port = 5000
refresco = 30
demo = false
```

El resto de opciones están explicadas en el propio fichero y en el [README](../README.md#configuración-configini).

> Si subes el `config.ini` de un PC de pruebas, comprueba que tiene `host = 127.0.0.1`. Con `0.0.0.0` el panel quedaría accesible por el puerto saltándose nginx, y el instalador abriría ese puerto en el firewall.

## 3. Instalar el servicio

```bash
sudo ./deploy/instalar.sh
```

El instalador:

- copia el panel a `/opt/panel-inventario` (otra carpeta: `sudo ./deploy/instalar.sh /ruta`);
- usa el usuario `panel` para ejecutar el servicio (lo crea solo si no existe);
- comprueba que el puerto no está ocupado por otro panel;
- crea el entorno virtual `.venv` e instala las dependencias;
- deja `config.ini` legible solo por `panel` (permisos `600`);
- instala y arranca el servicio **panel-inventario** (`/etc/systemd/system/panel-inventario.service`);
- con `host = 127.0.0.1` no toca el firewall;
- comprueba que el panel responde y conecta con Oracle.

Debe terminar con `Panel instalado y funcionando en http://127.0.0.1:5000`.

## 4. Crear el certificado SSL

`panel-inventario.dikar.es` es un nombre **solo interno**: no existe en el DNS público, así que Let's Encrypt no puede validarlo. El certificado lo firma la CA de la empresa, **"Dikar - CA interna"**, la misma que firma `horas.dikar.es`, `bloqueoslibra.dikar.es` y `panelcalidad.dikar.es`.

| Fichero | Ruta |
|---|---|
| Certificado de la CA | `/root/ca/ca.crt` |
| Clave de la CA (**secreta**) | `/root/ca/ca.key` |
| Certificado del panel | `/etc/ssl/certs/panel-inventario.dikar.es.crt` |
| Clave del panel | `/etc/ssl/private/panel-inventario.dikar.es.key` |

```bash
sudo ./deploy/certificado.sh
```

El script:

- comprueba que la CA y su clave existen y se corresponden;
- crea la clave del panel o, si ya existe, la reutiliza;
- firma el certificado con la CA, válido **825 días**, con el nombre en `subjectAltName` (sin él Chrome y Edge lo rechazan);
- verifica el certificado contra la CA y lo instala en `/etc/ssl/certs/`;
- recarga nginx si su configuración es válida.

Al final muestra la fecha de caducidad (`Válido hasta: …`). **Apúntala** (ver [Renovación del certificado](#renovación-del-certificado)).

Si la clave de la CA tiene contraseña, el script la pide al firmar. Si la CA estuviera en otra carpeta: `sudo CA_DIR=/ruta/ca ./deploy/certificado.sh`.

<details>
<summary>Hacerlo a mano, sin el script</summary>

```bash
CA_CRT=/root/ca/ca.crt
CA_KEY=/root/ca/ca.key
D=panel-inventario.dikar.es
cd /tmp
sudo openssl req -new -newkey rsa:2048 -nodes -keyout /etc/ssl/private/$D.key -out $D.csr -subj "/CN=$D"
printf "subjectAltName=DNS:$D\nkeyUsage=critical,digitalSignature,keyEncipherment\nextendedKeyUsage=serverAuth\nbasicConstraints=CA:FALSE\n" > $D.ext
sudo openssl x509 -req -in $D.csr -CA "$CA_CRT" -CAkey "$CA_KEY" -CAcreateserial \
     -days 825 -sha256 -extfile $D.ext -out /etc/ssl/certs/$D.crt
sudo chmod 644 /etc/ssl/certs/$D.crt
sudo chmod 600 /etc/ssl/private/$D.key
rm -f $D.csr $D.ext
sudo openssl verify -CAfile "$CA_CRT" /etc/ssl/certs/$D.crt     # debe decir: OK
```

Las variables (`D`, `CA_CRT`, `CA_KEY`) solo existen en la consola donde se definen. Si abres otra consola o cambias a `sudo -i`, hay que volver a definirlas. Si no, `openssl` falla con `fopen(, r)`.

</details>

## 5. Publicarlo en nginx

La plantilla [deploy/nginx-panel-inventario.conf](../deploy/nginx-panel-inventario.conf) ya está preparada para `panel-inventario.dikar.es`, con los certificados de `/etc/ssl/` y el proxy al puerto 5000. Si usas otro puerto, cambia `proxy_pass`.

```bash
sudo cp /opt/panel-inventario/deploy/nginx-panel-inventario.conf /etc/nginx/sites-available/panel-inventario
sudo ln -sf /etc/nginx/sites-available/panel-inventario /etc/nginx/sites-enabled/
# RHEL/Rocky: sudo cp ... /etc/nginx/conf.d/panel-inventario.conf
sudo nginx -t && sudo systemctl reload nginx
```

La plantilla también:

- redirige HTTP a HTTPS;
- **comprime las respuestas** (los datos del mapa bajan de unos 280 KB a unos 30 KB);
- trae comentadas las líneas `allow`/`deny` para **limitar el acceso a la red interna**.

Si `nginx -t` avisa de *conflicting server name "panel-inventario.dikar.es"*, otro sitio ya usa ese nombre. Desactívalo (`sudo rm /etc/nginx/sites-enabled/ESE-SITIO`) y recarga.

## 6. Comprobar

En el servidor:

```bash
systemctl status panel-inventario --no-pager
curl -s http://127.0.0.1:5000/api/salud                    # {"ok":true}
echo | openssl s_client -connect panel-inventario.dikar.es:443 -servername panel-inventario.dikar.es 2>/dev/null \
  | openssl x509 -noout -subject -issuer -enddate
# subject=CN = panel-inventario.dikar.es / issuer=CN = Dikar - CA interna
```

Desde un PC, abre **https://panel-inventario.dikar.es**: debe salir el panel con el candado y sin avisos.

### Que los PCs confíen en la CA

Si un PC ya abre `horas.dikar.es` sin avisos, ya confía en la CA y no hay que hacer nada. Si no, hay que instalarle `ca.crt` como *entidad de certificación raíz de confianza*. Solo el **certificado** de la CA, **nunca `ca.key`**:

```bash
sudo cp /root/ca/ca.crt /tmp/dikar-ca.crt && sudo chmod 644 /tmp/dikar-ca.crt   # en el servidor
scp usuario@192.168.200.11:/tmp/dikar-ca.crt .                                   # desde el PC
```

- **Todos los PCs del dominio (recomendado):** directiva de grupo → *Configuración del equipo → Directivas → Configuración de Windows → Configuración de seguridad → Directivas de clave pública → Entidades de certificación raíz de confianza → Importar* `dikar-ca.crt`.
- **Un PC suelto:** `certutil -addstore -f Root dikar-ca.crt` (como Administrador), o doble clic → *Instalar certificado → Equipo local → Entidades de certificación raíz de confianza*.
- **Firefox:** usa su propio almacén. Activa `security.enterprise_roots.enabled = true` (en `about:config` o por directiva) para que use el de Windows.
- **Tablets y móviles:** instalar `dikar-ca.crt` a mano en cada uno.

## Renovación del certificado

| Qué | Validez | Cuándo renovar |
|---|---|---|
| Certificado del panel | **825 días** (2 años y 3 meses) | Un mes antes de que caduque |
| CA interna (`/root/ca/ca.crt`) | La que se le dio al crearla | Ver su fecha con el comando de abajo |

Para ver cuándo caduca cada uno:

```bash
openssl x509 -in /etc/ssl/certs/panel-inventario.dikar.es.crt -noout -enddate
sudo openssl x509 -in /root/ca/ca.crt -noout -enddate
```

**Para renovar**, el mismo comando que para crearlo. Reutiliza la clave, firma un certificado nuevo y recarga nginx, sin cortar el servicio:

```bash
sudo /opt/panel-inventario/deploy/certificado.sh
```

No hay que tocar nada en los PCs: el certificado nuevo lo firma la misma CA.

**Aviso automático (recomendado):** esta tarea de cron escribe en el registro del sistema cuando falten menos de 30 días:

```bash
echo '0 8 * * 1 root openssl x509 -in /etc/ssl/certs/panel-inventario.dikar.es.crt -noout -checkend 2592000 >/dev/null || logger -p user.warning "Certificado panel-inventario.dikar.es caduca en menos de 30 dias"' \
  | sudo tee /etc/cron.d/aviso-cert-panel-inventario
```

Se consulta con `journalctl -p warning | grep panel-inventario`. Si tenéis monitorización (Zabbix, Uptime Kuma…), es mejor añadir allí un chequeo de caducidad SSL de `https://panel-inventario.dikar.es`.

Cuando caduque la **CA**, hay que crear una nueva, volver a firmar todos los certificados (`horas`, `bloqueoslibra`, `panelcalidad`, `panel-inventario`) y distribuir la CA nueva a los PCs.

## Operación diaria

| Tarea | Comando |
|---|---|
| Estado | `systemctl status panel-inventario` |
| Parar / arrancar / reiniciar | `sudo systemctl stop`, `start` o `restart panel-inventario` |
| Registro del servicio | `journalctl -u panel-inventario -n 100` |
| Registro del panel | `/opt/panel-inventario/logs/panel.log` (rota a los 5 MB, guarda 5) |
| Comprobar Oracle | `curl http://127.0.0.1:5000/api/salud` → `{"ok":true}` |
| Caducidad del certificado | `openssl x509 -in /etc/ssl/certs/panel-inventario.dikar.es.crt -noout -enddate` |
| Renovar el certificado | `sudo /opt/panel-inventario/deploy/certificado.sh` |
| Desinstalar | `sudo /opt/panel-inventario/deploy/desinstalar.sh` (no borra la carpeta) |

**Qué necesita reinicio y qué no:**

- `sql/*.sql`: **sin reinicio**. Se aplica en el siguiente refresco.
- `static/index.html`: **sin reinicio**. Los usuarios lo verán al recargar la página.
- `config.ini` y `app.py`: `sudo systemctl restart panel-inventario`.

## Actualizar a una versión nueva

Sube el paquete nuevo, descomprímelo y vuelve a lanzar el instalador:

```bash
cd /tmp && tar xzf panel-inventario-NUEVO.tar.gz && cd panel-inventario && sudo ./deploy/instalar.sh
```

Sustituye los ficheros, actualiza las dependencias y reinicia el servicio. **Nunca sobrescribe `config.ini`** ni toca el certificado ni nginx.

## Monitorización

`GET /api/salud` devuelve **200** si el panel está levantado y Oracle responde, y **503** si Oracle no responde. Sirve para cualquier monitor HTTP (Zabbix, Nagios, Uptime Kuma, PRTG…).

## Seguridad

- El panel **no tiene usuario ni contraseña**: cualquiera que llegue al dominio puede verlo. Es un nombre solo interno, pero si hiciera falta se puede limitar a ciertas subredes con `allow`/`deny` en el sitio de nginx (vienen comentadas en la plantilla), o añadir autenticación básica de nginx (`auth_basic`).
- Con `host = 127.0.0.1` el panel no es accesible por el puerto directamente: solo a través de nginx.
- El servicio se ejecuta con el usuario sin privilegios `panel` y con protecciones de systemd: solo puede escribir en su carpeta `logs`.
- `/root/ca/ca.key` firma los certificados de todas las webs internas: **no la copies nunca fuera del servidor** y guarda una copia de seguridad cifrada.
- Usa en Oracle un usuario de **solo lectura**. El panel solo ejecuta `SELECT`.

## Problemas frecuentes

| Síntoma | Causa probable |
|---|---|
| "el panel arranca pero no conecta con Oracle" | `dsn`, usuario o contraseña incorrectos, o firewall hacia Oracle. Ver `logs/panel.log`. |
| `falta el módulo venv` | `sudo apt install python3-venv` |
| `ORA-00942: table or view does not exist` | El usuario de Oracle no ve alguna tabla. Revisar permisos o sinónimos. |
| `DPY-4011` / `timed out` | Oracle no responde o la consulta tarda más de `timeout` (en `config.ini`). |
| `502 Bad Gateway` | El servicio no está en marcha o `proxy_pass` apunta a otro puerto. Ver `systemctl status panel-inventario` y comparar con `port` de `config.ini`. |
| `504 Gateway Timeout` | Oracle tarda más que `proxy_read_timeout`. Subirlo en nginx o revisar la consulta. |
| "el puerto 5000 ya está en uso" al instalar | Lo usa otro panel. Cambia `port` en `config.ini` (y en `proxy_pass`) y vuelve a lanzar el instalador. |
| El navegador muestra el certificado de `horas.dikar.es` | nginx no tiene el sitio del panel activo. Repetir el paso 5. |
| Aviso "la conexión no es privada" con el certificado correcto | Ese PC no confía en la CA. Ver [Que los PCs confíen en la CA](#que-los-pcs-confíen-en-la-ca). |
| `openssl` falla con `fopen(, r)` / `No such file` | Variables vacías (consola nueva). Usar `deploy/certificado.sh`, que no depende de ellas. |
| `nginx -t`: *conflicting server name* | Otro sitio usa `panel-inventario.dikar.es`. Desactivarlo. |
| En SELinux (RHEL/Rocky) nginx devuelve 502 | `sudo setsebool -P httpd_can_network_connect 1` |
| `status=226/NAMESPACE` / `Failed to set up mount namespacing: .../logs` | Falta la carpeta `logs`. `sudo mkdir -p /opt/panel-inventario/logs && sudo chown -R panel:panel /opt/panel-inventario && sudo systemctl restart panel-inventario` (corregido en el servicio a partir del paquete del 10/11/2026). |
| El servicio se reinicia en bucle | `journalctl -u panel-inventario -n 50`. Suele ser un error en `config.ini` o el puerto ocupado (`ss -ltnp \| grep 5000`). |
| El mapa sale todo en gris claro ("fuera del inventario") | `dk_dik_inventario_ubi` está vacía o no tiene el almacén o la zona configurados. |

## Anexo: servidor Windows

La carpeta `deploy/` incluye también `instalar.ps1`, `desinstalar.ps1` y `descargar_paquetes.ps1`. Hacen lo mismo en Windows, registrando una tarea programada que arranca con el sistema. Se ejecutan como Administrador:

```powershell
powershell -ExecutionPolicy Bypass -File deploy\instalar.ps1
```
