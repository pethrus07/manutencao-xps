# Sincroniza TUDO entre as duas contas do Claude Code, num comando só.
#
#   sincronizar-tudo.ps1 -De principal   # antes de ir para a conta 2 (feche o VS Code da conta 2)
#   sincronizar-tudo.ps1 -De conta2      # antes de voltar para a principal (feche o VS Code principal)
#   sincronizar-tudo.ps1                 # só confere, não muda nada
#
# O que já é sempre igual (junction): memória, skills, hooks, histórico de conversas (todas as pastas,
# inclusive a de ~ desde 06/12/2026) e file-history. Este comando cuida do resto:
#   1. settings do Claude e do VS Code, mcp.json  -> sincronizar-contas-claude.ps1 -Aplicar
#   2. histórico de ~ e file-history              -> unificar-pool-conta2.ps1 (se alguma voltou a ser pasta)
#   3. grupos/arquivadas/ocultas das sessões        -> sincronizar-sessoes-vscode.py (só com o destino fechado)
# Login, conectores do claude.ai e plugins são de cada conta e não sincronizam por arquivo.
param([ValidateSet('principal', 'conta2')][string]$De)
$aqui = $PSScriptRoot
$aplicar = [bool]$De

"== 1. configurações"
if ($aplicar) { & "$aqui\sincronizar-contas-claude.ps1" -Aplicar | Select-String 'diferenca|mudanca|SEPARADO|ERRO' }
else { & "$aqui\sincronizar-contas-claude.ps1" | Select-String 'diferenca|SEPARADO|ERRO' }

"== 2. histórico de conversas"
$c2pool = "$HOME\.claude-conta2\projects\C--Users-olive"
if ((Get-Item $c2pool -ErrorAction SilentlyContinue).Attributes -match 'ReparsePoint') { "ok: o mesmo histórico nas duas contas (junction)" }
elseif ($aplicar) { & "$aqui\unificar-pool-conta2.ps1" }
else { "SEPARADO: rode com -De para unificar" }

"== 3. organização das sessões (grupos)"
if (-not $aplicar) { python "$aqui\sincronizar-sessoes-vscode.py" principal; return }
$para = if ($De -eq 'principal') { 'conta2' } else { 'principal' }
$marca = if ($para -eq 'conta2') { '*vscode-conta2-data*' } else { $null }
$aberto = Get-CimInstance Win32_Process -Filter "Name='Code.exe'" | Where-Object {
    if ($marca) { $_.CommandLine -like $marca } else { $_.CommandLine -notlike '*vscode-conta2-data*' } }
if ($aberto) { "PULADO: feche o VS Code da $para e rode de novo (ele regravaria os grupos ao sair)." }
else { python "$aqui\sincronizar-sessoes-vscode.py" $De --aplicar }
