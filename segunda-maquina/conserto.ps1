# conserto.ps1 - roda na segunda maquina, PowerShell como Administrador.
# Decifra SO a particao pequena do instalador (o Windows cifrou sozinho), confere a imagem
# e reinicia no instalador do Debian. Texto sem acento de proposito.
$ErrorActionPreference = 'Stop'
$id = [Security.Principal.WindowsIdentity]::GetCurrent()
if (-not (New-Object Security.Principal.WindowsPrincipal $id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host 'ERRO: abra o PowerShell como Administrador e rode de novo.' -ForegroundColor Red
    return
}

Write-Host '1/5 Impedindo o Windows de cifrar particao nova...' -ForegroundColor Cyan
# reg.exe nao apaga nada: so cria o valor. Se falhar, segue (este passo e so uma protecao a mais).
try { & reg.exe add 'HKLM\SYSTEM\CurrentControlSet\Control\BitLocker' /v PreventDeviceEncryption /t REG_DWORD /d 1 /f 2>&1 | Out-Null } catch { Write-Host '  (nao deu para gravar a protecao, seguindo)' }

Write-Host '2/5 Achando a particao do instalador (a ultima do disco)...' -ForegroundColor Cyan
$p = Get-Partition -DiskNumber 0 | Sort-Object Offset | Select-Object -Last 1
if ($p.Size -gt 2GB) { Write-Host 'ERRO: a ultima particao nao e a do instalador. Avise o Claude.' -ForegroundColor Red; return }
if (-not $p.DriveLetter) {
    Set-Partition -DiskNumber 0 -PartitionNumber $p.PartitionNumber -NewDriveLetter T
    $p = Get-Partition -DiskNumber 0 -PartitionNumber $p.PartitionNumber
}
$T = $p.DriveLetter + ':'
Write-Host ('  particao ' + $T + ' com ' + [math]::Round($p.Size / 1MB) + ' MB')

Write-Host '3/5 Decifrando essa particao (so ela; o disco C fica como esta)...' -ForegroundColor Cyan
$v = Get-BitLockerVolume -MountPoint $T
if ($v.LockStatus -eq 'Locked') { Write-Host 'ERRO: a particao esta trancada pelo BitLocker. Avise o Claude.' -ForegroundColor Red; return }
if ($v.VolumeStatus -ne 'FullyDecrypted') { Disable-BitLocker -MountPoint $T | Out-Null }
$n = 0
do {
    Start-Sleep -Seconds 5
    $v = Get-BitLockerVolume -MountPoint $T
    Write-Host ('  ' + $v.VolumeStatus + ' - ainda cifrado: ' + $v.EncryptionPercentage + '%')
    $n++
} while ($v.VolumeStatus -ne 'FullyDecrypted' -and $n -lt 120)
if ($v.VolumeStatus -ne 'FullyDecrypted') { Write-Host 'ERRO: nao terminou de decifrar. Avise o Claude.' -ForegroundColor Red; return }

Write-Host '4/5 Conferindo a imagem do Debian...' -ForegroundColor Cyan
$iso = Get-ChildItem ($T + '\') -Filter *.iso | Select-Object -First 1
if (-not $iso) { Write-Host 'ERRO: a imagem nao esta na particao. Avise o Claude.' -ForegroundColor Red; return }
$h = (Get-FileHash $iso.FullName -Algorithm SHA256).Hash.ToLower()
if ($h -ne '3770c7a54890f7574a68a8b402e553806a81d6bccfb379554caad3a9a857931e') { Write-Host 'ERRO: a imagem nao confere. Avise o Claude.' -ForegroundColor Red; return }
Write-Host ('  ok: ' + $iso.Name + ' confere')
$fs = [IO.File]::Open('\\.\' + $T, 'Open', 'Read', 'ReadWrite')
$buf = New-Object byte[] 512
[void]$fs.Read($buf, 0, 512)
$fs.Close()
$tipo = [Text.Encoding]::ASCII.GetString($buf, 3, 8)
Write-Host ('  setor de boot da particao: [' + $tipo + ']')
if ($tipo -match 'FVE') { Write-Host 'ERRO: a particao ainda aparece cifrada. Avise o Claude.' -ForegroundColor Red; return }

Write-Host '5/5 Conferindo a ordem de boot e reiniciando no instalador...' -ForegroundColor Cyan
$lista = (bcdedit /enum firmware) -join "`n"
$m = [regex]::Match($lista, '(\{[0-9a-f\-]{36}\})[^\{]*?Debian instalador')
if (-not $m.Success) { Write-Host 'ERRO: a entrada do instalador sumiu. Avise o Claude.' -ForegroundColor Red; return }
bcdedit /set '{fwbootmgr}' displayorder $m.Groups[1].Value /addfirst | Out-Null
Write-Host 'TUDO CERTO. A maquina reinicia em 15 segundos e o instalador segue sozinho.' -ForegroundColor Green
Write-Host 'Dessa vez ele APAGA O DISCO e instala o Debian. Nao precisa fazer mais nada.' -ForegroundColor Green
shutdown /r /t 15 /f
