# 4-preparar-debian.ps1 - roda na segunda maquina (Windows, PowerShell 5.1, administrador), via SSH.
# Prepara o instalador do Debian para subir do proprio disco. NAO reinicia.
# Fases: A = baixar e conferir (nao muda nada); B = mexe no disco (apaga a particao de recuperacao
# do Windows e monta o instalador); a entrada de boot vale so para o proximo reinicio.
param(
    [Parameter(Mandatory = $true)][string]$Fase,
    [string]$IsoNome = 'debian-13.8.0-amd64-netinst.iso',
    [string]$IsoSha = '',
    [string]$KernelSha = '',
    [string]$InitrdSha = '',
    [string]$LogHost = '192.168.1.3',
    [int]$LogPort = 5514
)
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$tmp = 'C:\Users\olive\AppData\Local\Temp\xps\debian'
New-Item -ItemType Directory -Force $tmp | Out-Null
$iso = Join-Path $tmp $IsoNome
$kern = Join-Path $tmp 'vmlinuz'
$init = Join-Path $tmp 'initrd.gz'

function Confere($arq, $esperado, $nome) {
    $h = (Get-FileHash -Path $arq -Algorithm SHA256).Hash.ToLower()
    if ($h -ne $esperado.ToLower()) { throw "$nome NAO confere com o hash oficial ($h)" }
    Write-Host ("  ok: {0} confere ({1:N1} MB)" -f $nome, ((Get-Item $arq).Length / 1MB))
}

if ($Fase -eq 'A') {
    Write-Host 'A1. baixando a imagem de instalacao (758 MB)...'
    if (-not (Test-Path $iso) -or (Get-FileHash $iso -Algorithm SHA256).Hash.ToLower() -ne $IsoSha.ToLower()) {
        & curl.exe -L --fail --silent --show-error --retry 5 --retry-delay 5 -C - -o $iso "https://cdimage.debian.org/debian-cd/current/amd64/iso-cd/$IsoNome"
        if ($LASTEXITCODE -ne 0) { throw "download da imagem falhou (curl $LASTEXITCODE)" }
    }
    Confere $iso $IsoSha 'imagem netinst'
    Write-Host 'A2. baixando o nucleo e o disco inicial do instalador por disco...'
    $base = 'https://deb.debian.org/debian/dists/stable/main/installer-amd64/current/images/hd-media'
    & curl.exe -L --fail --silent --show-error --retry 5 -o $kern "$base/vmlinuz"
    & curl.exe -L --fail --silent --show-error --retry 5 -o $init "$base/initrd.gz"
    Confere $kern $KernelSha 'vmlinuz'
    Confere $init $InitrdSha 'initrd.gz'
    Write-Host ('A3. livre no C depois dos downloads: {0:N1} GB' -f ((Get-PSDrive C).Free / 1GB))
    Write-Host 'FASE A CONCLUIDA'
    return
}

if ($Fase -eq 'B') {
    foreach ($f in $iso, $kern, $init, (Join-Path $tmp 'preseed.modelo.cfg')) { if (-not (Test-Path $f)) { throw "falta $f (rode a fase A e envie o modelo)" } }
    Confere $iso $IsoSha 'imagem netinst'

    Write-Host 'B1. particao de recuperacao do Windows vira a particao do instalador...'
    $rec = Get-Partition -DiskNumber 0 | Where-Object { $_.GptType -eq '{de94bba4-06d1-4d40-a16a-bfd50179d6ac}' }
    $ja = Get-Volume | Where-Object { $_.FileSystemLabel -eq 'DINST' }
    if ($ja) {
        Write-Host '  a particao DINST ja existe, reaproveitando'
    } else {
        if (-not $rec) { throw 'nao achei a particao de recuperacao' }
        if ($rec.Size -lt 850MB -and $rec.Size -lt ((Get-Item $iso).Length + 40MB)) { throw 'a particao de recuperacao e menor que a imagem' }
        & reagentc /disable | Out-Null
        Remove-Partition -DiskNumber 0 -PartitionNumber $rec.PartitionNumber -Confirm:$false
        $nova = New-Partition -DiskNumber 0 -UseMaximumSize -GptType '{ebd0a0a2-b9e5-4433-87c0-68b6b72699c7}'
        Format-Volume -Partition $nova -FileSystem FAT32 -NewFileSystemLabel 'DINST' -Confirm:$false | Out-Null
    }
    $pd = Get-Partition -DiskNumber 0 | Where-Object { (Get-Volume -Partition $_ -ErrorAction SilentlyContinue).FileSystemLabel -eq 'DINST' }
    if (-not $pd.DriveLetter) { Set-Partition -DiskNumber 0 -PartitionNumber $pd.PartitionNumber -NewDriveLetter T }
    $T = ((Get-Partition -DiskNumber 0 -PartitionNumber $pd.PartitionNumber).DriveLetter) + ':'
    Write-Host ("  particao do instalador em {0} ({1:N0} MB)" -f $T, ($pd.Size / 1MB))

    Write-Host 'B2. copiando a imagem para a particao do instalador...'
    Copy-Item -Path $iso -Destination (Join-Path $T $IsoNome) -Force
    Confere (Join-Path $T $IsoNome) $IsoSha 'imagem na particao'

    Write-Host 'B3. montando a particao de boot e copiando os binarios assinados...'
    if (-not (Test-Path 'S:\EFI')) { & mountvol S: /S | Out-Null }
    if (-not (Test-Path 'S:\EFI\Microsoft')) { throw 'a particao de boot nao montou em S:' }
    New-Item -ItemType Directory -Force 'S:\EFI\dinst', 'S:\EFI\debian', 'S:\boot\grub', 'S:\dinst', 'S:\.disk' | Out-Null
    $img = Mount-DiskImage -ImagePath $iso -PassThru
    $L = ($img | Get-Volume).DriveLetter + ':'
    Copy-Item "$L\EFI\boot\bootx64.efi" 'S:\EFI\dinst\shimx64.efi' -Force
    Copy-Item "$L\EFI\boot\grubx64.efi" 'S:\EFI\dinst\grubx64.efi' -Force
    if (Test-Path "$L\EFI\boot\mmx64.efi") { Copy-Item "$L\EFI\boot\mmx64.efi" 'S:\EFI\dinst\mmx64.efi' -Force }
    $info = Get-Content "$L\.disk\info" -ErrorAction SilentlyContinue
    $fw = @(Get-ChildItem "$L\firmware" -Filter '*realtek*' -ErrorAction SilentlyContinue | ForEach-Object { $_.Name })
    Write-Host ('  firmware da placa de rede na imagem: ' + $(if ($fw.Count) { $fw -join ', ' } else { 'NAO ACHEI firmware-realtek' }))
    $ks = Get-AuthenticodeSignature $kern
    Write-Host ('  nucleo do instalador: assinatura de ' + $(if ($ks.SignerCertificate) { $ks.SignerCertificate.Subject -replace ',.*', '' } else { 'NENHUMA' }))
    Dismount-DiskImage -ImagePath $iso | Out-Null
    Write-Host ('  imagem: ' + $info)
    foreach ($b in 'shimx64.efi', 'grubx64.efi') {
        $s = Get-AuthenticodeSignature "S:\EFI\dinst\$b"
        Write-Host ('  {0}: assinatura {1} | {2}' -f $b, $s.Status, ($s.SignerCertificate.Subject -replace ',.*', ''))
    }
    Copy-Item $kern 'S:\dinst\vmlinuz' -Force

    Write-Host 'B4. levando a rede Wi-Fi atual para o instalador (o valor nao e exibido)...'
    $perfilAtual = ((netsh wlan show interfaces) | Select-String -Pattern '^\s*(Perfil|Profile)\s*:\s*(.+)$' | Select-Object -First 1).Matches.Groups[2].Value.Trim()
    if (-not $perfilAtual) { throw 'nao achei o perfil de Wi-Fi em uso' }
    $xmlDir = Join-Path $tmp 'wifi'
    New-Item -ItemType Directory -Force $xmlDir | Out-Null
    & netsh wlan export profile name="$perfilAtual" key=clear folder="$xmlDir" | Out-Null
    $xmlArq = Get-ChildItem $xmlDir -Filter *.xml | Select-Object -First 1
    if (-not $xmlArq) { throw 'nao consegui exportar o perfil de Wi-Fi' }
    [xml]$x = Get-Content $xmlArq.FullName -Raw -Encoding UTF8
    $essid = $x.WLANProfile.SSIDConfig.SSID.name
    $psk = $x.WLANProfile.MSM.security.sharedKey.keyMaterial
    $aut = $x.WLANProfile.MSM.security.authEncryption.authentication
    Remove-Item $xmlDir -Recurse -Force
    if (-not $essid -or -not $psk) { throw 'o perfil de Wi-Fi veio sem nome ou sem chave' }
    Write-Host ("  rede: {0} | autenticacao {1} | chave com {2} caracteres" -f $essid, $aut, $psk.Length)
    $modelo = Get-Content (Join-Path $tmp 'preseed.modelo.cfg') -Raw -Encoding UTF8
    $pre = $modelo.Replace('@@ESSID@@', $essid).Replace('@@PSK@@', $psk)
    $psk = $null
    $dirCpio = Join-Path $tmp 'cpio'
    Remove-Item $dirCpio -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force $dirCpio | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $dirCpio 'preseed.cfg'), ($pre -replace "`r`n", "`n"), (New-Object System.Text.UTF8Encoding $false))
    $pre = $null
    Push-Location $dirCpio
    & tar.exe --format=newc -czf (Join-Path $tmp 'extra.cpio.gz') preseed.cfg
    Pop-Location
    if ($LASTEXITCODE -ne 0) { throw 'tar nao conseguiu montar o arquivo do preseed' }
    Remove-Item $dirCpio -Recurse -Force
    # disco inicial final = original + arquivo extra com o preseed na raiz
    $saida = [System.IO.File]::Create('S:\dinst\initrd.gz')
    foreach ($parte in $init, (Join-Path $tmp 'extra.cpio.gz')) {
        $bytes = [System.IO.File]::ReadAllBytes($parte)
        $saida.Write($bytes, 0, $bytes.Length)
    }
    $saida.Close()
    Remove-Item (Join-Path $tmp 'extra.cpio.gz') -Force
    Write-Host ('  disco inicial com preseed: {0:N1} MB' -f ((Get-Item 'S:\dinst\initrd.gz').Length / 1MB))

    Write-Host 'B5. configuracao do carregador...'
    $grub = @"
set timeout=5
set default=0
search --no-floppy --file --set=root /dinst/vmlinuz
menuentry "Debian 13 - instalacao automatica (APAGA O DISCO)" {
    linux /dinst/vmlinuz auto=true priority=critical locale=pt_BR.UTF-8 keymap=br log_host=$LogHost log_port=$LogPort ---
    initrd /dinst/initrd.gz
}
"@
    foreach ($dest in 'S:\EFI\dinst\grub.cfg', 'S:\EFI\debian\grub.cfg', 'S:\boot\grub\grub.cfg') {
        [System.IO.File]::WriteAllText($dest, ($grub -replace "`r`n", "`n"), (New-Object System.Text.ASCIIEncoding))
    }
    [System.IO.File]::WriteAllText('S:\.disk\info', "instalador da segunda maquina`n", (New-Object System.Text.ASCIIEncoding))
    Write-Host ('  livre na particao de boot: {0:N0} MB' -f ((Get-Volume -DriveLetter S).SizeRemaining / 1MB))

    Write-Host 'B6. entrada de boot para o proximo reinicio...'
    $antiga = (bcdedit /enum firmware) -join "`n"
    $m = [regex]::Matches($antiga, '(?s)(\{[0-9a-f\-]{36}\})(?:(?!\{[0-9a-f\-]{36}\}).)*?Debian instalador')
    if ($m.Count) { $guid = $m[0].Groups[1].Value; Write-Host '  entrada ja existia, reaproveitando' }
    else {
        $out = (bcdedit /copy '{bootmgr}' /d 'Debian instalador') -join ' '
        $guid = [regex]::Match($out, '\{[0-9a-f\-]{36}\}').Value
        if (-not $guid) { throw "bcdedit nao criou a entrada: $out" }
    }
    & bcdedit /set $guid path '\EFI\dinst\shimx64.efi' | Out-Null
    & bcdedit /set '{fwbootmgr}' bootsequence $guid | Out-Null
    Write-Host ('  entrada ' + $guid + ' aponta para \EFI\dinst\shimx64.efi e sobe uma vez no proximo reinicio')
    Write-Host 'FASE B CONCLUIDA. Falta so reiniciar.'
    return
}

throw "fase desconhecida: $Fase"
