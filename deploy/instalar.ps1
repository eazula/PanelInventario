<#
.SYNOPSIS
  Instala el Panel de Inventario como servicio en un servidor Windows.

.DESCRIPTION
  1. Crea un entorno virtual de Python (.venv) e instala las dependencias
     (desde internet o, si existe la carpeta "wheels", sin conexion).
  2. Crea config.ini a partir de config.ini.example si no existe y limita su acceso.
  3. Abre el puerto en el firewall de Windows.
  4. Registra una tarea programada "PanelInventario" que arranca con el servidor,
     se ejecuta como SYSTEM y se reinicia sola si se cae.
  5. Arranca el panel y comprueba que responde.

  Ejecutar en PowerShell como Administrador desde la carpeta del panel:
      powershell -ExecutionPolicy Bypass -File deploy\instalar.ps1

.PARAMETER Python
  Ruta a python.exe si no esta en el PATH (por defecto se busca "py -3" o "python").
#>
param(
    [string]$Python = ""
)

$ErrorActionPreference = "Stop"
$Tarea = "PanelInventario"
$Raiz = Split-Path -Parent $PSScriptRoot

function Paso($t) { Write-Host "`n==> $t" -ForegroundColor Cyan }

# --- Comprobaciones ---------------------------------------------------------
$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) { throw "Ejecuta este script en una consola de PowerShell abierta como Administrador." }

Paso "Buscando Python"
if (-not $Python) {
    if (Get-Command py -ErrorAction SilentlyContinue) { $Python = (& py -3 -c "import sys; print(sys.executable)") }
    elseif (Get-Command python -ErrorAction SilentlyContinue) { $Python = (Get-Command python).Source }
    else { throw "No se encuentra Python. Instala Python 3.10 o superior 'para todos los usuarios'." }
}
$ver = & $Python -c "import sys; print('%d.%d' % sys.version_info[:2])"
if ([version]$ver -lt [version]"3.10") { throw "Se necesita Python 3.10 o superior (encontrado $ver en $Python)." }
if ($Python -like "*\AppData\*") {
    Write-Warning "Python esta instalado solo para el usuario actual ($Python). Se recomienda instalarlo 'para todos los usuarios'."
}
Write-Host "Python $ver en $Python"

# --- Entorno virtual y dependencias -----------------------------------------
Paso "Creando entorno virtual e instalando dependencias"
$venvPy = Join-Path $Raiz ".venv\Scripts\python.exe"
if (-not (Test-Path $venvPy)) { & $Python -m venv (Join-Path $Raiz ".venv") }
$wheels = Join-Path $Raiz "wheels"
$req = Join-Path $Raiz "requirements.txt"
if (Test-Path $wheels) {
    Write-Host "Instalacion sin conexion desde $wheels"
    & $venvPy -m pip install --no-index --find-links $wheels -r $req
} else {
    & $venvPy -m pip install --upgrade pip
    & $venvPy -m pip install -r $req
}
if ($LASTEXITCODE -ne 0) { throw "Fallo la instalacion de dependencias." }

# --- Configuracion ----------------------------------------------------------
Paso "Configuracion"
$config = Join-Path $Raiz "config.ini"
if (-not (Test-Path $config)) {
    Copy-Item (Join-Path $Raiz "config.ini.example") $config
    Write-Warning "Se ha creado config.ini de ejemplo. Editalo con los datos de Oracle y vuelve a ejecutar este script."
    notepad $config
    exit 1
}
# Solo Administradores y SYSTEM pueden leer config.ini (contiene la contrasena de Oracle)
& icacls $config /inheritance:r /grant:r "*S-1-5-32-544:(F)" "*S-1-5-18:(F)" | Out-Null
$puerto = 5000
$m = Select-String -Path $config -Pattern '^\s*port\s*=\s*(\d+)' | Select-Object -First 1
if ($m) { $puerto = [int]$m.Matches[0].Groups[1].Value }
Write-Host "Puerto del panel: $puerto"

# --- Firewall ---------------------------------------------------------------
Paso "Abriendo el puerto $puerto en el firewall"
Get-NetFirewallRule -DisplayName "Panel de Inventario" -ErrorAction SilentlyContinue | Remove-NetFirewallRule
New-NetFirewallRule -DisplayName "Panel de Inventario" -Direction Inbound -Protocol TCP -LocalPort $puerto -Action Allow -Profile Domain,Private | Out-Null

# --- Tarea programada (servicio) --------------------------------------------
Paso "Registrando la tarea programada '$Tarea'"
if (Get-ScheduledTask -TaskName $Tarea -ErrorAction SilentlyContinue) {
    Stop-ScheduledTask -TaskName $Tarea -ErrorAction SilentlyContinue
    Unregister-ScheduledTask -TaskName $Tarea -Confirm:$false
}
$accion = New-ScheduledTaskAction -Execute $venvPy -Argument "app.py" -WorkingDirectory $Raiz
$inicio = New-ScheduledTaskTrigger -AtStartup
$usuario = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest
$ajustes = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 999 `
    -RestartInterval (New-TimeSpan -Minutes 1) -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
Register-ScheduledTask -TaskName $Tarea -Action $accion -Trigger $inicio -Principal $usuario -Settings $ajustes `
    -Description "Panel web de seguimiento del inventario (puerto $puerto)" | Out-Null

# --- Arranque y comprobacion ------------------------------------------------
Paso "Arrancando el panel"
Start-ScheduledTask -TaskName $Tarea
$ok = $false
for ($i = 0; $i -lt 20 -and -not $ok; $i++) {
    Start-Sleep -Seconds 2
    try {
        $r = Invoke-WebRequest "http://localhost:$puerto/api/salud" -UseBasicParsing -TimeoutSec 30
        $ok = $r.StatusCode -eq 200
    } catch {
        if ($_.Exception.Response -and [int]$_.Exception.Response.StatusCode -eq 503) {
            Write-Warning "El panel arranca pero no conecta con Oracle. Revisa config.ini y logs\panel.log."
            break
        }
    }
}
if ($ok) {
    Write-Host "`nPanel instalado y funcionando:" -ForegroundColor Green
    Write-Host "  http://$($env:COMPUTERNAME):$puerto"
} else {
    Write-Warning "El panel no ha respondido correctamente. Revisa $Raiz\logs\panel.log"
}
