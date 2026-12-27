# 2-dados.ps1 - so leitura. Roda na segunda maquina via SSH (PowerShell 5.1).
# Nao abre conteudo de arquivo sensivel: so nomes, tamanhos e datas.
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$ErrorActionPreference = 'SilentlyContinue'
$perfil = $env:USERPROFILE
$agora = Get-Date
$corte = $agora.AddDays(-120)

function GB($b) { '{0,8:N2} GB' -f ($b / 1GB) }

'=== RAIZ DO DISCO C ==='
Get-ChildItem C:\ -Force | ForEach-Object {
    if ($_.PSIsContainer) { 'pasta   {0}' -f $_.Name } else { 'arquivo {0}  {1}' -f $_.Name, (GB $_.Length) }
}
'--- outros usuarios ---'
Get-ChildItem C:\Users -Force -Directory | ForEach-Object { $_.Name }

# ---------------------------------------------------------------- uma passada so pelo perfil
$total = @{}; $nuvem = @{}; $nArq = @{}
$grandes = New-Object System.Collections.Generic.List[object]
$recentes = New-Object System.Collections.Generic.List[object]
$appdata = @{}
$pula = '\\(node_modules|\.git|\.venv|venv|__pycache__|\.gradle|\.cache)(\\|$)'
$pilha = New-Object System.Collections.Generic.Stack[string]
$pilha.Push($perfil)
while ($pilha.Count -gt 0) {
    $dir = $pilha.Pop()
    $rel = $dir.Substring($perfil.Length).TrimStart('\')
    $partes = $rel -split '\\'
    $topo = if ($rel) { $partes[0] } else { '(solto no perfil)' }
    $chaveApp = if ($partes[0] -eq 'AppData' -and $partes.Count -ge 3) { $partes[1] + '\' + $partes[2] } else { $null }
    try { $itens = [System.IO.Directory]::GetFileSystemEntries($dir) } catch { continue }
    foreach ($p in $itens) {
        try { $at = [System.IO.File]::GetAttributes($p) } catch { continue }
        if ($at -band [System.IO.FileAttributes]::Directory) {
            if (-not ($at -band [System.IO.FileAttributes]::ReparsePoint)) { $pilha.Push($p) }
            continue
        }
        try { $fi = New-Object System.IO.FileInfo $p } catch { continue }
        $t = $fi.Length
        $soNuvem = ([int]$at -band 0x400000) -or ([int]$at -band 0x1000)
        if ($soNuvem) { $nuvem[$topo] += $t } else { $total[$topo] += $t }
        $nArq[$topo] += 1
        if ($chaveApp -and -not $soNuvem) { $appdata[$chaveApp] += $t }
        if ($t -gt 300MB -and -not $soNuvem) { $grandes.Add([pscustomobject]@{ T = $t; P = $p.Substring($perfil.Length); D = $fi.LastWriteTime }) }
        if ($fi.LastWriteTime -gt $corte -and $partes[0] -ne 'AppData' -and $p -notmatch $pula -and $partes[0] -notmatch '^(\.|ntuser|NTUSER)') {
            $recentes.Add([pscustomobject]@{ D = $fi.LastWriteTime; P = $p.Substring($perfil.Length); T = $t })
        }
    }
}

''
'=== PASTAS DO PERFIL (no disco | so na nuvem | arquivos) ==='
$total.Keys + $nuvem.Keys | Sort-Object -Unique | ForEach-Object { [pscustomobject]@{ N = $_; T = [double]$total[$_]; C = [double]$nuvem[$_]; Q = $nArq[$_] } } |
    Sort-Object T -Descending | ForEach-Object { '{0} | nuvem {1} | {2,7} arq | {3}' -f (GB $_.T), (GB $_.C), $_.Q, $_.N }
'TOTAL no disco: ' + (GB (($total.Values | Measure-Object -Sum).Sum))

''
'=== DENTRO DO APPDATA (top 25) ==='
$appdata.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 25 | ForEach-Object { '{0} | {1}' -f (GB $_.Value), $_.Key }

''
'=== ARQUIVOS COM MAIS DE 300 MB ==='
$grandes | Sort-Object T -Descending | Select-Object -First 40 | ForEach-Object { '{0} | {1:yyyy-MM-dd} | {2}' -f (GB $_.T), $_.D, $_.P }

''
'=== MEXIDO NOS ULTIMOS 120 DIAS, FORA DE APPDATA (por pasta) ==='
$recentes | Group-Object { ($_.P.TrimStart('\') -split '\\' | Select-Object -First 2) -join '\' } | Sort-Object Count -Descending | Select-Object -First 30 |
    ForEach-Object { '{0,6} arq | ultimo {1:yyyy-MM-dd} | {2}' -f $_.Count, ($_.Group | Sort-Object D -Descending | Select-Object -First 1).D, $_.Name }
'--- os 40 mais recentes ---'
$recentes | Sort-Object D -Descending | Select-Object -First 40 | ForEach-Object { '{0:yyyy-MM-dd HH:mm} | {1,9:N0} KB | {2}' -f $_.D, ($_.T / 1KB), $_.P }

''
'=== REPOSITORIOS GIT ==='
$repos = New-Object System.Collections.Generic.List[string]
$fila = New-Object System.Collections.Generic.Queue[object]
$fila.Enqueue(@($perfil, 0))
while ($fila.Count -gt 0) {
    $x = $fila.Dequeue(); $d = $x[0]; $n = $x[1]
    if (Test-Path (Join-Path $d '.git')) { $repos.Add($d); continue }
    if ($n -ge 6) { continue }
    try { $subs = [System.IO.Directory]::GetDirectories($d) } catch { continue }
    foreach ($s in $subs) {
        $nome = [System.IO.Path]::GetFileName($s)
        if ($nome -match '^(AppData|node_modules|\.venv|venv|\.git|\.cache|\.gradle|\.android|\.vscode|\.docker|\.nuget|\.npm|scoop)$') { continue }
        try { if ([System.IO.File]::GetAttributes($s) -band [System.IO.FileAttributes]::ReparsePoint) { continue } } catch { continue }
        $fila.Enqueue(@($s, ($n + 1)))
    }
}
foreach ($r in ($repos | Sort-Object)) {
    $rem = (git -C $r remote get-url origin 2>$null)
    $ram = (git -C $r rev-parse --abbrev-ref HEAD 2>$null)
    $sujo = (git -C $r status --porcelain 2>$null | Measure-Object).Count
    $fora = (git -C $r log --branches --not --remotes --oneline 2>$null | Measure-Object).Count
    $ult = (git -C $r log -1 --format='%cd | %s' --date=format:'%Y-%m-%d' 2>$null)
    '{0}' -f $r.Substring($perfil.Length)
    '    remoto: {0}' -f $(if ($rem) { $rem } else { 'NENHUM (so existe aqui)' })
    '    ramo {0} | {1} arquivos alterados sem commit | {2} commits fora do remoto | ultimo: {3}' -f $ram, $sujo, $fora, $ult
}
'total de repositorios: ' + $repos.Count

''
'=== PASTAS COM CARA DE PROJETO, FORA DE REPOSITORIO ==='
$marcas = 'package.json', 'pyproject.toml', 'requirements.txt', 'pubspec.yaml', 'Cargo.toml', 'go.mod', 'composer.json', 'wrangler.toml'
$fila = New-Object System.Collections.Generic.Queue[object]
$fila.Enqueue(@($perfil, 0))
while ($fila.Count -gt 0) {
    $x = $fila.Dequeue(); $d = $x[0]; $n = $x[1]
    if ($repos -contains $d) { continue }
    $achou = $marcas | Where-Object { Test-Path (Join-Path $d $_) } | Select-Object -First 1
    if ($achou -and $d -ne $perfil) { '{0}  ({1})' -f $d.Substring($perfil.Length), $achou; continue }
    if ($n -ge 4) { continue }
    try { $subs = [System.IO.Directory]::GetDirectories($d) } catch { continue }
    foreach ($s in $subs) {
        $nome = [System.IO.Path]::GetFileName($s)
        if ($nome -match '^(AppData|node_modules|\.venv|venv|\.git|\.cache|\.gradle|\.android|\.vscode|\.docker|\.nuget|\.npm|scoop)$' -or $nome.StartsWith('.')) { continue }
        try { if ([System.IO.File]::GetAttributes($s) -band [System.IO.FileAttributes]::ReparsePoint) { continue } } catch { continue }
        $fila.Enqueue(@($s, ($n + 1)))
    }
}

''
'=== PERFIS DE NAVEGADOR ==='
$navs = @{
    'Chrome'   = "$env:LOCALAPPDATA\Google\Chrome\User Data"
    'Edge'     = "$env:LOCALAPPDATA\Microsoft\Edge\User Data"
    'Brave'    = "$env:LOCALAPPDATA\BraveSoftware\Brave-Browser\User Data"
    'Opera GX' = "$env:APPDATA\Opera Software\Opera GX Stable"
    'Opera'    = "$env:APPDATA\Opera Software\Opera Stable"
}
foreach ($k in $navs.Keys) {
    $base = $navs[$k]
    if (-not (Test-Path $base)) { continue }
    '--- ' + $k + ' ---'
    $ls = Join-Path $base 'Local State'
    if (Test-Path $ls) {
        try {
            $j = Get-Content $ls -Raw -Encoding UTF8 | ConvertFrom-Json
            $j.profile.info_cache.PSObject.Properties | ForEach-Object {
                '{0,-12} nome "{1}" | conta {2}' -f $_.Name, $_.Value.name, $(if ($_.Value.user_name) { $_.Value.user_name } else { '(sem conta)' })
            }
        } catch { 'nao consegui ler a lista de perfis' }
    }
}
'--- Firefox ---'
Get-ChildItem "$env:APPDATA\Mozilla\Firefox\Profiles" -Directory | ForEach-Object { $_.Name }

''
'=== PROGRAMAS INSTALADOS (por tamanho) ==='
$chaves = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
Get-ItemProperty $chaves | Where-Object { $_.DisplayName -and -not $_.SystemComponent } | Sort-Object DisplayName -Unique |
    Sort-Object { [double]$_.EstimatedSize } -Descending | ForEach-Object { '{0,8:N0} MB | {1} | {2}' -f ($_.EstimatedSize / 1KB), $_.InstallDate, $_.DisplayName }
'--- jogos e lancadores (pastas) ---'
foreach ($p in 'C:\Riot Games', 'C:\Program Files (x86)\Steam', 'C:\Program Files\Epic Games', 'C:\XboxGames', 'C:\Games') { if (Test-Path $p) { 'existe: ' + $p } }

''
'=== WSL E DOCKER ==='
(wsl -l -v 2>$null) -replace "`0", '' | Where-Object { $_.Trim() }
Get-ChildItem "$env:LOCALAPPDATA\Docker", "$env:LOCALAPPDATA\Packages" -Recurse -Filter *.vhdx -Force | ForEach-Object { '{0} | {1}' -f (GB $_.Length), $_.FullName.Substring($perfil.Length) }

''
'=== COISA SENSIVEL (so nomes) ==='
'--- .ssh ---'
Get-ChildItem "$perfil\.ssh" -Force | ForEach-Object { '{0:yyyy-MM-dd} | {1,7} B | {2}' -f $_.LastWriteTime, $_.Length, $_.Name }
'--- pastas de credencial que existem ---'
foreach ($p in '.aws', '.wrangler', '.config\gh', '.claude', '.claude-conta2', '.docker', '.gnupg', '.azure', '.kube', '.sinapse', '.npmrc', '.gitconfig', '.git-credentials', '.clickup-token', '.mettria-prod-token') {
    if (Test-Path (Join-Path $perfil $p)) { 'existe: ' + $p }
}
'--- arquivos de segredo por nome (sem abrir) ---'
$nomes = '.env', '.env.local', '.env.production', '.dev.vars', '*.pem', '*.key', '*.kdbx', '*.pfx', '*.p12', '*.ovpn', 'credentials.json', 'service-account*.json'
$achados = New-Object System.Collections.Generic.List[string]
foreach ($base in ($repos + @("$perfil\Desktop", "$perfil\Documents", "$perfil\Downloads"))) {
    if (-not (Test-Path $base)) { continue }
    Get-ChildItem $base -Recurse -Force -File -Include $nomes -Depth 3 | Where-Object { $_.FullName -notmatch $pula } | ForEach-Object { $achados.Add($_.FullName.Substring($perfil.Length)) }
}
$achados | Sort-Object -Unique | Select-Object -First 80
'total: ' + ($achados | Sort-Object -Unique).Count

''
'=== TAREFAS AGENDADAS FORA DA MICROSOFT ==='
Get-ScheduledTask | Where-Object { $_.TaskPath -notmatch '^\\Microsoft' } | ForEach-Object { '{0} | {1} | {2}' -f $_.TaskName, $_.State, (($_.Actions | Select-Object -First 1).Execute) }

''
'=== FIM ==='
'duracao: {0:N0} s' -f ((Get-Date) - $agora).TotalSeconds
