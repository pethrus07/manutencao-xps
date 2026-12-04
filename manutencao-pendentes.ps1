# manutencao-pendentes.ps1 — pendências de 04/12/2026: relógio, fuso, Dell Hardware Support, o resto do
# winget, e reinício. Pede administrador sozinho (UAC): na 1ª tentativa, colado num PowerShell sem
# admin, tudo de sistema deu "Acesso negado" e só o winget rodou.
#   pwsh -File C:\Users\olive\Projetos\manutencao-xps\manutencao-pendentes.ps1            # roda e reinicia
#   pwsh -File C:\Users\olive\Projetos\manutencao-xps\manutencao-pendentes.ps1 -SemReiniciar
param([switch]$SemReiniciar)
$id = [Security.Principal.WindowsIdentity]::GetCurrent()
if (-not (New-Object Security.Principal.WindowsPrincipal($id)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
  $extra = if ($SemReiniciar) { ' -SemReiniciar' } else { '' }
  Start-Process pwsh -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -NoExit -File `"$PSCommandPath`"$extra"
  'Abri uma janela de administrador (aceite o UAC). Ela faz tudo e mostra o resultado.'; exit
}
$log = "$PSScriptRoot\log-manutencao-$(Get-Date -Format 'yyyy-MM-dd-HHmm').txt"
Start-Transcript -Path $log | Out-Null
function Passo($t) { Write-Host "`n== $t" -ForegroundColor Cyan }

Passo '1. Relógio: religando a sincronização de hora'
Set-Service -Name w32time -StartupType Automatic
Start-Service -Name w32time
w32tm /config /manualpeerlist:"a.ntp.br b.ntp.br pool.ntp.org" /syncfromflags:manual /reliable:no /update
Restart-Service -Name w32time
w32tm /resync /force

Passo '2. Fuso horário automático (manual: só liga quando precisa)'
Set-Service -Name tzautoupdate -StartupType Manual

Passo '3. Dell Hardware Support para manual'
Get-Service -DisplayName 'Dell Hardware Support' -ErrorAction SilentlyContinue | Set-Service -StartupType Manual
Get-Service -DisplayName 'Dell Hardware Support' -ErrorAction SilentlyContinue | Stop-Service -Force -ErrorAction SilentlyContinue

Passo '4. Programas que faltaram atualizar (winget)'
winget upgrade --all --accept-source-agreements --accept-package-agreements --disable-interactivity

Passo 'Conferência'
"w32time:      " + ((Get-Service w32time | % { "$($_.Status) / $($_.StartType)" }))
"tzautoupdate: " + ((Get-Service tzautoupdate | % { "$($_.Status) / $($_.StartType)" }))
"Dell HW:      " + ((Get-Service -DisplayName 'Dell Hardware Support' -ErrorAction SilentlyContinue | % { "$($_.Status) / $($_.StartType)" }))
w32tm /query /status | Select-Object -First 6
try { $h = (Invoke-WebRequest -UseBasicParsing -Method Head https://www.google.com -TimeoutSec 5).Headers.Date; 'Relógio vs internet: {0:N1} s' -f ((Get-Date) - [DateTime]::Parse($h)).TotalSeconds } catch { 'Relógio: não deu para medir' }
"Log em $log"
Stop-Transcript | Out-Null

if (-not $SemReiniciar) {
  Write-Host "`nReiniciando em 60 segundos. Para cancelar: shutdown /a" -ForegroundColor Yellow
  shutdown /r /t 60 /c "Manutenção do XPS concluída. Reiniciando em 60 segundos."
}
