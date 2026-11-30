# Teste do sincronizar-contas-claude.ps1 numa pasta de ensaio (nao toca na configuracao real).
# Monta duas "contas" falsas com defeitos conhecidos e confere que o script faz o que promete.
# Uso: pwsh -File testar-sincronizar-contas.ps1      (sai 0 se tudo passou)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$alvo = Join-Path $PSScriptRoot 'sincronizar-contas-claude.ps1'
$casa = Join-Path ([IO.Path]::GetTempPath()) ("ensaio-contas-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
$c1 = "$casa\.claude"; $c2 = "$casa\.claude-conta2"; $v1 = "$casa\vscode1\User"; $v2 = "$casa\.vscode-conta2-data\User"
$falhas = 0
function Confere([string]$o_que, [bool]$ok) { if ($ok) { "  passou  $o_que" } else { $script:falhas++; "  FALHOU  $o_que" } }
function Escreve([string]$p, [string]$texto, [int]$minutosAtras) { $null = New-Item -ItemType Directory -Force (Split-Path $p); Set-Content -LiteralPath $p -Value $texto -NoNewline; (Get-Item $p).LastWriteTime = (Get-Date).AddMinutes(-$minutosAtras) }
try {
    foreach ($d in "$c1\projects\C--Users-olive\memory", "$c1\skills", "$c1\hooks", "$c2\projects\C--Users-olive", "$casa\Projetos\projeto-novo", "$casa\Projetos\_apoio", $v1, $v2) { $null = New-Item -ItemType Directory -Force $d }
    New-Item -ItemType Junction -Path "$c2\skills" -Target "$c1\skills" | Out-Null
    New-Item -ItemType Junction -Path "$c2\hooks" -Target "$c1\hooks" | Out-Null
    # defeitos plantados
    Escreve "$c1\settings.json" '{"theme":"dark","velho":true}' 60          # Claude: conta 2 mais nova -> deve vencer
    Escreve "$c2\settings.json" '{"theme":"dark","novo":true}' 5
    Escreve "$v1\settings.json" '{"a":1} // principal mais nova' 5         # VS Code: principal mais nova -> deve vencer
    Escreve "$v2\settings.json" '{"a":0}' 60
    Escreve "$v1\keybindings.json" '[]' 30                                  # so existe na principal -> deve aparecer na conta 2
    Escreve "$v1\mcp.json" '{"servers":{}}' 60                              # o mais novo esta VAZIO -> deve recusar
    Escreve "$v2\mcp.json" '' 5

    "== 1. modo conferir nao muda nada"
    $antes = (Get-ChildItem $casa -Recurse -File | ForEach-Object { $_.FullName + (Get-FileHash $_.FullName).Hash }) -join '|'
    $saida = pwsh -NoProfile -File $alvo -Casa $casa -DadosVsCode1 $v1; $cod = $LASTEXITCODE
    $depois = (Get-ChildItem $casa -Recurse -File | ForEach-Object { $_.FullName + (Get-FileHash $_.FullName).Hash }) -join '|'
    Confere 'nenhum arquivo mudou' ($antes -eq $depois)
    Confere 'saiu com 1 (ha diferenca)' ($cod -eq 1)
    Confere 'acusou o settings do Claude' ([bool]($saida -match 'DIFERENTE\s+Claude settings.json'))
    Confere 'acusou a junction de memory que falta' ([bool]($saida -match 'FALTA\s+conta 2\\memory'))
    Confere 'nao criou a pasta de copias' (-not (Test-Path "$casa\.claude-sincronia"))

    "== 2. modo aplicar"
    $saida = pwsh -NoProfile -File $alvo -Aplicar -Casa $casa -DadosVsCode1 $v1; $cod = $LASTEXITCODE
    Confere 'Claude settings: a conta 2, mais nova, venceu' ((Get-Content "$c1\settings.json" -Raw) -eq '{"theme":"dark","novo":true}')
    Confere 'VS Code settings: a principal, mais nova, venceu' ((Get-Content "$v2\settings.json" -Raw) -eq '{"a":1} // principal mais nova')
    Confere 'keybindings apareceu na conta 2' ((Test-Path "$v2\keybindings.json") -and (Get-Content "$v2\keybindings.json" -Raw) -eq '[]')
    Confere 'mcp.json vazio foi RECUSADO e o bom ficou intacto' (((Get-Content "$v1\mcp.json" -Raw) -eq '{"servers":{}}') -and [bool]($saida -match 'RECUSADO\s+VS Code mcp.json'))
    $copias = @(Get-ChildItem "$casa\.claude-sincronia\copias" -File -ErrorAction SilentlyContinue)
    Confere 'guardou copia de seguranca dos dois substituidos' ($copias.Count -eq 2)
    Confere 'a copia do Claude tem o conteudo antigo' ([bool]($copias | Where-Object { (Get-Content $_.FullName -Raw) -eq '{"theme":"dark","velho":true}' }))
    Confere 'memory da conta 2 virou junction para a principal' ((Get-Item "$c2\projects\C--Users-olive\memory" -Force).LinkType -eq 'Junction')
    $slug = ("$casa\Projetos\projeto-novo") -replace '[^A-Za-z0-9]', '-'
    Confere 'projeto novo ganhou pool nas duas contas' (((Get-Item "$c1\projects\$slug" -Force -ErrorAction SilentlyContinue).LinkType -eq 'Junction') -and ((Get-Item "$c2\projects\$slug" -Force -ErrorAction SilentlyContinue).LinkType -eq 'Junction'))
    $slugApoio = ("$casa\Projetos\_apoio") -replace '[^A-Za-z0-9]', '-'
    Confere 'pasta de apoio (_apoio) foi ignorada' (-not (Test-Path "$c1\projects\$slugApoio"))
    Confere 'pool real da conta 2 NAO foi trocado por junction' ((Get-Item "$c2\projects\C--Users-olive" -Force).LinkType -ne 'Junction')
    Confere 'escreveu o registro' (Test-Path "$casa\.claude-sincronia\registro.log")

    "== 3. rodar de novo nao muda mais nada (so sobra o que ele nao conserta)"
    $antes = (Get-ChildItem $casa -Recurse -File -Exclude registro.log | ForEach-Object { $_.FullName + (Get-FileHash $_.FullName).Hash }) -join '|'
    $saida = pwsh -NoProfile -File $alvo -Aplicar -Casa $casa -DadosVsCode1 $v1
    $depois = (Get-ChildItem $casa -Recurse -File -Exclude registro.log | ForEach-Object { $_.FullName + (Get-FileHash $_.FullName).Hash }) -join '|'
    Confere 'segunda rodada nao copiou nada' (($antes -eq $depois) -and -not ($saida -match '^COPIADO|^CRIADA'))

    "== 4. JSON invalido mais novo no settings do Claude e recusado"
    Escreve "$c2\settings.json" '{"quebrado": ' 0
    $saida = pwsh -NoProfile -File $alvo -Aplicar -Casa $casa -DadosVsCode1 $v1
    Confere 'recusou e manteve o bom na principal' (((Get-Content "$c1\settings.json" -Raw) -eq '{"theme":"dark","novo":true}') -and [bool]($saida -match 'RECUSADO\s+Claude settings.json'))
} finally {
    # junction se remove sem seguir o alvo; depois apaga a pasta de ensaio
    Get-ChildItem $casa -Recurse -Force -Directory -ErrorAction SilentlyContinue | Where-Object { $_.LinkType -eq 'Junction' } | ForEach-Object { [IO.Directory]::Delete($_.FullName) }
    Remove-Item $casa -Recurse -Force -ErrorAction SilentlyContinue
}
if ($falhas) { "$falhas checagem(ns) FALHARAM"; exit 1 } else { 'todas as checagens passaram'; exit 0 }
