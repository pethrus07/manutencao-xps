# Sincronizar as duas contas do Claude Code (e os dois VS Code)
# -----------------------------------------------------------------------------
# Desde 26/11/2026 a maquina roda dois VS Code, cada um com o Claude Code numa
# conta: a principal (~\.claude, dados em %APPDATA%\Code) e a conta 2
# (~\.claude-conta2, dados em ~\.vscode-conta2-data, aberta por vscode-conta2.cmd).
#
# O que e PASTA ja e compartilhado por junction e nao diverge. Este script cuida
# do resto:
#   1. arquivos soltos que sao COPIA nas duas contas (settings.json do Claude;
#      settings.json, keybindings.json, mcp.json e snippets do VS Code):
#      o mais novo vence, com copia de seguranca do que foi substituido;
#   2. junctions que deveriam existir (skills, hooks, memory e o pool de cada
#      pasta de ~\Projetos, nas DUAS contas): cria as que faltam, nunca troca
#      pasta real por junction (isso e trabalho do sincronizar-pools-claude.ps1
#      e do unificar-pool-conta2.ps1, que consolidam antes);
#   3. so CONFERE, sem mexer: os servidores MCP de usuario dentro do .claude.json
#      de cada conta (o Claude reescreve esse arquivo o tempo todo), o historico
#      de ~ e o file-history, e se o hook dos canais esta ligado.
#
# Uso:
#   pwsh -File sincronizar-contas-claude.ps1            # CONFERE: nao muda nada; sai 1 se houver diferenca
#   pwsh -File sincronizar-contas-claude.ps1 -Aplicar   # corrige o que da para corrigir
#   ... -Quieto                                         # so fala se houver diferenca ou mudanca
# Nunca imprime conteudo de credencial nem valor de variavel de servidor MCP.

# -Casa e -DadosVsCode1 existem so para o teste em pasta de ensaio (testar-sincronizar-contas.ps1).
param([switch]$Aplicar, [switch]$Quieto, [string]$Casa = $env:USERPROFILE, [string]$DadosVsCode1 = (Join-Path $env:APPDATA 'Code\User'))

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$C1       = Join-Path $Casa '.claude'
$C2       = Join-Path $Casa '.claude-conta2'
$V1       = $DadosVsCode1
$V2       = Join-Path $Casa '.vscode-conta2-data\User'
$Canonico = Join-Path $C1 'projects\C--Users-olive'
$Copias   = Join-Path $Casa '.claude-sincronia\copias'
$Registro = Join-Path $Casa '.claude-sincronia\registro.log'

$script:diferencas = 0
$script:mudancas   = 0
$linhas = [System.Collections.Generic.List[string]]::new()
function Diz([string]$estado, [string]$texto) { $linhas.Add(('{0,-10} {1}' -f $estado, $texto)) }
function Hash([string]$p) { (Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash }
function EhJunction([string]$p) { $i = Get-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue; [bool]($i -and $i.LinkType -eq 'Junction') }
function AlvoDe([string]$p) { $i = Get-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue; if ($i -and $i.LinkType) { [string]$i.Target } else { $null } }
function MesmoCaminho([string]$a, [string]$b) { $a -and $b -and ($a.TrimEnd('\') -ieq $b.TrimEnd('\')) }

if (-not (Test-Path $C2)) { 'A conta 2 nao existe nesta maquina (~\.claude-conta2): nada a sincronizar.'; exit 0 }

# ---------------------------------------------------------------- 1. arquivos soltos (copia: o mais novo vence)
function Sincroniza-Arquivo([string]$nome, [string]$a, [string]$b, [switch]$JsonEstrito) {
    $ea = Test-Path -LiteralPath $a; $eb = Test-Path -LiteralPath $b
    if (-not $ea -and -not $eb) { Diz 'ok' "$nome`: nao existe em nenhuma das duas"; return }
    if ($ea -and $eb -and (Hash $a) -eq (Hash $b)) { Diz 'ok' "$nome`: igual nas duas"; return }
    $script:diferencas++
    if ($ea -and $eb) {
        $ia = Get-Item -LiteralPath $a; $ib = Get-Item -LiteralPath $b
        if ($ia.LastWriteTimeUtc -ge $ib.LastWriteTimeUtc) { $de = $a; $para = $b; $quem = 'principal' } else { $de = $b; $para = $a; $quem = 'conta 2' }
        $motivo = "diferente; o mais novo e o da $quem ($((Get-Item -LiteralPath $de).LastWriteTime.ToString('dd/MM HH:mm')))"
    } elseif ($ea) { $de = $a; $para = $b; $motivo = 'so existe na principal' }
    else           { $de = $b; $para = $a; $motivo = 'so existe na conta 2' }
    if (-not $Aplicar) { Diz 'DIFERENTE' "$nome`: $motivo"; return }
    if ((Get-Item -LiteralPath $de).Length -eq 0) { Diz 'RECUSADO' "$nome`: o arquivo mais novo esta vazio; nada copiado"; return }
    if ($JsonEstrito) {
        try { $null = Get-Content -LiteralPath $de -Raw | ConvertFrom-Json } catch { Diz 'RECUSADO' "$nome`: o arquivo mais novo nao e JSON valido; nada copiado"; return }
    }
    if (Test-Path -LiteralPath $para) {
        $null = New-Item -ItemType Directory -Force -Path $Copias
        $carimbo = Get-Date -Format 'yyyyMMdd-HHmmss'
        $lado = if ($para.StartsWith($C2, 'OrdinalIgnoreCase') -or $para.StartsWith($V2, 'OrdinalIgnoreCase')) { 'conta2' } else { 'principal' }
        Copy-Item -LiteralPath $para -Destination (Join-Path $Copias "$carimbo-$lado-$($nome -replace '[^\w.-]', '_')")
    } else { $null = New-Item -ItemType Directory -Force -Path (Split-Path $para) }
    Copy-Item -LiteralPath $de -Destination $para -Force
    $script:mudancas++
    Diz 'COPIADO' "$nome`: $motivo; copia de seguranca em ~\.claude-sincronia\copias"
}

Sincroniza-Arquivo 'Claude settings.json'      (Join-Path $C1 'settings.json')    (Join-Path $C2 'settings.json') -JsonEstrito
Sincroniza-Arquivo 'VS Code settings.json'     (Join-Path $V1 'settings.json')    (Join-Path $V2 'settings.json')
Sincroniza-Arquivo 'VS Code keybindings.json'  (Join-Path $V1 'keybindings.json') (Join-Path $V2 'keybindings.json')
Sincroniza-Arquivo 'VS Code mcp.json'          (Join-Path $V1 'mcp.json')         (Join-Path $V2 'mcp.json')
$sn = @(); foreach ($d in (Join-Path $V1 'snippets'), (Join-Path $V2 'snippets')) { if (Test-Path $d) { $sn += (Get-ChildItem -LiteralPath $d -File).Name } }
foreach ($f in ($sn | Sort-Object -Unique)) { Sincroniza-Arquivo "VS Code snippets\$f" (Join-Path $V1 "snippets\$f") (Join-Path $V2 "snippets\$f") }
if (-not $sn) { Diz 'ok' 'VS Code snippets: nenhum nas duas' }

# ---------------------------------------------------------------- 2. junctions que deveriam existir
function Garante-Junction([string]$nome, [string]$caminho, [string]$alvo) {
    if (-not (Test-Path -LiteralPath $alvo)) { Diz 'aviso' "$nome`: o alvo nao existe ($alvo)"; return }
    if (EhJunction $caminho) {
        if (MesmoCaminho (AlvoDe $caminho) $alvo) { return $true }
        $script:diferencas++; Diz 'DIFERENTE' "$nome`: junction aponta para outro lugar ($(AlvoDe $caminho))"; return
    }
    if (Test-Path -LiteralPath $caminho) { $script:diferencas++; Diz 'PASTA REAL' "$nome`: e pasta propria, nao junction (consolidar antes de trocar)"; return }
    $script:diferencas++
    if (-not $Aplicar) { Diz 'FALTA' "$nome`: junction nao existe"; return }
    $null = New-Item -ItemType Junction -Path $caminho -Target $alvo
    $script:mudancas++; Diz 'CRIADA' "$nome`: junction -> $alvo"
}

foreach ($p in 'skills', 'hooks') { if (Garante-Junction "conta 2\$p" (Join-Path $C2 $p) (Join-Path $C1 $p)) { Diz 'ok' "conta 2\$p`: junction para a principal" } }

# pool de ~ na conta 2: ou a pasta inteira e junction, ou pelo menos a memory dela e
$pool2 = Join-Path $C2 'projects\C--Users-olive'
if (EhJunction $pool2) {
    if (MesmoCaminho (AlvoDe $pool2) $Canonico) { Diz 'ok' 'historico de ~: o mesmo pool nas duas contas' } else { $script:diferencas++; Diz 'DIFERENTE' "historico de ~: junction aponta para $(AlvoDe $pool2)" }
} else {
    $n1 = @(Get-ChildItem -LiteralPath $Canonico -Filter *.jsonl -File).Count
    $n2 = if (Test-Path $pool2) { @(Get-ChildItem -LiteralPath $pool2 -Filter *.jsonl -File).Count } else { 0 }
    $script:diferencas++
    Diz 'SEPARADO' "historico de ~: $n1 conversas na principal, $n2 na conta 2. Rodar unificar-pool-conta2.ps1 com o VS Code da conta 2 fechado"
    if (Garante-Junction 'conta 2\memory' (Join-Path $pool2 'memory') (Join-Path $Canonico 'memory')) { Diz 'ok' 'memoria: a mesma pasta nas duas contas' }
}
$fh2 = Join-Path $C2 'file-history'
if (EhJunction $fh2) { Diz 'ok' 'historico de edicao (file-history): o mesmo nas duas contas' }
elseif (Test-Path $fh2) { $script:diferencas++; Diz 'SEPARADO' 'historico de edicao (file-history): cada conta tem o seu. O unificar-pool-conta2.ps1 resolve junto' }

# pool de cada pasta de trabalho, nas duas contas
$pastas = @($Casa, (Join-Path $Casa 'Projetos'), (Join-Path $Casa 'Desktop'), (Join-Path $Casa 'Documents'), (Join-Path $Casa 'Downloads'))
$pastas += (Get-ChildItem -LiteralPath (Join-Path $Casa 'Projetos') -Directory | Where-Object { $_.Name -notmatch '^[._]' }).FullName
$fac = Join-Path $Casa 'Projetos\faculdade'
if (Test-Path $fac) { $pastas += (Get-ChildItem -LiteralPath $fac -Directory | Where-Object { $_.Name -notmatch '^[._]' }).FullName }
$okPools = 0
foreach ($pasta in $pastas) {
    $slug = $pasta -replace '[^A-Za-z0-9]', '-'
    foreach ($par in @(@('principal', (Join-Path $C1 'projects')), @('conta 2', (Join-Path $C2 'projects')))) {
        $conta, $raiz = $par
        $cam = Join-Path $raiz $slug
        if (MesmoCaminho $cam $Canonico) { $okPools++; continue }
        if ($conta -eq 'conta 2' -and (MesmoCaminho $cam $pool2)) { continue }   # tratado acima
        if (Garante-Junction "pool de $($pasta.Replace($Casa, '~')) na $conta" $cam $Canonico) { $okPools++ }
    }
}
Diz 'ok' "pools de projeto: $okPools ja apontam para o pool unico ($($pastas.Count) pastas x 2 contas)"

# ---------------------------------------------------------------- 3. so conferencia
function Mcp-Resumo([string]$arquivo) {
    if (-not (Test-Path -LiteralPath $arquivo)) { return @{} }
    $j = Get-Content -LiteralPath $arquivo -Raw | ConvertFrom-Json -AsHashtable
    $r = @{}
    if ($j.mcpServers) { foreach ($n in $j.mcpServers.Keys) { $r[$n] = [BitConverter]::ToString([System.Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes(($j.mcpServers[$n] | ConvertTo-Json -Depth 20 -Compress)))).Substring(0, 11) } }
    $r
}
try {
    $m1 = Mcp-Resumo (Join-Path $Casa '.claude.json'); $m2 = Mcp-Resumo (Join-Path $C2 '.claude.json')
    $nomes = @($m1.Keys) + @($m2.Keys) | Sort-Object -Unique
    $dif = @($nomes | Where-Object { $m1[$_] -ne $m2[$_] })
    if ($dif) { $script:diferencas++; Diz 'DIFERENTE' "servidores MCP de usuario: $($dif -join ', ') (so na principal: $(@($dif | Where-Object { -not $m2.ContainsKey($_) }) -join ', '); so na conta 2: $(@($dif | Where-Object { -not $m1.ContainsKey($_) }) -join ', ')). Ajustar pela propria conta com 'claude mcp add'" }
    else { Diz 'ok' "servidores MCP de usuario: iguais ($($nomes -join ', '))" }
} catch { Diz 'aviso' "servidores MCP de usuario: nao consegui ler ($($_.Exception.Message))" }

foreach ($par in @(@('principal', $C1), @('conta 2', $C2))) {
    $conta, $dir = $par
    try { $s = Get-Content -LiteralPath (Join-Path $dir 'settings.json') -Raw | ConvertFrom-Json }
    catch { $script:diferencas++; Diz 'QUEBRADO' "settings.json da $conta`: nao e JSON valido; consertar a mao (ha copia boa na outra conta ou em ~\.claude-sincronia\copias)"; continue }
    $ligado =[bool]($s.PSObject.Properties['hooks'] -and (($s.hooks | ConvertTo-Json -Depth 10) -match 'canais\.py'))
    if ($ligado) { Diz 'ok' "hook dos canais na $conta`: ligado" } else { Diz 'aviso' "hook dos canais na $conta`: NAO esta ligado no settings.json (quem cola o bloco e o Pedro)" }
}

# ---------------------------------------------------------------- saida
$modo = if ($Aplicar) { 'APLICAR' } else { 'CONFERIR (nada foi mudado)' }
$resumo = "$(Get-Date -Format 'dd/MM/yyyy HH:mm') · modo $modo · $($script:diferencas) diferenca(s) · $($script:mudancas) mudanca(s)"
if (-not $Quieto -or $script:diferencas -or $script:mudancas) {
    $resumo
    $linhas | Where-Object { -not $Quieto -or $_ -notmatch '^ok ' }
}
if ($Aplicar -and ($script:mudancas -or $script:diferencas)) {
    $null = New-Item -ItemType Directory -Force -Path (Split-Path $Registro)
    Add-Content -LiteralPath $Registro -Value $resumo
    $linhas | Where-Object { $_ -notmatch '^(ok|aviso) ' } | ForEach-Object { Add-Content -LiteralPath $Registro -Value "   $_" }
}
if ($script:diferencas -gt $script:mudancas) { exit 1 } else { exit 0 }
