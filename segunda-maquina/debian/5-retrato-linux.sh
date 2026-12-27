#!/bin/sh
# Retrato da segunda maquina ja no Debian. So leitura.
echo "=== SISTEMA ==="
echo "nome       : $(hostname)"
echo "debian     : $(cat /etc/debian_version) | nucleo $(uname -r)"
echo "ligada ha  : $(uptime -p)"
echo "hora       : $(date '+%d/%m/%Y %H:%M:%S %Z')"
free -m | awk '/^Mem/ {printf "memoria    : %d MB total, %d MB em uso, %d MB disponivel\n", $2, $3, $7}'
free -m | awk '/^Swap/ {printf "troca      : %d MB total, %d MB em uso\n", $2, $3}'
echo "carga      : $(cut -d' ' -f1-3 /proc/loadavg)"
echo ""
echo "=== DISCO ==="
lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT | sed 's/^/  /'
df -h / /boot/efi 2>/dev/null | sed 's/^/  /'
echo ""
echo "=== REDE ==="
ip -4 -o addr show scope global | awk '{print "  " $2 " " $4}'
echo "  rota padrao: $(ip route | awk '/^default/ {print $3 " via " $5; exit}')"
echo "  permissao do arquivo de rede: $(sudo stat -c '%a %U' /etc/network/interfaces)"
echo "  linhas de wifi no arquivo de rede: $(sudo grep -c 'wpa-' /etc/network/interfaces)"
iw dev 2>/dev/null | awk '/Interface|ssid/ {print "  " $0}'
echo "  sinal: $(awk 'NR==3 {print $3 " (qualidade), " $4 " dBm"}' /proc/net/wireless 2>/dev/null)"
echo ""
echo "=== ACESSO ==="
echo "  senha do usuario: $(sudo passwd -S olive | awk '{print $2}') (L = travada, NP = sem senha, P = com senha)"
echo "  grupos: $(id -nG olive)"
echo "  ssh ativo: $(systemctl is-active ssh) | habilitado: $(systemctl is-enabled ssh)"
echo "  ssh aceita senha: $(sudo sshd -T 2>/dev/null | awk '/^passwordauthentication/ {print $2}')"
echo "  tampa: $(cat /etc/systemd/logind.conf.d/tampa.conf 2>/dev/null | tr '\n' ' ')"
echo ""
echo "=== RUIDO DA PLACA DE REDE NO REGISTRO ==="
echo "  mensagens de erro corrigivel desde o boot: $(sudo dmesg | grep -c 'AER:')"
echo "  tamanho do registro do sistema: $(sudo journalctl --disk-usage 2>/dev/null | awk '{print $(NF-3), $(NF-2)}')"
echo "  linha de boot atual: $(cat /proc/cmdline)"
echo ""
echo "=== BOOT ==="
sudo efibootmgr 2>/dev/null | sed 's/^/  /' | cut -c1-110 | head -12
echo "  boot seguro: $(mokutil --sb-state 2>/dev/null || echo 'mokutil nao instalado')"
echo ""
echo "=== FERRAMENTAS ==="
for f in git curl node python3 docker gh tailscale; do
  if command -v $f >/dev/null 2>&1; then echo "  $f: $($f --version 2>/dev/null | head -1)"; else echo "  $f: nao tem"; fi
done
