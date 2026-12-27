# 3-rapido.ps1 - so leitura, sem percorrer o disco inteiro. PowerShell 5.1.
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$ErrorActionPreference = 'SilentlyContinue'
$perfil = $env:USERPROFILE
$ini = Get-Date

'=== PASTAS DO PERFIL (itens no primeiro nivel | mais recente) ==='
Get-ChildItem $perfil -Force -Directory | Where-Object { $_.Name -notmatch '^(AppData|Application Data|Configura|Cookies|Dados de|Modelos|Meus Documentos|Menu Iniciar|Ambiente de|SendTo|Recent|NetHood|PrintHood|Local Settings)' } | ForEach-Object {
    $f = Get-ChildItem $_.FullName -Force
    $u = ($f | Sort-Object LastWriteTime -Descending | Select-Object -First 1).LastWriteTime
    $alvo = if ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) { ' (atalho de pasta)' } else { '' }
    '{0,5} itens | {1:yyyy-MM-dd} | {2}{3}' -f $f.Count, $u, $_.Name, $alvo
}
'--- para onde apontam Area de Trabalho, Documentos e Imagens ---'
$sf = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders'
'Desktop    : ' + $sf.Desktop
'Documentos : ' + $sf.Personal
'Imagens    : ' + $sf.'My Pictures'
'Downloads  : ' + $sf.'{374DE290-123F-4565-9164-39C4925E467B}'

foreach ($par in @(@('AREA DE TRABALHO', [Environment]::GetFolderPath('Desktop')), @('DOCUMENTOS', [Environment]::GetFolderPath('MyDocuments')), @('DOWNLOADS', (Join-Path $perfil 'Downloads')))) {
    ''
    '=== ' + $par[0] + ' (' + $par[1] + ') ==='
    $it = Get-ChildItem $par[1] -Force | Where-Object { $_.Name -ne 'desktop.ini' }
    'itens no primeiro nivel: ' + $it.Count
    $it | Sort-Object LastWriteTime -Descending | Select-Object -First 30 | ForEach-Object {
        $nuvem = if (([int]$_.Attributes -band 0x400000) -or ([int]$_.Attributes -band 0x1000)) { ' [so na nuvem]' } else { '' }
        '{0:yyyy-MM-dd} | {1,-6} | {2,9} | {3}{4}' -f $_.LastWriteTime, $(if ($_.PSIsContainer) { 'pasta' } else { 'arq' }), $(if ($_.PSIsContainer) { '' } else { '{0:N1} MB' -f ($_.Length / 1MB) }), $_.Name, $nuvem
    }
}

''
'=== REPOSITORIOS GIT ==='
$repos = New-Object System.Collections.Generic.List[string]
$fila = New-Object System.Collections.Generic.Queue[object]
$fila.Enqueue(@($perfil, 0))
foreach ($extra in 'C:\Projetos', 'C:\dev', 'C:\src', 'C:\repos', 'C:\workspace') { if (Test-Path $extra) { $fila.Enqueue(@($extra, 0)) } }
while ($fila.Count -gt 0) {
    $x = $fila.Dequeue(); $d = $x[0]; $n = $x[1]
    if (Test-Path (Join-Path $d '.git')) { $repos.Add($d); continue }
    if ($n -ge 5) { continue }
    try { $subs = [System.IO.Directory]::GetDirectories($d) } catch { continue }
    foreach ($s in $subs) {
        $nome = [System.IO.Path]::GetFileName($s)
        if ($nome -match '^(AppData|node_modules|\.venv|venv|\.git|\.cache|\.gradle|\.android|\.vscode|\.docker|\.nuget|\.npm|scoop|Pictures|Videos|Music|Imagens|Musicas|Saved Games|Searches|Links|Contacts|Favorites|3D Objects)$') { continue }
        try { if ([System.IO.File]::GetAttributes($s) -band [System.IO.FileAttributes]::ReparsePoint) { continue } } catch { continue }
        $fila.Enqueue(@($s, ($n + 1)))
    }
}
foreach ($r in ($repos | Sort-Object)) {
    $rem = (git -C $r remote get-url origin 2>$null)
    $ram = (git -C $r rev-parse --abbrev-ref HEAD 2>$null)
    $alter = @(git -C $r status --porcelain 2>$null)
    $fora = @(git -C $r log --branches --not --remotes --oneline 2>$null)
    $ult = (git -C $r log -1 --format='%cd | %s' --date=format:'%Y-%m-%d' 2>$null)
    $aviso = if (-not $rem) { ' <<< SO EXISTE AQUI' } elseif ($alter.Count -or $fora.Count) { ' <<< TEM COISA QUE NAO SUBIU' } else { '' }
    '{0}{1}' -f $r, $aviso
    '    remoto: {0} | ramo {1} | {2} alterados sem commit | {3} commits fora do remoto | ultimo: {4}' -f $(if ($rem) { $rem } else { 'nenhum' }), $ram, $alter.Count, $fora.Count, $ult
    if ($alter.Count) { $alter | Select-Object -First 8 | ForEach-Object { '        ' + $_ } }
    if ($fora.Count) { $fora | Select-Object -First 5 | ForEach-Object { '        fora do remoto: ' + $_ } }
}
'total de repositorios: ' + $repos.Count

''
'=== PROGRAMAS INSTALADOS ==='
$chaves = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
Get-ItemProperty $chaves | Where-Object { $_.DisplayName -and -not $_.SystemComponent -and $_.DisplayName -notmatch 'Microsoft Visual C\+\+|Update for|Windows SDK|Redistributable|\.NET' } | Sort-Object DisplayName -Unique |
    Sort-Object { [double]$_.EstimatedSize } -Descending | ForEach-Object { '{0,7:N0} MB | {1,-8} | {2}' -f ($_.EstimatedSize / 1KB), $_.InstallDate, $_.DisplayName }

''
'=== WSL E DOCKER ==='
(wsl -l -v 2>$null) -replace "`0", '' | Where-Object { $_.Trim() }
Get-ChildItem "$env:LOCALAPPDATA\Docker", "$env:LOCALAPPDATA\Packages" -Recurse -Depth 4 -Filter *.vhdx -Force | ForEach-Object { '{0,7:N1} GB | {1}' -f ($_.Length / 1GB), $_.FullName }

''
'=== COISA SENSIVEL (so nomes) ==='
'--- .ssh ---'
Get-ChildItem "$perfil\.ssh" -Force | ForEach-Object { '{0:yyyy-MM-dd} | {1,7} B | {2}' -f $_.LastWriteTime, $_.Length, $_.Name }
'--- o que existe no perfil ---'
foreach ($p in '.aws', '.wrangler', '.config\gh', '.claude', '.claude-conta2', '.claude.json', '.docker', '.gnupg', '.azure', '.kube', '.sinapse', '.cofre', '.npmrc', '.gitconfig', '.git-credentials', '.clickup-token', '.mettria-prod-token', '.gitleaks.toml') {
    if (Test-Path (Join-Path $perfil $p)) { 'existe: ' + $p }
}
'--- arquivos de segredo por nome, dentro dos repositorios (sem abrir) ---'
$nomes = '.env', '.env.local', '.env.production', '.dev.vars', '*.pem', '*.key', '*.kdbx', '*.pfx', '*.p12', 'credentials.json'
$ach = New-Object System.Collections.Generic.List[string]
foreach ($b in $repos) { Get-ChildItem $b -Recurse -Depth 3 -Force -File -Include $nomes | Where-Object { $_.FullName -notmatch '\\(node_modules|\.git|\.venv)\\' } | ForEach-Object { $ach.Add($_.FullName) } }
$ach | Sort-Object -Unique | Select-Object -First 60
'total: ' + ($ach | Sort-Object -Unique).Count

''
'=== TAREFAS AGENDADAS FORA DA MICROSOFT ==='
Get-ScheduledTask | Where-Object { $_.TaskPath -notmatch '^\\Microsoft' } | ForEach-Object { '{0} | {1} | {2}' -f $_.TaskName, $_.State, (($_.Actions | Select-Object -First 1).Execute) }

''
'=== FIM: {0:N0} s ===' -f ((Get-Date) - $ini).TotalSeconds
