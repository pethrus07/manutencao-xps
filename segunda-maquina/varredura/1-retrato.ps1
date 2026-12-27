# 1-retrato.ps1 - so leitura. Roda na segunda maquina via SSH (PowerShell 5.1).
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$ErrorActionPreference = 'SilentlyContinue'

'=== SISTEMA ==='
$os = Get-CimInstance Win32_OperatingSystem
$cs = Get-CimInstance Win32_ComputerSystem
$cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
$bios = Get-CimInstance Win32_BIOS
'modelo      : {0} {1}' -f $cs.Manufacturer, $cs.Model
'bios        : {0} ({1})' -f $bios.SMBIOSBIOSVersion, $bios.ReleaseDate.ToString('yyyy-MM-dd')
'windows     : {0} build {1}' -f $os.Caption, $os.BuildNumber
'instalado   : {0}' -f $os.InstallDate.ToString('yyyy-MM-dd')
'ligada ha   : {0:N1} horas' -f ((Get-Date) - $os.LastBootUpTime).TotalHours
'cpu         : {0} ({1} nucleos, {2} threads)' -f $cpu.Name.Trim(), $cpu.NumberOfCores, $cpu.NumberOfLogicalProcessors
'carga cpu   : {0}%' -f $cpu.LoadPercentage
'ram         : {0:N1} GB total, {1:N1} GB livre' -f ($os.TotalVisibleMemorySize / 1MB), ($os.FreePhysicalMemory / 1MB)
'pentes ram  : ' + ((Get-CimInstance Win32_PhysicalMemory | ForEach-Object { '{0:N0} GB {1} MHz ({2})' -f ($_.Capacity / 1GB), $_.Speed, $_.DeviceLocator }) -join ' | ')
'arq. pagina : {0:N1} GB em uso de {1:N1} GB' -f ((Get-CimInstance Win32_PageFileUsage | Measure-Object CurrentUsage -Sum).Sum / 1KB), ((Get-CimInstance Win32_PageFileUsage | Measure-Object AllocatedBaseSize -Sum).Sum / 1KB)
'firmware    : ' + $env:firmware_type
'boot seguro : ' + (Confirm-SecureBootUEFI)

''
'=== DISCOS ==='
Get-PhysicalDisk | ForEach-Object { '{0} | {1} | {2} | {3:N0} GB | saude {4} | desgaste {5}' -f $_.FriendlyName, $_.MediaType, $_.BusType, ($_.Size / 1GB), $_.HealthStatus, ((Get-StorageReliabilityCounter -PhysicalDisk $_).Wear) }
Get-Partition | Sort-Object DiskNumber, PartitionNumber | ForEach-Object { 'disco {0} particao {1} | {2} | {3:N1} GB | letra {4}' -f $_.DiskNumber, $_.PartitionNumber, $_.Type, ($_.Size / 1GB), $_.DriveLetter }
Get-Volume | Where-Object { $_.DriveLetter } | ForEach-Object { 'volume {0}: {1} | {2:N1} GB | livre {3:N1} GB ({4:N0}%)' -f $_.DriveLetter, $_.FileSystem, ($_.Size / 1GB), ($_.SizeRemaining / 1GB), (100 * $_.SizeRemaining / $_.Size) }
'--- cifragem ---'
Get-BitLockerVolume | ForEach-Object { '{0} | protecao {1} | estado {2} | {3}% | protetores: {4}' -f $_.MountPoint, $_.ProtectionStatus, $_.VolumeStatus, $_.EncryptionPercentage, (($_.KeyProtector | ForEach-Object { $_.KeyProtectorType }) -join ', ') }

''
'=== QUEM USA A MAQUINA AGORA ==='
'--- memoria (top 12) ---'
Get-Process | Group-Object ProcessName | ForEach-Object { [pscustomobject]@{ Nome = $_.Name; Qtd = $_.Count; MB = [math]::Round(($_.Group | Measure-Object WorkingSet64 -Sum).Sum / 1MB) } } | Sort-Object MB -Descending | Select-Object -First 12 | ForEach-Object { '{0,-34} x{1,-3} {2,6} MB' -f $_.Nome, $_.Qtd, $_.MB }
'--- cpu em 3 segundos (top 8) ---'
$a = Get-Process | Select-Object Id, ProcessName, CPU
Start-Sleep -Seconds 3
$b = Get-Process | Select-Object Id, ProcessName, CPU
$nuc = [Environment]::ProcessorCount
$b | ForEach-Object { $x = $_; $y = $a | Where-Object { $_.Id -eq $x.Id } | Select-Object -First 1; if ($y -and $x.CPU -ne $null) { [pscustomobject]@{ Nome = $x.ProcessName; Pct = [math]::Round(100 * ($x.CPU - $y.CPU) / 3 / $nuc, 1) } } } | Group-Object Nome | ForEach-Object { [pscustomobject]@{ Nome = $_.Name; Pct = ($_.Group | Measure-Object Pct -Sum).Sum } } | Sort-Object Pct -Descending | Select-Object -First 8 | ForEach-Object { '{0,-34} {1,5}%' -f $_.Nome, $_.Pct }
'--- disco agora ---'
$d = Get-CimInstance Win32_PerfFormattedData_PerfDisk_PhysicalDisk -Filter "Name='_Total'"
'tempo de disco {0}% | fila {1} | leitura {2:N1} MB/s | escrita {3:N1} MB/s' -f $d.PercentDiskTime, $d.CurrentDiskQueueLength, ($d.DiskReadBytesPersec / 1MB), ($d.DiskWriteBytesPersec / 1MB)

''
'=== O QUE SOBE COM O WINDOWS ==='
Get-CimInstance Win32_StartupCommand | ForEach-Object { '{0} | {1}' -f $_.Name, $_.Location }
'--- antivirus ---'
$mp = Get-MpComputerStatus
'defender tempo real {0} | ultima varredura rapida {1} | varredura em curso: {2}' -f $mp.RealTimeProtectionEnabled, $mp.QuickScanEndTime, (Get-Process MsMpEng | ForEach-Object { '{0:N0} MB' -f ($_.WorkingSet64 / 1MB) })
Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct | ForEach-Object { 'antivirus registrado: ' + $_.displayName }

''
'=== FERRAMENTAS ==='
foreach ($f in 'git', 'node', 'python', 'py', 'code', 'pwsh', 'docker', 'wsl', 'gh', 'winget') {
    $c = Get-Command $f -ErrorAction SilentlyContinue
    '{0,-8} {1}' -f $f, $(if ($c) { $c.Source } else { 'nao tem' })
}
'--- energia ---'
(powercfg /getactivescheme)
'bateria: ' + ((Get-CimInstance Win32_Battery | ForEach-Object { '{0}% status {1}' -f $_.EstimatedChargeRemaining, $_.BatteryStatus }) -join ' | ')
