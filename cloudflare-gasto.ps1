# ⚠️ ESTE ARQUIVO PRECISA DE BOM (UTF-8 with BOM).
# O Agendador chama por powershell.exe (5.1), e o 5.1 lê arquivo SEM BOM como
# ANSI: todo acento vira byte solto. Em comentário isso só fica feio, mas num
# acento DENTRO DE STRING o parser perde o fechamento das aspas e o script nem
# começa — a tarefa devolve 0x1 e não escreve uma linha de log sequer, que foi
# exatamente o que aconteceu em 26/11/2026. Os outros .ps1 daqui também não têm
# BOM e passam porque só usam acento em comentário.
# cloudflare-gasto.ps1: roda a medição do gasto da Cloudflare e, SÓ quando há
# algo a olhar, mostra uma notificação do Windows.
#
# A regra de ouro aqui é não virar ruído: aviso que aparece todo dia é aviso
# que a pessoa aprende a fechar sem ler. Então o toast só nasce quando o
# cloudflare-gasto.mjs sai com código 1 — excedente projetado, ou alguma
# franquia passando de 50% até o fim do mês. Nos outros dias ele só escreve a
# linha do dia em saida/cloudflare-gasto.log, que fica de histórico.
#
# Uso pela tarefa agendada (sem piscar janela):
#   wscript.exe rodar-escondido.vbs powershell.exe -NoProfile -ExecutionPolicy Bypass -File cloudflare-gasto.ps1
# À mão, para ver o laudo inteiro:
#   node cloudflare-gasto.mjs
param([switch] $SempreAvisar)

$raiz = $PSScriptRoot
$saida = Join-Path $raiz 'saida'
if (-not (Test-Path $saida)) { New-Item -ItemType Directory -Path $saida | Out-Null }

# ⚠️ e o console do 5.1 também precisa ser dito que a saída do node é UTF-8;
# sem isto o "·" chega como "-+" e vai assim para o texto do aviso.
$anterior = [Console]::OutputEncoding
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
try { $texto = & node (Join-Path $raiz 'cloudflare-gasto.mjs') 2>&1 }
finally { [Console]::OutputEncoding = $anterior }
$codigo = $LASTEXITCODE

# a última linha útil é o resumo de uma linha que o .mjs imprime
$linhas = @($texto | Where-Object { $_ -and $_.ToString().Trim() })
$resumo = if ($linhas.Count) { $linhas[-1].ToString() } else { 'sem resposta da Cloudflare' }
$alerta = @($linhas | Where-Object { $_ -match '^ALERTA' })

$carimbo = Get-Date -Format 'yyyy-MM-dd HH:mm'
Add-Content -Encoding UTF8 -Path (Join-Path $saida 'cloudflare-gasto-execucoes.log') -Value "$carimbo  codigo=$codigo  $resumo"

# ⚠️ O lembrete.ps1 SÓ roda no Windows PowerShell 5.1 (powershell.exe): as
# classes de notificação são WinRT e o pwsh 7 não as carrega. Chamá-lo em
# processo daqui morre com "Unable to find type ToastNotificationManager" —
# e o pior é que o aviso falha calado, que é o oposto do que ele existe para
# fazer. Por isso vai sempre por powershell.exe, e o resultado é conferido.
$painel = 'https://dash.cloudflare.com/642a4a3988033760c46abb97c122e0dd/billing/subscriptions'
function Avisar([string] $titulo, [string] $corpo) {
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $raiz 'lembrete.ps1') `
    -Titulo $titulo -Texto $corpo -Link $painel 2>&1 | Out-String | Write-Verbose
  if ($LASTEXITCODE -ne 0) {
    Add-Content -Encoding UTF8 -Path (Join-Path $saida 'cloudflare-gasto-execucoes.log') `
      -Value "$carimbo  ⛔ O AVISO NAO SAIU (lembrete.ps1 codigo $LASTEXITCODE): $titulo - $corpo"
    return $false
  }
  return $true
}

if ($codigo -gt 1) {
  Avisar 'Cloudflare: não consegui medir' "A conferência do gasto falhou (código $codigo). Rode à mão: node cloudflare-gasto.mjs" | Out-Null
  exit $codigo
}

if ($codigo -eq 1 -or $SempreAvisar) {
  $corpo = if ($alerta.Count) { ($alerta -join ' · ') } else { $resumo }
  Avisar 'Cloudflare: olhe o gasto' $corpo | Out-Null
}

exit 0
