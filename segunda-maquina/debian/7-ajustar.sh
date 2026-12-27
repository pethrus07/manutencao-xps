#!/bin/sh
# Deixa a segunda maquina (Debian 13) pronta como servidor da casa. Pode rodar de novo sem estragar nada.
# Uso: sh 7-ajustar.sh <versao do node> "<nome do git>" "<email do git>"
NODE_V="$1"; GIT_NOME="$2"; GIT_EMAIL="$3"
export DEBIAN_FRONTEND=noninteractive
passo() { echo ""; echo "=== $1 ==="; }

passo "0. esperando o instalador de pacotes ficar livre"
while pgrep -x apt-get >/dev/null || pgrep -x dpkg >/dev/null; do sleep 5; done
echo "livre"

passo "1. limpando as sobras do instalador"
sudo sed -i '/^deb cdrom:/d' /etc/apt/sources.list
sudo rm -f /etc/apt/apt.conf.d/00CDMountPoint /etc/apt/apt.conf.d/00IgnoreTimeConflict /etc/apt/apt.conf.d/00NoMountCDROM /etc/apt/apt.conf.d/00trustcdrom
sudo apt-get update -qq && echo "fontes de pacote: ok"

passo "2. pacotes de base"
sudo apt-get -y -qq upgrade
sudo apt-get install -y -qq docker.io docker-compose gh python3-venv python3-pip pipx build-essential tmux jq unzip zip rsync ffmpeg ca-certificates gnupg xz-utils iw ufw unattended-upgrades sqlite3 ripgrep fd-find tree ncdu lm-sensors smartmontools mokutil
sudo usermod -aG docker olive
sudo systemctl enable --now docker >/dev/null 2>&1

passo "3. Node $NODE_V (pacote oficial, conferido pelo hash publicado)"
if [ "$(node -v 2>/dev/null)" = "v$NODE_V" ]; then
  echo "ja instalado"
else
  cd /tmp
  arq="node-v$NODE_V-linux-x64.tar.xz"
  curl -fsSLO "https://nodejs.org/dist/v$NODE_V/$arq"
  curl -fsSL "https://nodejs.org/dist/v$NODE_V/SHASUMS256.txt" -o SHASUMS256.txt
  if grep " $arq\$" SHASUMS256.txt | sha256sum -c - ; then
    sudo tar -xJf "$arq" -C /usr/local --strip-components=1 --no-same-owner
    rm -f "$arq" SHASUMS256.txt
  else
    echo "ERRO: o pacote do Node nao confere com o hash publicado. Nao instalei."
  fi
fi

passo "4. gerenciador de Python (uv) e Python 3.14"
pipx ensurepath >/dev/null 2>&1
export PATH="$HOME/.local/bin:$PATH"
command -v uv >/dev/null 2>&1 || pipx install uv >/dev/null 2>&1
uv python install 3.14 >/dev/null 2>&1 && echo "python 3.14 pelo uv: ok"

passo "5. firewall: so a rede local entra, e so no SSH"
sudo ufw --force reset >/dev/null 2>&1
sudo ufw default deny incoming >/dev/null
sudo ufw default allow outgoing >/dev/null
sudo ufw allow from 192.168.1.0/24 to any port 22 proto tcp >/dev/null
sudo ufw allow from 192.168.1.0/24 to any port 5353 proto udp >/dev/null
sudo ufw --force enable >/dev/null
sudo ufw status | sed 's/^/  /'

passo "6. atualizacoes de seguranca sozinhas"
printf 'APT::Periodic::Update-Package-Lists "1";\nAPT::Periodic::Unattended-Upgrade "1";\n' | sudo tee /etc/apt/apt.conf.d/20auto-upgrades >/dev/null
systemctl is-enabled unattended-upgrades

passo "7. nunca dormir"
sudo systemctl mask sleep.target suspend.target hibernate.target hybrid-sleep.target >/dev/null 2>&1
echo "suspensao e hibernacao: desligadas"

passo "8. Wi-Fi sem economia de energia (evita atraso no SSH)"
sudo tee /etc/network/if-up.d/wifi-sem-economia >/dev/null <<'EOF'
#!/bin/sh
case "$IFACE" in wl*) /usr/sbin/iw dev "$IFACE" set power_save off 2>/dev/null || true ;; esac
EOF
sudo chmod 755 /etc/network/if-up.d/wifi-sem-economia
for i in $(ls /sys/class/net | grep '^wl'); do sudo iw dev "$i" set power_save off; echo "  $i: $(iw dev "$i" get power_save)"; done

passo "9. bateria: carregar so ate 60% (ela fica sempre na tomada)"
if [ -w /sys/class/power_supply/BAT0/charge_control_end_threshold ] || sudo test -e /sys/class/power_supply/BAT0/charge_control_end_threshold; then
  sudo tee /etc/systemd/system/bateria-limite.service >/dev/null <<'EOF'
[Unit]
Description=Limita a carga da bateria a 60 por cento
After=multi-user.target

[Service]
Type=oneshot
ExecStart=/bin/sh -c 'echo 60 > /sys/class/power_supply/BAT0/charge_control_end_threshold'

[Install]
WantedBy=multi-user.target
EOF
  sudo systemctl daemon-reload
  sudo systemctl enable --now bateria-limite.service >/dev/null 2>&1
  echo "  limite agora: $(cat /sys/class/power_supply/BAT0/charge_control_end_threshold)%"
else
  echo "  esta maquina nao deixa controlar o limite"
fi

passo "10. tela apaga sozinha em 1 minuto e ruido da placa de rede calado (vale no proximo boot)"
sudo sed -i 's/^GRUB_CMDLINE_LINUX_DEFAULT=.*/GRUB_CMDLINE_LINUX_DEFAULT="quiet pci=noaer consoleblank=60"/' /etc/default/grub
sudo update-grub >/dev/null 2>&1
grep '^GRUB_CMDLINE_LINUX_DEFAULT' /etc/default/grub

passo "11. git e pastas"
[ -n "$GIT_NOME" ] && git config --global user.name "$GIT_NOME"
[ -n "$GIT_EMAIL" ] && git config --global user.email "$GIT_EMAIL"
git config --global init.defaultBranch main
git config --global pull.rebase true
mkdir -p "$HOME/Projetos" "$HOME/registros"
echo "git: $(git config --global user.name) | pastas: ~/Projetos e ~/registros"

passo "12. conferencia"
for f in git curl node npm python3 uv docker gh tmux jq ffmpeg gcc rg sqlite3; do
  if command -v $f >/dev/null 2>&1; then printf '  %-8s %s\n' "$f" "$($f --version 2>/dev/null | head -1)"; else printf '  %-8s FALTA\n' "$f"; fi
done
echo "  docker ativo: $(systemctl is-active docker) | funciona sem sudo depois de novo login: grupo $(id -nG olive | tr ' ' '\n' | grep -c '^docker$')"
echo "  python do uv: $(uv python list --only-installed 2>/dev/null | head -1 | awk '{print $1}')"
free -m | awk '/^Mem/ {printf "  memoria em uso: %d MB de %d MB\n", $3, $2}'
df -h / | awk 'NR==2 {print "  disco livre: " $4}'
echo ""
echo "AJUSTE-CONCLUIDO"
