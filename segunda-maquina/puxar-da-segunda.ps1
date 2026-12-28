# puxar-da-segunda.ps1
# Traz para esta maquina os commits feitos na segunda maquina e, se pedido, manda ao GitHub.
# Decisao de 28/12/2026: a segunda maquina NAO guarda credencial do GitHub nem de nada. Ela faz o
# commit la; quem puxa e envia e esta maquina, pelo mesmo SSH por onde o codigo ja vai.
#
# Uso:
#   pwsh -File puxar-da-segunda.ps1 sinapse               mostra o que ha de novo la e traz (so avanco rapido)
#   pwsh -File puxar-da-segunda.ps1 sinapse -SoVer        so mostra, nao muda nada aqui
#   pwsh -File puxar-da-segunda.ps1 sinapse -Enviar       traz e da push no remoto de origem (mostra a visibilidade antes)
#
# Nunca faz merge com conflito nem reescreve historico: se os dois lados andaram, para e avisa.
param(
    [Parameter(Mandatory, Position = 0)][string]$Repo,
    [switch]$SoVer,
    [switch]$Enviar,
    [string]$Maquina = 'segunda',
    [string]$Ramo = 'main',
    [string]$Base = "$env:USERPROFILE\Projetos"
)
$ErrorActionPreference = 'Stop'
$aqui = Join-Path $Base $Repo
if (-not (Test-Path (Join-Path $aqui '.git'))) { throw "$Repo nao e um repositorio em $Base" }

$sujosLa = ssh -o BatchMode=yes -o ConnectTimeout=20 $Maquina "git -C ~/Projetos/$Repo status --porcelain 2>/dev/null | wc -l"
if ($LASTEXITCODE -ne 0) { throw "nao consegui falar com $Maquina, ou $Repo nao existe la" }
if ([int]$sujosLa -gt 0) { Write-Host "atencao: $sujosLa arquivo(s) sem commit la NAO vem (so vem o que esta commitado)" -ForegroundColor Yellow }

git -C $aqui fetch --quiet "${Maquina}:Projetos/$Repo" $Ramo
if ($LASTEXITCODE -ne 0) { throw "fetch de ${Maquina}:Projetos/$Repo falhou" }
$la = git -C $aqui rev-parse FETCH_HEAD
$ca = git -C $aqui rev-parse HEAD
if ($la -eq $ca) { "nada novo em $Repo (la e aqui em $($ca.Substring(0,7)))"; return }

$novos = @(git -C $aqui log --oneline "HEAD..FETCH_HEAD")
$soAqui = @(git -C $aqui log --oneline "FETCH_HEAD..HEAD")
"$Repo : $($novos.Count) commit(s) de la que nao estao aqui, $($soAqui.Count) daqui que nao estao la"
$novos | Select-Object -First 15 | ForEach-Object { "    $_" }
if ($SoVer) { return }
if (-not $novos.Count) { 'la esta atras daqui: nada a trazer (use enviar-para-segunda.ps1 para levar)'; return }
if ($soAqui.Count) { Write-Host 'os dois lados andaram: nao trago sozinho. Leve o daqui para la primeiro, ou resolva a mao.' -ForegroundColor Red; exit 2 }
if (@(git -C $aqui status --porcelain --untracked-files=no).Count) { Write-Host 'ha alteracao sem commit aqui em arquivo versionado: nao trago por cima.' -ForegroundColor Red; exit 2 }

git -C $aqui merge --ff-only --quiet FETCH_HEAD
if ($LASTEXITCODE -ne 0) { throw 'o avanco rapido falhou; nada foi mudado' }
"trazido: $Repo agora em $((git -C $aqui rev-parse --short HEAD))"

if ($Enviar) {
    Push-Location $aqui
    try {
        $vis = gh repo view --json nameWithOwner,visibility --jq '.nameWithOwner + " (" + .visibility + ")"' 2>$null
        "remoto de origem: $vis"
        git push --quiet
        if ($LASTEXITCODE -ne 0) { throw 'push falhou' }
        'enviado ao remoto de origem'
    } finally { Pop-Location }
}
