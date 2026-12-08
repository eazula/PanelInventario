<#
.SYNOPSIS
  Descarga las dependencias en la carpeta "wheels" para instalar el panel en un
  servidor SIN acceso a internet.

  Ejecutar en un equipo con internet y la MISMA version de Python (y 64 bits) que el servidor:
      powershell -ExecutionPolicy Bypass -File deploy\descargar_paquetes.ps1
  Despues copia la carpeta completa del panel (incluida "wheels") al servidor y ejecuta instalar.ps1.
#>
$ErrorActionPreference = "Stop"
$Raiz = Split-Path -Parent $PSScriptRoot
$wheels = Join-Path $Raiz "wheels"
New-Item -ItemType Directory -Force $wheels | Out-Null
python -m pip download -r (Join-Path $Raiz "requirements.txt") -d $wheels
if ($LASTEXITCODE -ne 0) { throw "Fallo la descarga." }
Write-Host "Paquetes descargados en $wheels" -ForegroundColor Green
