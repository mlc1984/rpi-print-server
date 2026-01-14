#!/bin/bash
set -e

# Raspberry Pi All-in-One Print Server
# Canon MP630 (WAVLINK) + Ender 3 (OctoPrint)

echo "Starting All-in-One Print Server Setup..."

# --- System update ---
sudo apt update && sudo apt upgrade -y

# --- Dependencies ---
sudo apt install -y \
python3-pip python3-dev python3-setuptools python3-venv \
git build-essential libyaml-dev libjpeg-dev libffi-dev libssl-dev \
cups avahi-daemon printer-driver-all libavahi-compat-libdnssd-dev

# --- User permissions ---
sudo usermod -aG lpadmin,dialout pi

# --- CUPS setup ---
sudo systemctl enable cups
sudo systemctl restart cups
sudo cupsctl --remote-any --share-printers

# --- Printer setup ---
read -rp "Enter WAVLINK IP for Canon MP630 (example 192.168.1.100): " WAVLINK_IP

PRINTER_NAME="MP630"
LPD_URI="lpd://${WAVLINK_IP}/lp"

sudo lpadmin -x "$PRINTER_NAME" 2>/dev/null || true
sudo lpadmin -p "$PRINTER_NAME" -v "$LPD_URI" -m everywhere -E
sudo lpadmin -d "$PRINTER_NAME"

# --- AirPrint (Avahi) ---
sudo tee /etc/avahi/services/airprint-mp630.service >/dev/null <<EOF
<?xml version="1.0" standalone="no"?>
<!DOCTYPE service-group SYSTEM "avahi-service.dtd">
<service-group>
  <name replace-wildcards="yes">%h MP630</name>
  <service>
    <type>_ipp._tcp</type>
    <port>631</port>
    <txt-record>txtvers=1</txt-record>
    <txt-record>rp=printers/MP630</txt-record>
    <txt-record>product=(Canon MP630)</txt-record>
    <txt-record>airprint=yes</txt-record>
  </service>
</service-group>
EOF

sudo systemctl restart avahi-daemon

# --- OctoPrint ---
OCTO_DIR="/home/pi/OctoPrint"
mkdir -p "$OCTO_DIR"
python3 -m venv "$OCTO_DIR/venv"
source "$OCTO_DIR/venv/bin/activate"
pip install --upgrade pip
pip install octoprint

# --- OctoPrint service ---
sudo tee /etc/systemd/system/octoprint.service >/dev/null <<EOF
[Unit]
Description=OctoPrint Service
After=network.target

[Service]
Type=simple
User=pi
ExecStart=$OCTO_DIR/venv/bin/octoprint serve --host=0.0.0.0 --port=5000 --basedir=$OCTO_DIR
Restart=always

[Install]
WantedBy=multi-user.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable octoprint
sudo systemctl start octoprint

# --- Firewall ---
sudo ufw allow 5000/tcp || true

echo ""
echo "Setup complete."
echo "OctoPrint: http://$(hostname -I | awk '{print $1}'):5000"
echo "Printer: Canon MP630 via AirPrint and CUPS"