# abrir-porta-b.ps1  (plano B: sem Windows Update)
# Roda UMA vez na segunda maquina, em PowerShell como Administrador.
# Faz uma limpeza leve, instala o OpenSSH oficial da Microsoft baixado do XPS e
# deixa o XPS entrar por SSH com chave. Nao apaga arquivo seu: so temporarios velhos.
# Texto sem acento de proposito: o arquivo e lido pela rede e pelo PowerShell 5.1.

$ErrorActionPreference = 'Stop'
$origem = 'http://192.168.1.3:8765'
$hashEsperado = 'B67FF8BECD203502190EC42AC7787C24C2CD3325ED7700485FE7A1C83D2A7957'
$chave = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJNoAjn7NJMDzym7E3uk80azoKODGN/VtVa1QkWkVR09 xps-para-segunda-maquina'

$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$ehAdmin = (New-Object Security.Principal.WindowsPrincipal $id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $ehAdmin) {
    Write-Host 'ERRO: abra o PowerShell como Administrador e rode de novo.' -ForegroundColor Red
    return
}

# ---------------------------------------------------------------- 1
Write-Host '1/7 Retrato rapido da maquina...' -ForegroundColor Cyan
$os = Get-CimInstance Win32_OperatingSystem
$c = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='C:'"
Write-Host ('  Windows : ' + $os.Caption + ' ' + $os.Version)
Write-Host ('  RAM     : {0:N1} GB total, {1:N1} GB livre' -f ($os.TotalVisibleMemorySize / 1MB), ($os.FreePhysicalMemory / 1MB))
Write-Host ('  Disco C : {0:N0} GB total, {1:N1} GB livre' -f ($c.Size / 1GB), ($c.FreeSpace / 1GB))
Write-Host ('  Ligada ha {0:N1} horas' -f ((Get-Date) - $os.LastBootUpTime).TotalHours)
Write-Host '  Quem mais usa memoria agora:'
Get-Process | Sort-Object WorkingSet64 -Descending | Select-Object -First 6 | ForEach-Object {
    Write-Host ('    {0,-28} {1,6:N0} MB' -f $_.ProcessName, ($_.WorkingSet64 / 1MB))
}

# ---------------------------------------------------------------- 2
Write-Host '2/7 Limpeza leve e pausa do que disputa o disco...' -ForegroundColor Cyan
# Pausa temporaria: estes servicos voltam sozinhos no proximo boot ou quando forem chamados.
foreach ($s in 'wuauserv', 'UsoSvc', 'BITS', 'DoSvc', 'WSearch', 'SysMain') {
    try { Stop-Service -Name $s -Force -ErrorAction Stop; Write-Host ('  pausado: ' + $s) } catch { }
}
$antes = (Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='C:'").FreeSpace
$limite = (Get-Date).AddDays(-2)
foreach ($pasta in $env:TEMP, 'C:\Windows\Temp') {
    if (Test-Path $pasta) {
        Get-ChildItem -Path $pasta -Force -ErrorAction SilentlyContinue |
            Where-Object { $_.LastWriteTime -lt $limite } |
            ForEach-Object { Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction SilentlyContinue }
    }
}
$depois = (Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='C:'").FreeSpace
Write-Host ('  temporarios com mais de 2 dias apagados: {0:N0} MB liberados' -f (($depois - $antes) / 1MB))

# ---------------------------------------------------------------- 3
Write-Host '3/7 Instalando o OpenSSH (baixado do XPS, sem Windows Update)...' -ForegroundColor Cyan
$servico = Get-Service -Name sshd -ErrorAction SilentlyContinue
$doWindows = Test-Path 'C:\Windows\System32\OpenSSH\sshd.exe'
if ($servico -and $doWindows) {
    Write-Host '  o OpenSSH do proprio Windows ja esta instalado, vou usar esse.'
} else {
    $zip = Join-Path $env:TEMP 'OpenSSH-Win64.zip'
    (New-Object Net.WebClient).DownloadFile("$origem/OpenSSH-Win64.zip", $zip)
    $hash = (Get-FileHash -Path $zip -Algorithm SHA256).Hash
    if ($hash -ne $hashEsperado) {
        Write-Host 'ERRO: o arquivo baixado nao confere com o original. Nada foi instalado.' -ForegroundColor Red
        return
    }
    $destino = 'C:\Program Files\OpenSSH'
    if (Test-Path $destino) { Remove-Item -LiteralPath $destino -Recurse -Force }
    if (Test-Path 'C:\Program Files\OpenSSH-Win64') { Remove-Item -LiteralPath 'C:\Program Files\OpenSSH-Win64' -Recurse -Force }
    Expand-Archive -Path $zip -DestinationPath 'C:\Program Files' -Force
    Rename-Item -Path 'C:\Program Files\OpenSSH-Win64' -NewName 'OpenSSH'
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $destino 'install-sshd.ps1')
}

# ---------------------------------------------------------------- 4
Write-Host '4/7 Ligando o servico e deixando automatico...' -ForegroundColor Cyan
Set-Service -Name sshd -StartupType Automatic
Start-Service sshd
$cfg = 'C:\ProgramData\ssh\sshd_config'
$espera = 0
while (-not (Test-Path $cfg) -and $espera -lt 30) { Start-Sleep -Seconds 1; $espera++ }
if (-not (Test-Path $cfg)) {
    Write-Host 'ERRO: o servico subiu mas nao criou a configuracao. Avise o Claude.' -ForegroundColor Red
    return
}

# ---------------------------------------------------------------- 5
Write-Host '5/7 Liberando a porta 22 so para a rede local...' -ForegroundColor Cyan
Get-NetFirewallRule -Name 'OpenSSH-Server-In-TCP', 'sshd-rede-local' -ErrorAction SilentlyContinue | Remove-NetFirewallRule
New-NetFirewallRule -Name 'sshd-rede-local' -DisplayName 'OpenSSH (so rede local)' -Direction Inbound `
    -Protocol TCP -LocalPort 22 -Action Allow -Profile Any -RemoteAddress LocalSubnet | Out-Null

# ---------------------------------------------------------------- 6
Write-Host '6/7 Gravando a chave do XPS e desligando a entrada por senha...' -ForegroundColor Cyan
$arq = 'C:\ProgramData\ssh\administrators_authorized_keys'
Set-Content -Path $arq -Value $chave -Encoding ascii
# S-1-5-32-544 = grupo Administradores, S-1-5-18 = SYSTEM (por SID, funciona em qualquer idioma)
icacls $arq /inheritance:r /grant '*S-1-5-32-544:F' /grant '*S-1-5-18:F' | Out-Null

$linhas = Get-Content $cfg
$linhas = $linhas | Where-Object { $_ -notmatch '^\s*#?\s*(PasswordAuthentication|PubkeyAuthentication)\b' }
$linhas = @('PubkeyAuthentication yes', 'PasswordAuthentication no') + $linhas
Set-Content -Path $cfg -Value $linhas -Encoding ascii

New-Item -Path 'HKLM:\SOFTWARE\OpenSSH' -Force | Out-Null
New-ItemProperty -Path 'HKLM:\SOFTWARE\OpenSSH' -Name DefaultShell -PropertyType String -Force `
    -Value 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe' | Out-Null
Restart-Service sshd

# ---------------------------------------------------------------- 7
Write-Host '7/7 Na tomada: nao dormir, nao hibernar e nao suspender ao fechar a tampa...' -ForegroundColor Cyan
powercfg /change standby-timeout-ac 0
powercfg /change hibernate-timeout-ac 0
powercfg /setacvalueindex SCHEME_CURRENT SUB_BUTTONS LIDACTION 0
powercfg /setactive SCHEME_CURRENT

Write-Host ''
Write-Host 'PRONTO. O Claude ja consegue entrar. Passe estas linhas para ele:' -ForegroundColor Green
$ips = (Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -notmatch '^(127|169)' }).IPAddress -join ', '
Write-Host ('usuario : ' + $env:USERNAME)
Write-Host ('maquina : ' + $env:COMPUTERNAME)
Write-Host ('ip      : ' + $ips)
Write-Host ('sshd    : ' + (Get-Service sshd).Status)
