<#
.SYNOPSIS
  Detiene y elimina el servicio del Panel de Inventario (tarea programada y regla de firewall).
  No borra la carpeta del panel ni config.ini.

  Ejecutar en PowerShell como Administrador:
      powershell -ExecutionPolicy Bypass -File deploy\desinstalar.ps1
#>
$ErrorActionPreference = "Stop"
$Tarea = "PanelInventario"

if (Get-ScheduledTask -TaskName $Tarea -ErrorAction SilentlyContinue) {
    Stop-ScheduledTask -TaskName $Tarea -ErrorAction SilentlyContinue
    Unregister-ScheduledTask -TaskName $Tarea -Confirm:$false
    Write-Host "Tarea '$Tarea' eliminada."
} else {
    Write-Host "La tarea '$Tarea' no existe."
}
Get-NetFirewallRule -DisplayName "Panel de Inventario" -ErrorAction SilentlyContinue | Remove-NetFirewallRule
Write-Host "Regla de firewall eliminada (si existia)."
