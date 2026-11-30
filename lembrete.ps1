# lembrete.ps1: mostra uma notificação do Windows (toast) com título, texto e, se houver, um link
# que abre ao clicar. Feito para tarefa agendada de uso único, via rodar-escondido.vbs:
#   wscript.exe rodar-escondido.vbs powershell.exe -NoProfile -ExecutionPolicy Bypass -File lembrete.ps1 -Titulo "..." -Texto "..." -Link "https://..."
# Roda no Windows PowerShell 5.1 (powershell.exe), que carrega as classes WinRT de notificação.
param(
  [Parameter(Mandatory)] [string] $Titulo,
  [Parameter(Mandatory)] [string] $Texto,
  [string] $Link = ""
)
[Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
[Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime] | Out-Null

$esc = { param($s) [System.Security.SecurityElement]::Escape($s) }
$ativa = if ($Link) { " activationType=`"protocol`" launch=`"$(& $esc $Link)`"" } else { "" }
$botao = if ($Link) { "<actions><action content=`"Abrir a sala`" activationType=`"protocol`" arguments=`"$(& $esc $Link)`"/></actions>" } else { "" }
$xml = @"
<toast scenario="reminder"$ativa>
  <visual><binding template="ToastGeneric">
    <text>$(& $esc $Titulo)</text>
    <text>$(& $esc $Texto)</text>
  </binding></visual>
  $botao
  <audio src="ms-winsoundevent:Notification.Reminder"/>
</toast>
"@
$doc = New-Object Windows.Data.Xml.Dom.XmlDocument
$doc.LoadXml($xml)
# AppId do próprio Windows PowerShell: já registrado no sistema, então o toast aparece sem instalar nada
$app = '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe'
[Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($app).Show([Windows.UI.Notifications.ToastNotification]::new($doc))
