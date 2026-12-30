# modo-gamer.ps1 — limpa processos e prepara o XPS para jogar; depois devolve tudo. Feito em 13/12/2026.
#
#   pwsh -File modo-gamer.ps1                    # só MEDE: memória, quem pesa, o que seria fechado (não mexe em nada)
#   pwsh -File modo-gamer.ps1 -Ligar             # fecha o que roda em segundo plano, energia em desempenho, Modo de Jogo
#   pwsh -File modo-gamer.ps1 -Ligar -Tudo       # também fecha navegadores e VS Code (encerra chats do Claude abertos)
#   pwsh -File modo-gamer.ps1 -Ligar -Admin      # também pausa serviços (busca, telemetria, Dell); pede UAC
#   pwsh -File modo-gamer.ps1 -Orfaos            # encerra processo de teste que ficou sem dono (navegador de robô, emulador)
#   pwsh -File modo-gamer.ps1 -Desligar          # volta: energia, Modo de Jogo, serviços, e reabre o que tinha fechado
#   ... -Simular                                  # junto de qualquer um: mostra o que faria, sem fazer
#
# O que NUNCA faz: desinstalar ou tirar algo da inicialização (isso é do otimizar.ps1, com você decidindo),
# fechar jogo ou lançador de jogo, fechar o 1Password, mexer no Riot Vanguard, e rodar com microfone em uso
# (reunião em andamento) sem -Forcar. Serviço é PAUSADO, não desativado: volta no -Desligar ou no reinício.
param([switch]$Ligar, [switch]$Desligar, [switch]$Tudo, [switch]$Admin, [switch]$Orfaos, [switch]$Simular, [switch]$Forcar,
  [ValidateSet('', 'parar', 'voltar')][string]$ServicosInterno = '', [string]$PastaEstado = '')
$ErrorActionPreference = 'SilentlyContinue'
if (-not $PastaEstado) { $PastaEstado = Join-Path $env:LOCALAPPDATA 'modo-gamer' }
$ArqEstado = Join-Path $PastaEstado 'estado.json'
$ArqServicos = Join-Path $PastaEstado 'servicos.json'

# nome do processo -> reabrir no -Desligar?
$Leves = [ordered]@{
  'Lively' = $true; 'PowerToys' = $true; 'Microsoft.CmdPal.UI' = $false; 'OneDrive' = $true; 'Docker Desktop' = $true
  'PhoneExperienceHost' = $false; 'WidgetService' = $false; 'Widgets' = $false; 'Copilot' = $false; 'ms-teams' = $false
  'Teams' = $false; 'olk' = $false; 'Killer' = $false
  'uTorrent' = $true; 'utweb' = $true   # torrent pesa no ping; volta no -Desligar e retoma o download
  'qemu-system-x86_64' = $false; 'emulator' = $false; 'adb' = $false
  'browser_assistant' = $false   # assistente do Opera GX, sobe com o Windows
}
# -Tudo fecha também estes. 'claude' é o app do Claude (desktop); o Claude Code dentro do VS Code é poupado pela
# proteção dos ancestrais (o script nunca fecha o app em que ele mesmo está rodando).
$Pesados = [ordered]@{ 'opera' = $false; 'chrome' = $false; 'msedge' = $false; 'Code' = $false; 'claude' = $false }
$Servicos = 'WSearch', 'SysMain', 'DiagTrack', 'DellTechHub', 'DellClientManagementService', 'ClickToRunSvc'
$ModoMaximo = 'ded574b5-45a0-4f42-8737-46345c09c238'   # "Melhor desempenho" do Windows
$ChavesJogo = @(
  @{ c = 'HKCU:\Software\Microsoft\GameBar'; n = 'AutoGameModeEnabled'; v = 1 }
  @{ c = 'HKCU:\Software\Microsoft\GameBar'; n = 'AllowAutoGameMode'; v = 1 }
  @{ c = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR'; n = 'AppCaptureEnabled'; v = 0 }   # gravação em segundo plano
  @{ c = 'HKCU:\System\GameConfigStore'; n = 'GameDVR_Enabled'; v = 0 }
  @{ c = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\PushNotifications'; n = 'ToastEnabled'; v = 0 }   # notificações caladas
)
# executáveis de jogo: o -Ligar garante que usem a placa NVIDIA (GpuPreference=2). Ajuste permanente e inofensivo:
# não volta no -Desligar. Caminho que não existe é ignorado; jogo novo entra aqui.
$Jogos = @(
  'C:\Riot Games\League of Legends\Game\League of Legends.exe'
  'C:\Riot Games\VALORANT\live\ShooterGame\Binaries\Win64\VALORANT-Win64-Shipping.exe'
  'C:\Riot Games\Teamfight Tactics\Live\TFTClient.exe'
  'C:\Program Files\Epic Games\Fortnite\FortniteGame\Binaries\Win64\FortniteClient-Win64-Shipping.exe'
  'C:\Program Files (x86)\Steam\steamapps\common\ProjectZomboid\ProjectZomboid64.exe'
  'C:\Program Files (x86)\Steam\steamapps\common\ABInfinite\ABInfinite\Binaries\Win64\UAGame.exe'
  'C:\Program Files (x86)\Steam\steamapps\common\Escape from Tarkov\build\EscapeFromTarkov.exe'
  'C:\Program Files (x86)\Steam\steamapps\common\Escape from Tarkov\build\EscapeFromTarkov_BE.exe'
)
# microfone aberto por estes não é reunião: é voz de jogo em grupo (não trava o -Ligar)
$MicDeJogo = 'Discord', 'EscapeFromTarkov', 'EscapeFromTarkov_BE', 'steam', 'steamwebhelper'
$ChaveGpu = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'

function MB($b) { '{0:N0} MB' -f ($b / 1MB) }
function UltimoBoot { (Get-CimInstance Win32_OperatingSystem).LastBootUpTime }
# estado gravado antes do último reinício: os apps já voltaram sozinhos, então não vale mais como "ligado"
function EstadoVelho { if (-not (Test-Path $ArqEstado)) { return $null }; $e = Get-Content $ArqEstado -Raw | ConvertFrom-Json; if ([datetime]$e.ligado -lt (UltimoBoot)) { $e } else { $null } }
function GpuJogos {
  if (-not (Test-Path $ChaveGpu)) { New-Item -Path $ChaveGpu -Force | Out-Null }
  foreach ($j in $Jogos | Where-Object { Test-Path $_ }) {
    $atual = (Get-ItemProperty -Path $ChaveGpu -Name $j).$j
    if ($atual -notmatch 'GpuPreference=2') {
      if (-not $Simular) { $novo = if ($atual) { ($atual -replace 'GpuPreference=\d;', '') + 'GpuPreference=2;' } else { 'GpuPreference=2;' }; Set-ItemProperty -Path $ChaveGpu -Name $j -Value $novo }
      "placa NVIDIA: $([IO.Path]::GetFileNameWithoutExtension($j))"
    }
  }
}
function SouAdmin { (New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) }
function Livre { (Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory * 1KB }
function NaTomada { $b = Get-CimInstance Win32_Battery; (-not $b) -or ($b.BatteryStatus -ne 1) }
function Peso($nome) { $p = Get-Process -Name $nome; if ($p) { ($p | Measure-Object WorkingSet64 -Sum).Sum } else { 0 } }
# quem está com o microfone aberto agora (reunião em andamento)
function MicrofoneEmUso {
  $base = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\microphone'
  Get-ChildItem $base, "$base\NonPackaged" | ForEach-Object {
    $v = Get-ItemProperty $_.PSPath
    if ($null -ne $v.LastUsedTimeStop -and $v.LastUsedTimeStop -eq 0) { ($_.PSChildName -replace '#', '\') | Split-Path -Leaf }
  } | Where-Object { $MicDeJogo -notcontains [IO.Path]::GetFileNameWithoutExtension($_) -and $_ -notmatch '^Discord' }
}
# este script está rodando de dentro de qual app? (para não fechar o próprio terminal)
function MeusAncestrais {
  $nomes = @(); $id = $PID
  for ($i = 0; $i -lt 12 -and $id; $i++) {
    $p = Get-CimInstance Win32_Process -Filter "ProcessId=$id"; if (-not $p) { break }
    $nomes += [IO.Path]::GetFileNameWithoutExtension($p.Name); $id = $p.ParentProcessId
  }
  $nomes
}
function Fechar($nome) {
  $procs = Get-Process -Name $nome; if (-not $procs) { return $null }
  $caminho = ($procs | Where-Object Path | Select-Object -First 1).Path
  $peso = ($procs | Measure-Object WorkingSet64 -Sum).Sum
  if (-not $Simular) {
    $procs | Where-Object { $_.MainWindowHandle -ne 0 } | ForEach-Object { [void]$_.CloseMainWindow() }
    $fim = (Get-Date).AddSeconds(4); while ((Get-Process -Name $nome) -and (Get-Date) -lt $fim) { Start-Sleep -Milliseconds 300 }
    Get-Process -Name $nome | Stop-Process -Force -Confirm:$false
  }
  [pscustomobject]@{ nome = $nome; caminho = $caminho; peso = $peso }
}
function ProcessosOrfaos {
  $todos = Get-CimInstance Win32_Process; $vivos = @{}; $todos | ForEach-Object { $vivos[[int]$_.ProcessId] = $_.CreationDate }
  $limite = (Get-Date).AddHours(-2)
  $todos | Where-Object {
    $_.Name -match '^(chrome|msedge|chromium|node|python|pythonw|pwsh|powershell|ffmpeg|adb|emulator|qemu-system.*|headless_shell)\.exe$' -and
    $_.CreationDate -lt $limite -and $_.ProcessId -ne $PID -and
    (-not $vivos.ContainsKey([int]$_.ParentProcessId) -or $vivos[[int]$_.ParentProcessId] -gt $_.CreationDate)
  } | ForEach-Object {
    $cl = "$($_.CommandLine)"
    $seguro = ($cl -notmatch 'Projetos\\atas|agora') -and (
      ($_.Name -match '^(chrome|msedge|chromium|headless_shell)' -and $cl -match '--headless|--remote-debugging' -and $cl -match 'playwright|puppeteer') -or
      ($_.Name -match '^(adb|emulator|qemu-system)') -or
      ($_.Name -match '^(node|python|pythonw|pwsh|powershell|ffmpeg)' -and $cl -match '\\Temp\\claude\\'))
    [pscustomobject]@{ id = $_.ProcessId; nome = $_.Name; desde = $_.CreationDate; mb = [int]($_.WorkingSetSize / 1MB); seguro = $seguro; cmd = $cl.Substring(0, [Math]::Min(110, $cl.Length)) }
  }
}

# ═══════════════════════ parte de administrador: pausar ou devolver serviços ═══════════════════════
if ($ServicosInterno) {
  if (-not (SouAdmin)) { 'Esta parte precisa de administrador.'; exit 1 }
  if ($ServicosInterno -eq 'parar') {
    $rodando = @(Get-Service -Name $Servicos | Where-Object Status -eq 'Running' | Select-Object -ExpandProperty Name)
    $rodando | ForEach-Object { Stop-Service -Name $_ -Force; "pausado: $_" }
    New-Item -ItemType Directory -Force $PastaEstado | Out-Null
    $rodando | ConvertTo-Json -AsArray | Set-Content -Path $ArqServicos -Encoding utf8
  } else {
    $lista = @(); if (Test-Path $ArqServicos) { $lista = @(Get-Content $ArqServicos -Raw | ConvertFrom-Json) }
    $lista | ForEach-Object { Start-Service -Name $_; "de volta: $_" }
    Remove-Item $ArqServicos -Force -Confirm:$false
  }
  Start-Sleep -Seconds 3; exit
}

# ═══════════════════════ DESLIGAR: devolve tudo ═══════════════════════
if ($Desligar) {
  if (-not (Test-Path $ArqEstado)) { 'O modo gamer não está ligado (não há estado guardado). Nada a devolver.'; exit }
  $e = Get-Content $ArqEstado -Raw | ConvertFrom-Json
  $antes = Livre
  if ($e.energia.mudou) {
    if (-not $Simular) { if ($e.energia.antes -and $e.energia.antes -notmatch '^[0-]+$') { powercfg /overlaysetactive $e.energia.antes | Out-Null } else { powercfg /overlaysetactive overlay_scheme_none | Out-Null } }
    '  energia: de volta ao modo de antes'
  }
  foreach ($k in $e.chaves) {
    if (-not $Simular) { if ($null -eq $k.antes) { Remove-ItemProperty -Path $k.c -Name $k.n -Force } else { Set-ItemProperty -Path $k.c -Name $k.n -Value $k.antes -Type DWord } }
  }
  '  Modo de Jogo e gravação em segundo plano: como estavam'
  if (Test-Path $ArqServicos) {
    if ($Simular) { '  serviços: voltariam (pede UAC)' }
    elseif (SouAdmin) { & $PSCommandPath -ServicosInterno voltar -PastaEstado $PastaEstado }
    else { Start-Process pwsh -Verb RunAs -Wait -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -ServicosInterno voltar -PastaEstado `"$PastaEstado`""; '  serviços: devolvidos (janela de administrador)' }
  }
  foreach ($a in $e.fechados | Where-Object { $_.reabrir -and $_.caminho }) {
    if (-not (Get-Process -Name $a.nome)) { if (-not $Simular) { Start-Process -FilePath $a.caminho -WindowStyle Minimized }; "  reaberto: $($a.nome)" }
  }
  $naoVoltam = @($e.fechados | Where-Object { -not $_.reabrir } | ForEach-Object nome)
  if ($naoVoltam) { "  não reabro (abra quando quiser): $($naoVoltam -join ', ')" }
  if (-not $Simular) { Remove-Item $ArqEstado -Force -Confirm:$false }
  ''; $(if ($Simular) { 'Simulação: nada foi mexido.' } else { "Modo gamer desligado. Memória livre: $(MB $antes) -> $(MB (Livre))." })
  exit
}

# ═══════════════════════ ÓRFÃOS: processo de teste que ficou sem dono ═══════════════════════
if ($Orfaos -and -not $Ligar) {
  $lista = @(ProcessosOrfaos)
  if (-not $lista) { 'Nenhum processo órfão de teste com mais de 2 horas.'; exit }
  foreach ($o in $lista) {
    if ($o.seguro) { if (-not $Simular) { Stop-Process -Id $o.id -Force -Confirm:$false }; "  encerrado: $($o.nome) ($($o.mb) MB, desde $($o.desde.ToString('dd/MM HH:mm'))) $($o.cmd)" }
    else { "  deixei (não sei de quem é): $($o.nome) pid $($o.id) ($($o.mb) MB) $($o.cmd)" }
  }
  if ($Simular) { ''; 'Simulação: nada foi encerrado.' }
  exit
}

# ═══════════════════════ LIGAR ═══════════════════════
if ($Ligar) {
  $herdado = EstadoVelho
  if ((Test-Path $ArqEstado) -and -not $herdado -and -not $Simular) { 'O modo gamer já está ligado. Rode -Desligar antes de ligar de novo.'; exit 1 }
  # ligado antes do último reinício: aproveito o "como era antes" guardado (energia e chaves), para o -Desligar voltar ao certo
  $mic = @(MicrofoneEmUso)
  if ($mic -and -not $Forcar) { "Microfone em uso por: $($mic -join ', '). Parece reunião em andamento; não mexi em nada. Use -Forcar se não for."; exit 1 }
  $eu = MeusAncestrais
  $antes = Livre; $fechados = @(); $pulados = @()
  $alvos = [ordered]@{}; $Leves.GetEnumerator() | ForEach-Object { $alvos[$_.Key] = $_.Value }
  if ($Tudo) { $Pesados.GetEnumerator() | ForEach-Object { $alvos[$_.Key] = $_.Value } }
  foreach ($nome in $alvos.Keys) {
    if ($eu -contains $nome) { $pulados += "$nome (este comando está rodando dentro dele)"; continue }
    $r = Fechar $nome
    if ($r) { $fechados += [pscustomobject]@{ nome = $nome; caminho = $r.caminho; reabrir = $alvos[$nome]; mb = [int]($r.peso / 1MB) } }
  }
  if ($fechados | Where-Object nome -eq 'Docker Desktop') { if (-not $Simular) { wsl --shutdown 2>$null }; $wsl = $true }
  if ($Orfaos) { ProcessosOrfaos | Where-Object seguro | ForEach-Object { if (-not $Simular) { Stop-Process -Id $_.id -Force -Confirm:$false }; $fechados += [pscustomobject]@{ nome = "órfão $($_.nome)"; caminho = $null; reabrir = $false; mb = $_.mb } } }

  $energiaAntes = if ($herdado -and $herdado.energia.mudou) { $herdado.energia.antes } else { (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Power\User\PowerSchemes').ActiveOverlayAcPowerScheme }
  $energia = @{ mudou = $false; antes = $energiaAntes }
  if (NaTomada) { if (-not $Simular) { powercfg /overlaysetactive $ModoMaximo | Out-Null }; $energia.mudou = $true } else { $pulados += 'energia em desempenho (está na bateria: ligue na tomada para jogar)' }
  $chaves = @()
  foreach ($k in $ChavesJogo) {
    $atual = (Get-ItemProperty -Path $k.c -Name $k.n).($k.n)
    $velha = if ($herdado) { $herdado.chaves | Where-Object { $_.c -eq $k.c -and $_.n -eq $k.n } | Select-Object -First 1 } else { $null }
    if ($velha) { $atual = $velha.antes }
    $chaves += @{ c = $k.c; n = $k.n; antes = $atual }
    if (-not $Simular) { if (-not (Test-Path $k.c)) { New-Item -Path $k.c -Force | Out-Null }; Set-ItemProperty -Path $k.c -Name $k.n -Value $k.v -Type DWord }
  }
  $servicosTxt = 'não pausados (rode com -Admin para pausar busca, telemetria e Dell)'
  if ($Admin) {
    if ($Simular) { $servicosTxt = 'pausaria: ' + ((Get-Service -Name $Servicos | Where-Object Status -eq 'Running' | ForEach-Object Name) -join ', ') }
    elseif (SouAdmin) { & $PSCommandPath -ServicosInterno parar -PastaEstado $PastaEstado | Out-Null; $servicosTxt = 'pausados' }
    else { Start-Process pwsh -Verb RunAs -Wait -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -ServicosInterno parar -PastaEstado `"$PastaEstado`""; $servicosTxt = if (Test-Path $ArqServicos) { 'pausados: ' + ((Get-Content $ArqServicos -Raw | ConvertFrom-Json) -join ', ') } else { 'não pausados (UAC recusado)' } }
  }
  if (-not $Simular) {
    New-Item -ItemType Directory -Force $PastaEstado | Out-Null
    @{ ligado = (Get-Date).ToString('s'); energia = $energia; chaves = $chaves; fechados = $fechados } | ConvertTo-Json -Depth 5 | Set-Content -Path $ArqEstado -Encoding utf8
    Start-Sleep -Seconds 2
  }
  $(if ($Simular) { 'Faria:' } else { 'Feito:' })
  if ($herdado) { '  (o modo estava gravado como ligado antes do último reinício; reaproveitei o "como era antes")' }
  if ($fechados) { $fechados | ForEach-Object { "  fechado: $($_.nome) ($($_.mb) MB)$(if ($_.reabrir) { ' · volta no -Desligar' })" } } else { '  nada da lista estava aberto' }
  if ($wsl) { '  WSL desligado (era do Docker)' }
  "  energia: $(if ($energia.mudou) { 'Melhor desempenho' } else { 'sem mudança' })"
  '  Modo de Jogo ligado; gravação em segundo plano desligada; notificações caladas'
  $gpu = @(GpuJogos); if ($gpu) { $gpu | ForEach-Object { "  $_ (ajuste permanente)" } } else { '  jogos: todos já usam a placa NVIDIA' }
  "  serviços: $servicosTxt"
  if ($pulados) { 'Pulado:'; $pulados | ForEach-Object { "  · $_" } }
  if (-not $Tudo) { $resta = @($Pesados.Keys | Where-Object { Get-Process -Name $_ } | ForEach-Object { "$_ ($(MB (Peso $_)))" }); if ($resta) { "Continuam abertos (fecham com -Tudo): $($resta -join ', ')" } }
  ''; $(if ($Simular) { 'Simulação: nada foi mexido.' } else { "Modo gamer ligado. Memória livre: $(MB $antes) -> $(MB (Livre)). Para voltar: modo-gamer.ps1 -Desligar" })
  exit
}

# ═══════════════════════ MEDIR (padrão): só leitura ═══════════════════════
$os = Get-CimInstance Win32_OperatingSystem
"== Modo gamer: $(if (EstadoVelho) { 'gravado como ligado antes do último reinício (o -Ligar reaproveita; o -Desligar devolve energia e Modo de Jogo)' } elseif (Test-Path $ArqEstado) { 'LIGADO desde ' + (Get-Content $ArqEstado -Raw | ConvertFrom-Json).ligado } else { 'desligado' })"
'== Memória'
'  {0:N1} GB livres de {1:N1} GB' -f ($os.FreePhysicalMemory / 1MB), ($os.TotalVisibleMemorySize / 1MB)
Get-Process | Group-Object ProcessName | ForEach-Object { [pscustomobject]@{ n = $_.Name; b = ($_.Group | Measure-Object WorkingSet64 -Sum).Sum; q = $_.Count } } | Sort-Object b -Descending | Select-Object -First 10 | ForEach-Object { '  {0,-30} {1,9} ({2})' -f $_.n, (MB $_.b), $_.q }
'== O que -Ligar fecharia agora'
$l = @($Leves.Keys | Where-Object { Get-Process -Name $_ }); $somaL = 0; $l | ForEach-Object { $somaL += Peso $_ }
if ($l) { $l | ForEach-Object { '  {0,-30} {1,9}{2}' -f $_, (MB (Peso $_)), $(if ($Leves[$_]) { '  · volta no -Desligar' }) }; "  total: $(MB $somaL)" } else { '  nada da lista leve está aberto' }
'== O que só -Tudo fecha (navegadores e VS Code)'
$p = @($Pesados.Keys | Where-Object { Get-Process -Name $_ }); $somaP = 0; $p | ForEach-Object { $somaP += Peso $_ }
if ($p) { $p | ForEach-Object { '  {0,-30} {1,9}' -f $_, (MB (Peso $_)) }; "  total: $(MB $somaP)" } else { '  nenhum aberto' }
'== Serviços que -Admin pausa'
$sv = @(Get-CimInstance Win32_Service | Where-Object { $Servicos -contains $_.Name -and $_.State -eq 'Running' })
if ($sv) { $sv | ForEach-Object { '  {0,-30} {1}' -f $_.Name, $_.DisplayName }; $dell = Get-Process -Name 'Dell.*'; if ($dell) { "  processos da Dell junto: $(MB (($dell | Measure-Object WorkingSet64 -Sum).Sum)) ($($dell.Count))" } } else { '  nenhum rodando' }
'== Processos de teste sem dono (mais de 2 h)'
$o = @(ProcessosOrfaos); if ($o) { $o | ForEach-Object { '  {0,-22} {1,6} MB  {2}  {3}' -f $_.nome, $_.mb, $(if ($_.seguro) { '-Orfaos encerra' } else { 'só listado    ' }), $_.cmd } } else { '  nenhum' }
'== Energia e jogo'
$ov = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Power\User\PowerSchemes').ActiveOverlayAcPowerScheme
"  modo de energia: $(if ($ov -eq $ModoMaximo) { 'Melhor desempenho' } elseif (-not $ov -or $ov -match '^[0-]+$') { 'Equilibrado' } else { $ov }) · $(if (NaTomada) { 'na tomada' } else { 'NA BATERIA' })"
$gm = (Get-ItemProperty 'HKCU:\Software\Microsoft\GameBar').AutoGameModeEnabled; $dvr = (Get-ItemProperty 'HKCU:\System\GameConfigStore').GameDVR_Enabled
"  Modo de Jogo: $(if ($gm -eq 0) { 'desligado' } else { 'ligado' }) · gravação em segundo plano: $(if ($dvr -eq 0) { 'desligada' } else { 'ligada' })"
Get-CimInstance Win32_VideoController | ForEach-Object { "  vídeo: $($_.Name)" }
$semGpu = @($Jogos | Where-Object { (Test-Path $_) -and ((Get-ItemProperty -Path $ChaveGpu -Name $_).$_ -notmatch 'GpuPreference=2') } | ForEach-Object { [IO.Path]::GetFileNameWithoutExtension($_) })
"  jogos na placa NVIDIA: $(if ($semGpu) { 'faltam ' + ($semGpu -join ', ') + ' (o -Ligar ajusta)' } else { 'todos' })"
$mic = @(MicrofoneEmUso); if ($mic) { "  microfone em uso por: $($mic -join ', ') (com isso o -Ligar se recusa a rodar)" }
''; 'Para ligar: -Ligar (leve) · -Ligar -Tudo (fecha navegador e VS Code) · -Admin junto pausa serviços · -Desligar devolve tudo.'
