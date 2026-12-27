# abrir-porta.ps1
# Roda UMA vez na segunda maquina, em PowerShell como Administrador.
# Deixa o XPS entrar por SSH com chave (sem senha). Nao apaga nem move nada.
# Texto sem acento de proposito: o arquivo e lido pela rede e pelo PowerShell 5.1.

$ErrorActionPreference = 'Stop'
$chave = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJNoAjn7NJMDzym7E3uk80azoKODGN/VtVa1QkWkVR09 xps-para-segunda-maquina'

$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$ehAdmin = (New-Object Security.Principal.WindowsPrincipal $id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $ehAdmin) {
    Write-Host 'ERRO: abra o PowerShell como Administrador e rode de novo.' -ForegroundColor Red
    return
}

Write-Host '1/6 Instalando o servidor OpenSSH (pode levar alguns minutos)...'
$cap = Get-WindowsCapability -Online -Name 'OpenSSH.Server*' | Select-Object -First 1
if (-not $cap) {
    Write-Host 'ERRO: este Windows nao oferece o OpenSSH Server. Avise o Claude.' -ForegroundColor Red
    return
}
if ($cap.State -ne 'Installed') {
    Add-WindowsCapability -Online -Name $cap.Name | Out-Null
}

Write-Host '2/6 Ligando o servico e deixando automatico...'
Set-Service -Name sshd -StartupType Automatic
Start-Service sshd

Write-Host '3/6 Liberando a porta 22 so para a rede local...'
Get-NetFirewallRule -Name 'OpenSSH-Server-In-TCP', 'sshd-rede-local' -ErrorAction SilentlyContinue | Remove-NetFirewallRule
New-NetFirewallRule -Name 'sshd-rede-local' -DisplayName 'OpenSSH (so rede local)' -Direction Inbound `
    -Protocol TCP -LocalPort 22 -Action Allow -Profile Any -RemoteAddress LocalSubnet | Out-Null

Write-Host '4/6 Gravando a chave do XPS e desligando a entrada por senha...'
$arq = 'C:\ProgramData\ssh\administrators_authorized_keys'
Set-Content -Path $arq -Value $chave -Encoding ascii
# S-1-5-32-544 = grupo Administradores, S-1-5-18 = SYSTEM (por SID, funciona em qualquer idioma)
icacls $arq /inheritance:r /grant '*S-1-5-32-544:F' /grant '*S-1-5-18:F' | Out-Null

$cfg = 'C:\ProgramData\ssh\sshd_config'
$linhas = Get-Content $cfg
$linhas = $linhas | Where-Object { $_ -notmatch '^\s*#?\s*(PasswordAuthentication|PubkeyAuthentication)\b' }
$linhas = @('PubkeyAuthentication yes', 'PasswordAuthentication no') + $linhas
Set-Content -Path $cfg -Value $linhas -Encoding ascii

New-Item -Path 'HKLM:\SOFTWARE\OpenSSH' -Force | Out-Null
New-ItemProperty -Path 'HKLM:\SOFTWARE\OpenSSH' -Name DefaultShell -PropertyType String -Force `
    -Value 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe' | Out-Null
Restart-Service sshd

Write-Host '5/6 Na tomada: nao dormir, nao hibernar e nao suspender ao fechar a tampa...'
powercfg /change standby-timeout-ac 0
powercfg /change hibernate-timeout-ac 0
powercfg /setacvalueindex SCHEME_CURRENT SUB_BUTTONS LIDACTION 0
powercfg /setactive SCHEME_CURRENT

Write-Host '6/6 Pronto. Passe estas linhas para o Claude:' -ForegroundColor Green
$usuario = $env:USERNAME
$ips = (Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -notmatch '^(127|169)' }).IPAddress -join ', '
Write-Host ('usuario : ' + $usuario)
Write-Host ('maquina : ' + $env:COMPUTERNAME)
Write-Host ('ip      : ' + $ips)
Write-Host ('sshd    : ' + (Get-Service sshd).Status)
