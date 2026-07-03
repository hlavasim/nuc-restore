#!/bin/bash
# ============================================================
#  NUC RESTORE — obnova celého systému z Google Drive zálohy
#  Čerstvé Ubuntu → spusť tenhle skript → provede tě vším.
#  Použití:  bash install.sh
# ============================================================
set -e
H="$HOME"
GREEN='\033[0;32m'; YEL='\033[1;33m'; NC='\033[0m'
step(){ echo -e "\n${GREEN}▶ $1${NC}"; }
ask(){ echo -e "${YEL}$1${NC}"; }

echo "=== NUC RESTORE ==="
echo "Obnoví: dashboard, DCA engine, Fio/Garmin sync, portfolio, workbook, secrets — z Google Drive."
read -p "Pokračovat? [Enter] "

step "1/7 Systémové balíčky"
sudo apt-get update -qq
sudo apt-get install -y python3 python3-venv python3-pip rclone git tmux curl ca-certificates
# Tailscale
if ! command -v tailscale >/dev/null; then curl -fsSL https://tailscale.com/install.sh | sh; fi

step "2/7 Připojení Google Drive (rclone)"
if rclone listremotes 2>/dev/null | grep -q '^gdrive:'; then
  echo "  remote 'gdrive' už existuje, přeskakuji."
else
  ask "  Otevře se průvodce rclone. Vytvoř remote:"
  ask "   • jméno: gdrive   • typ: drive (Google Drive)   • client_id/secret: prázdné"
  ask "   • scope: drive.file   • 'Use auto config?': n (headless) → autorizuj přes odkaz na mobilu/PC"
  read -p "  [Enter] spustí rclone config "
  rclone config
fi

step "3/7 Stažení nejnovější zálohy"
LATEST=$(rclone lsf gdrive:NUC-backup/ | grep '^nuc-.*\.tar\.gz$' | sort | tail -1)
[ -z "$LATEST" ] && { echo "❌ Na Drive není žádná záloha (gdrive:NUC-backup/)."; exit 1; }
echo "  → $LATEST"
rclone copy "gdrive:NUC-backup/$LATEST" /tmp/

step "4/7 Obnova dat"
tar xzf "/tmp/$LATEST" -C "$H"
mkdir -p /tmp/nuc-meta && mv "$H/meta/"* /tmp/nuc-meta/ 2>/dev/null || true
rmdir "$H/meta" 2>/dev/null || true
chmod +x "$H/backup/"*.sh "$H/garmin-sync/"*.sh 2>/dev/null || true

step "5/7 Python venv + závislosti"
cd "$H/garmin-sync"
python3 -m venv venv
if [ -f /tmp/nuc-meta/pip-freeze.txt ]; then
  ./venv/bin/pip install -q -r /tmp/nuc-meta/pip-freeze.txt || true
fi
# jistota klíčových balíčků
./venv/bin/pip install -q flask garminconnect fitdecode curl_cffi pillow || true

step "6/7 systemd služby + cron"
if [ -d /tmp/nuc-meta/systemd ]; then
  sudo cp /tmp/nuc-meta/systemd/* /etc/systemd/system/ 2>/dev/null || true
  sudo systemctl daemon-reload
  sudo systemctl enable --now dashboard.service sdca-dca.timer sdca-fio.timer nuc-backup.timer 2>/dev/null || true
fi
sudo systemctl enable --now ssh 2>/dev/null || true
[ -f /tmp/nuc-meta/crontab.txt ] && crontab /tmp/nuc-meta/crontab.txt || true

step "7/7 Hotovo — zbývá pár ručních kroků"
echo -e "${GREEN}✅ Data + služby obnoveny.${NC}"
echo "Ještě udělej:"
echo "  1) sudo tailscale up            # přihlásit NUC do tailnetu"
echo "  2) ob sync (tvůj nástroj)       # rozjet sync vaultu (klidně v tmux)"
echo "  3) zkontroluj:  systemctl is-active dashboard.service  &&  tailscale ip -4"
echo "  4) Garmin: když sync nejede, přihlas znovu (garmin-sync/login.py)"
echo -e "\nDashboard poběží na  http://<tailscale-ip>:8500"
