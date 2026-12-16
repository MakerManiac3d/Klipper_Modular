#!/usr/bin/env bash
# =====================================================================
#  Instalación en una Raspberry con Klipper, Moonraker y Mainsail
#  (instalados con KIAUH). Ejecutar como el usuario normal, no root:
#
#    cd ~/printer_data/config
#    git clone https://github.com/MakerManiac3d/Klipper_Modular.git
#    bash Klipper_Modular/instalacion/instalar.sh
#
#  Hace:
#   1. Instala dfu-util (para grabar las placas por USB).
#   2. Instala la extensión gcode_shell_command en Klipper.
#   3. Copia el printer.cfg local (si ya hay uno, lo guarda como .bak).
#   4. Añade a moonraker.conf la actualización del repositorio.
#   5. Instala el servicio de la MCU de la Raspberry (klipper-mcu).
#   6. Instala el drop-in de systemd que graba el firmware al cambiar
#      la versión de Klipper.
# =====================================================================
set -e
REPO="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
CONFIG="$HOME/printer_data/config"
KLIPPER="$HOME/klipper"

[ "$EUID" -eq 0 ] && { echo "Ejecútalo como tu usuario, no como root"; exit 1; }

echo "1. dfu-util"
sudo apt-get update -qq && sudo apt-get install -y -qq dfu-util

echo "2. gcode_shell_command"
curl -fsSL https://raw.githubusercontent.com/dw-0/kiauh/master/kiauh/extensions/gcode_shell_cmd/assets/gcode_shell_command.py \
    -o "$KLIPPER/klippy/extras/gcode_shell_command.py"
grep -qx "klippy/extras/gcode_shell_command.py" "$KLIPPER/.git/info/exclude" 2>/dev/null ||
    echo "klippy/extras/gcode_shell_command.py" >> "$KLIPPER/.git/info/exclude"

echo "3. printer.cfg"
[ -f "$CONFIG/printer.cfg" ] && cp "$CONFIG/printer.cfg" "$CONFIG/printer.cfg.$(date +%Y%m%d-%H%M).bak"
cp "$REPO/instalacion/printer.cfg" "$CONFIG/printer.cfg"
[ -f "$CONFIG/timelapse.cfg" ] && sed -i 's/^#\[include timelapse.cfg\]/[include timelapse.cfg]/' "$CONFIG/printer.cfg"

echo "4. moonraker.conf"
if ! grep -q "^\[update_manager Klipper_Modular\]" "$CONFIG/moonraker.conf"; then
    { echo; cat "$REPO/instalacion/moonraker_klipper_modular.conf"; } >> "$CONFIG/moonraker.conf"
fi

echo "5. MCU de la Raspberry"
if [ ! -f /etc/systemd/system/klipper-mcu.service ]; then
    sudo cp "$KLIPPER/scripts/klipper-mcu.service" /etc/systemd/system/
    sudo systemctl enable klipper-mcu.service
fi

echo "6. Firmware automático"
sudo mkdir -p /etc/systemd/system/klipper.service.d
sed "s|__REPO__|$REPO|" "$REPO/instalacion/klipper-firmware.conf" |
    sudo tee /etc/systemd/system/klipper.service.d/firmware.conf >/dev/null
sudo systemctl daemon-reload

echo
echo "Listo. Reinicia Moonraker y Klipper:"
echo "  sudo systemctl restart moonraker klipper"
echo "El primer arranque graba el firmware de las tres placas (2-3 min)."
echo "Progreso: tail -f ~/printer_data/logs/firmware.log"
