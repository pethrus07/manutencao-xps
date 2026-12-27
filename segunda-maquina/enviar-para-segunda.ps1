# enviar-para-segunda.ps1
# Leva um ou mais repositorios desta maquina para a segunda maquina, por SSH, sem passar pelo GitHub.
# A segunda maquina NAO guarda credencial do GitHub: o codigo chega la por "git push" daqui.
# So vai o que esta commitado. Arquivos ignorados pelo git (.env, node_modules, dados) NAO vao.
#
# Uso:
#   pwsh -File enviar-para-segunda.ps1 planos-2027 garimpo
#   pwsh -File enviar-para-segunda.ps1 -Todos          (os que ja existem la)
#   pwsh -File enviar-para-segunda.ps1 -Listar         (o que tem la e em que commit)
param(
    [Parameter(Position = 0, ValueFromRemainingArguments = $true)][string[]]$Repos,
    [switch]$Todos,
    [switch]$Listar,
    [string]$Maquina = 'segunda',
    [string]$Base = "$env:USERPROFILE\Projetos"
)
$ErrorActionPreference = 'Stop'

if ($Listar -or $Todos) {
    $la = ssh -o ConnectTimeout=20 $Maquina 'for d in ~/Projetos/*/; do [ -d "$d/.git" ] && printf "%s|%s|%s\n" "$(basename $d)" "$(git -C $d log -1 --format=%h\ %cd --date=format:%d/%m\ %H:%M 2>/dev/null)" "$(git -C $d status --porcelain 2>/dev/null | wc -l)"; done'
    if ($Listar) {
        if (-not $la) { 'nenhum repositorio na segunda maquina ainda'; return }
        $la | ForEach-Object { $p = $_ -split '\|'; '{0,-28} {1,-22} alterados la: {2}' -f $p[0], $p[1], $p[2] }
        return
    }
    $Repos = @($la | ForEach-Object { ($_ -split '\|')[0] })
}
if (-not $Repos) { 'diga quais repositorios enviar, ou use -Todos ou -Listar'; return }

foreach ($nome in $Repos) {
    $origem = Join-Path $Base $nome
    if (-not (Test-Path (Join-Path $origem '.git'))) { Write-Host "$nome : nao e um repositorio em $Base, pulei" -ForegroundColor Yellow; continue }
    $ramo = git -C $origem rev-parse --abbrev-ref HEAD
    $sujos = @(git -C $origem status --porcelain).Count
    # prepara o destino: repositorio comum que aceita push e atualiza os arquivos
    ssh -o ConnectTimeout=20 $Maquina "mkdir -p ~/Projetos/$nome && cd ~/Projetos/$nome && { [ -d .git ] || git init -q -b main; } && git config receive.denyCurrentBranch updateInstead" | Out-Null
    $saida = git -C $origem push "${Maquina}:Projetos/$nome" "HEAD:main" 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-Host "$nome : FALHOU" -ForegroundColor Red
        $saida | Select-Object -Last 4 | ForEach-Object { "    $_" }
        continue
    }
    $la = ssh -o ConnectTimeout=20 $Maquina "git -C ~/Projetos/$nome log -1 --format='%h %s' | cut -c1-70"
    $aviso = if ($sujos) { " | atencao: $sujos arquivo(s) sem commit aqui NAO foram" } else { '' }
    Write-Host ("{0,-28} ramo {1} -> la em {2}{3}" -f $nome, $ramo, $la, $aviso)
}
