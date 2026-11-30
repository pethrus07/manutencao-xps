# Junta o pool de sessões da conta2 ao pool único da conta principal e troca a pasta da conta2 por junction.
# Depois disso, as duas contas usam o mesmo histórico, a mesma memória e o mesmo file-history.
# Só roda com as sessões da conta2 paradas (idle); recusa se alguma estiver respondendo.
param([switch]$WhatIf)
$c2   = 'C:\Users\olive\.claude-conta2'
$pool = 'C:\Users\olive\.claude\projects\C--Users-olive'
$fh   = 'C:\Users\olive\.claude\file-history'
$c2pool = "$c2\projects\C--Users-olive"

$ocupadas = Get-ChildItem "$c2\sessions\*.json" -ErrorAction SilentlyContinue | ForEach-Object { Get-Content $_ -Raw | ConvertFrom-Json } |
  Where-Object { $_.status -ne 'idle' -and $_.cwd -eq 'C:\Users\olive' -and (Get-Process -Id $_.pid -ErrorAction SilentlyContinue) }
if ($ocupadas) { "Sessões da conta2 ainda respondendo: $($ocupadas.sessionId -join ', '). Tente de novo quando pararem."; exit 1 }

$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
foreach ($par in @(@($c2pool, $pool), @("$c2\file-history", $fh))) {
  $de, $para = $par
  if (!(Test-Path $de) -or ((Get-Item $de).Attributes -match 'ReparsePoint')) { "já é junction (ou não existe): $de"; continue }
  if ($WhatIf) { robocopy $de $para /E /XO /XJ /L /NJH /NDL /NP | Select-Object -Last 12; continue }
  robocopy $de $para /E /XO /XJ /NJH /NDL /NP | Select-Object -Last 12
  if ($LASTEXITCODE -ge 8) { "robocopy falhou em $de (código $LASTEXITCODE); nada foi trocado."; exit 1 }
  Move-Item $de "$c2\_backup-$stamp-$(Split-Path $de -Leaf)"
  New-Item -ItemType Junction -Path $de -Target $para | Out-Null
  "trocado por junction: $de -> $para"
}
