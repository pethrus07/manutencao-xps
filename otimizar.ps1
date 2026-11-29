# otimizar.ps1 — mede e limpa o XPS sem apagar nada que seja seu. Feito em 29/11/2026.
#
#   pwsh -File otimizar.ps1            # só MEDE: memória, disco, boot, inicialização, caches (não mexe em nada)
#   pwsh -File otimizar.ps1 -Limpar    # limpa caches do usuário que se refazem sozinhos (sem admin)
#   pwsh -File otimizar.ps1 -Admin     # limpeza do Windows: Temp do sistema, Windows Update, DISM, TRIM (pede UAC)
#   pwsh -File otimizar.ps1 -Limpar -Lixeira   # também esvazia a Lixeira (sai de vez)
#
# O que NUNCA faz: apagar arquivo de projeto, download, foto, venv, modelo ou jogo; mexer na
# inicialização (isso é decisão do Pedro, caso a caso); limpar cache de app que está aberto
# (navegador e VS Code aberto ficam para a próxima). Relatório no fim: quanto liberou.
param([switch]$Limpar, [switch]$Admin, [switch]$Lixeira)
$ErrorActionPreference = 'SilentlyContinue'
$U = $env:USERPROFILE; $L = $env:LOCALAPPDATA; $R = $env:APPDATA
function GB($b) { '{0:N1} GB' -f ($b / 1GB) }
function Tamanho($p) {
  if (-not (Test-Path -LiteralPath $p)) { return 0L }
  $op = [IO.EnumerationOptions]::new(); $op.RecurseSubdirectories = $true; $op.IgnoreInaccessible = $true; $op.AttributesToSkip = [IO.FileAttributes]::ReparsePoint
  $t = 0L; foreach ($f in [IO.DirectoryInfo]::new($p).EnumerateFiles('*', $op)) { $t += $f.Length }; $t
}
function Livre { (Get-PSDrive C).Free }
function Aberto($nomes) { [bool](Get-Process -Name $nomes -ErrorAction SilentlyContinue) }
# esvazia o conteúdo de uma pasta (a pasta fica); arquivo em uso é pulado sem erro
function Esvaziar($p, [int]$diasMin = 0) {
  if (-not (Test-Path -LiteralPath $p)) { return }
  $lim = (Get-Date).AddDays(-$diasMin)
  Get-ChildItem -LiteralPath $p -Force | ? { $_.Name -ne 'claude' -and $_.LastWriteTime -lt $lim } | % { Remove-Item -LiteralPath $_.FullName -Recurse -Force -Confirm:$false -ErrorAction SilentlyContinue }
}

# ═══════════════════════ ADMIN: limpeza do Windows (auto-eleva) ═══════════════════════
if ($Admin) {
  $id = [Security.Principal.WindowsIdentity]::GetCurrent()
  if (-not (New-Object Security.Principal.WindowsPrincipal($id)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Start-Process pwsh -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -NoExit -File `"$PSCommandPath`" -Admin"
    'Abri uma janela de administrador (aceite o UAC). Ela mostra o resultado e fica aberta.'; exit
  }
  $antes = Livre
  Start-Transcript -Path "$PSScriptRoot\log-otimizar-admin-$(Get-Date -Format 'yyyy-MM-dd-HHmm').txt" | Out-Null
  '== Temp do sistema (arquivos com mais de 2 dias)'; Esvaziar "$env:WINDIR\Temp" 2
  '== Cache de download do Windows Update'
  Stop-Service wuauserv, bits -Force; Esvaziar "$env:WINDIR\SoftwareDistribution\Download"; Start-Service bits, wuauserv
  '== Cache de Otimização de Entrega'; Delete-DeliveryOptimizationCache -Force
  '== Relatórios de erro e dumps de memória'; Esvaziar "$env:ProgramData\Microsoft\Windows\WER\ReportArchive"; Esvaziar "$env:ProgramData\Microsoft\Windows\WER\ReportQueue"; Remove-Item "$env:WINDIR\MEMORY.DMP" -Force; Esvaziar "$env:WINDIR\Minidump"
  '== Componentes antigos do Windows (DISM, alguns minutos)'; dism.exe /Online /Cleanup-Image /StartComponentCleanup /Quiet
  '== TRIM do SSD'; Optimize-Volume -DriveLetter C -ReTrim
  '== Bateria crítica: desligar (a hibernação está desligada desde 19/11/2026)'
  powercfg /setdcvalueindex SCHEME_CURRENT SUB_BATTERY BATACTIONCRIT 3; powercfg /setacvalueindex SCHEME_CURRENT SUB_BATTERY BATACTIONCRIT 3; powercfg /setactive SCHEME_CURRENT
  ''; "Liberado (admin): $(GB ((Livre) - $antes)) · livre agora: $(GB (Livre))"
  Stop-Transcript | Out-Null; exit
}

# ═══════════════════════ LIMPAR: caches do usuário (sem admin) ═══════════════════════
if ($Limpar) {
  $antes = Livre; $feito = @(); $pulado = @()
  Esvaziar $env:TEMP 2; $feito += 'Temp do usuário (mais de 2 dias; a pasta do Claude fica)'
  foreach ($p in "$L\CrashDumps", "$L\D3DSCache", "$L\NVIDIA\DXCache", "$L\NVIDIA\GLCache", "$L\Microsoft\Windows\WER\ReportArchive", "$L\Microsoft\Windows\INetCache") { Esvaziar $p }
  $feito += 'dumps de travamento, cache de shaders (DirectX/NVIDIA), relatórios de erro, cache da internet do Windows'
  if (Get-Command npm -ErrorAction SilentlyContinue) { npm cache clean --force 2>$null | Out-Null; $feito += 'cache do npm' }
  if (Get-Command uv -ErrorAction SilentlyContinue) { uv cache clean 2>$null | Out-Null; $feito += 'cache do uv' }
  if (Get-Command pip -ErrorAction SilentlyContinue) { pip cache purge 2>$null | Out-Null; $feito += 'cache do pip' }
  Esvaziar "$L\pip\cache"
  # caches de app só com o app fechado (aberto, o app segura os arquivos e refaz na hora)
  $apps = @(
    @{ n = 'VS Code'; proc = 'Code'; pastas = "$R\Code\Cache", "$R\Code\CachedData", "$R\Code\GPUCache", "$R\Code\Code Cache", "$R\Code\logs" },
    @{ n = 'Opera GX'; proc = 'opera'; pastas = "$L\Opera Software\Opera GX Stable\Cache", "$R\Opera Software\Opera GX Stable\Default\GPUCache", "$R\Opera Software\Opera GX Stable\Default\Code Cache" },
    @{ n = 'Edge'; proc = 'msedge'; pastas = "$L\Microsoft\Edge\User Data\Default\Cache", "$L\Microsoft\Edge\User Data\Default\Code Cache" },
    @{ n = 'Chrome'; proc = 'chrome'; pastas = "$L\Google\Chrome\User Data\Default\Cache", "$L\Google\Chrome\User Data\Default\Code Cache" }
  )
  foreach ($a in $apps) { if (Aberto $a.proc) { $pulado += "$($a.n) (está aberto)" } else { $a.pastas | % { Esvaziar $_ }; $feito += "cache do $($a.n)" } }
  # Docker: só o que nenhum container usa (imagens soltas e cache de build), e só se estiver rodando
  if ((Get-Command docker -ErrorAction SilentlyContinue) -and (docker info 2>$null)) { docker image prune -f 2>$null | Out-Null; docker builder prune -f 2>$null | Out-Null; $feito += 'Docker: imagens soltas e cache de build' } else { $pulado += 'Docker (desligado)' }
  ipconfig /flushdns | Out-Null; $feito += 'cache de DNS'
  if ($Lixeira) { Clear-RecycleBin -Force -Confirm:$false; $feito += 'Lixeira (de vez)' }
  'Limpou:'; $feito | % { "  · $_" }
  if ($pulado) { 'Pulou:'; $pulado | % { "  · $_" } }
  ''; "Liberado: $(GB ((Livre) - $antes)) · livre agora: $(GB (Livre))"
  exit
}

# ═══════════════════════ MEDIR (padrão): só leitura ═══════════════════════
$os = Get-CimInstance Win32_OperatingSystem
'== Memória'
'  {0:N1} GB livres de {1:N1} GB · ligado há {2}' -f ($os.FreePhysicalMemory / 1MB), ($os.TotalVisibleMemorySize / 1MB), ((Get-Date) - $os.LastBootUpTime).ToString("d'd 'h'h 'm'm'")
Get-Process | Group-Object ProcessName | % { [pscustomobject]@{ n = $_.Name; mb = ($_.Group | Measure WorkingSet64 -Sum).Sum / 1MB; q = $_.Count } } | Sort mb -Desc | select -First 8 | % { '  {0,-28} {1,6:N0} MB ({2})' -f $_.n, $_.mb, $_.q }
'== Disco C:'
'  {0} livres de {1}' -f (GB (Livre)), (GB ((Get-PSDrive C).Used + (Livre)))
$sid = $id = ([Security.Principal.WindowsIdentity]::GetCurrent()).User.Value
'== O que dá para limpar'
$itens = [ordered]@{
  'Temp do usuário' = Tamanho $env:TEMP; 'Lixeira' = Tamanho "C:\`$Recycle.Bin\$sid"; 'cache do npm' = Tamanho "$L\npm-cache"; 'cache do uv' = Tamanho "$L\uv\cache"
  'cache do pip' = Tamanho "$L\pip\cache"; 'shaders (DirectX/NVIDIA)' = (Tamanho "$L\D3DSCache") + (Tamanho "$L\NVIDIA\DXCache"); 'dumps de travamento' = Tamanho "$L\CrashDumps"
  'cache do VS Code' = (Tamanho "$R\Code\Cache") + (Tamanho "$R\Code\CachedData") + (Tamanho "$R\Code\logs"); 'cache do Opera GX' = Tamanho "$L\Opera Software\Opera GX Stable\Cache"
  'Windows Update (admin)' = Tamanho "$env:WINDIR\SoftwareDistribution\Download"; 'Temp do sistema (admin)' = Tamanho "$env:WINDIR\Temp"
}
$itens.GetEnumerator() | ? { $_.Value -gt 50MB } | Sort Value -Desc | % { '  {0,-28} {1}' -f $_.Key, (GB $_.Value) }
'== Boot (do kernel até a tela de login, últimos 5)'
Get-WinEvent -FilterHashtable @{ LogName = 'System'; Id = 12; ProviderName = 'Microsoft-Windows-Kernel-General' } -MaxEvents 5 | % {
  $lg = Get-WinEvent -FilterHashtable @{ LogName = 'System'; Id = 7001; StartTime = $_.TimeCreated; EndTime = $_.TimeCreated.AddMinutes(30) } -MaxEvents 1 -Oldest
  '  {0}  {1}' -f $_.TimeCreated.ToString('dd/MM HH:mm'), $(if ($lg) { '{0:N0} s' -f ($lg.TimeCreated - $_.TimeCreated).TotalSeconds } else { '-' })
}
'  quedas inesperadas (Kernel-Power 41) em 30 dias: ' + (Get-WinEvent -FilterHashtable @{ LogName = 'System'; Id = 41; StartTime = (Get-Date).AddDays(-30) } | Measure).Count
'== Inicialização ligada'
$off = @{}; $k = Get-Item 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run'; if ($k) { $k.GetValueNames() | % { $off[$_] = ($k.GetValue($_)[0] % 2 -ne 0) } }
foreach ($rk in 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run') { $p = Get-Item $rk; if ($p) { $p.GetValueNames() | ? { -not $off[$_] } | % { "  $_" } } }
''; 'Para limpar: -Limpar (caches do usuário) · -Admin (Windows) · -Lixeira junto com -Limpar esvazia a Lixeira.'
