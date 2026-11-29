# dell-servicos-manual.ps1 — passa os agentes da Dell para "manual" e os para (pedido do Pedro, 29/11/2026).
# Eram 10 processos e ~1,35 GB rodando sempre. Os apps continuam instalados: abrir o TechHub ou o
# SupportAssist liga o serviço de novo na hora. O modo térmico fica gravado na BIOS e continua valendo.
#   pwsh -File dell-servicos-manual.ps1             # aplica (pede UAC)
#   pwsh -File dell-servicos-manual.ps1 -Desfazer   # volta tudo para automático
param([switch]$Desfazer)
$id = [Security.Principal.WindowsIdentity]::GetCurrent()
if (-not (New-Object Security.Principal.WindowsPrincipal($id)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
  $extra = if ($Desfazer) { ' -Desfazer' } else { '' }
  Start-Process pwsh -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -NoExit -File `"$PSCommandPath`"$extra"; exit
}
$servicos = 'Dell Digital Delivery Services', 'Dell SupportAssist Remediation', 'Dell TechHub', 'Dell Client Management Service'
foreach ($nome in $servicos) {
  $s = Get-Service -DisplayName $nome -ErrorAction SilentlyContinue
  if (-not $s) { "não existe: $nome"; continue }
  if ($Desfazer) { Set-Service -Name $s.Name -StartupType Automatic; Start-Service -Name $s.Name -ErrorAction SilentlyContinue; "automático de novo: $nome"; continue }
  Set-Service -Name $s.Name -StartupType Manual
  Stop-Service -Name $s.Name -Force -ErrorAction SilentlyContinue
  "manual e parado: $nome ($((Get-Service -Name $s.Name).Status))"
}
if (-not $Desfazer) {
  Get-Process | ? { $_.ProcessName -match '^Dell\.|SupportAssist' } | % { Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue }
  $resto = Get-Process | ? { $_.ProcessName -match '^Dell\.|SupportAssist' }
  "processos da Dell ainda rodando: $($resto.Count)"
}
