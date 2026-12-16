#!/usr/bin/env bash
# =====================================================================
#  Compila y graba el firmware de Klipper en las tres placas cuando la
#  versión de Klipper de la Raspberry cambia.
#
#  Lo ejecuta systemd como root justo antes de arrancar Klipper
#  (instalacion/klipper-firmware.conf), así que:
#   - Al actualizar Klipper desde Mainsail, Moonraker reinicia Klipper
#     y el firmware se graba solo antes de que Klipper conecte.
#   - El botón ACTUALIZAR_FIRMWARE fuerza la grabación aunque la versión
#     no haya cambiado.
#  Registro: ~/printer_data/logs/firmware.log (visible en Mainsail)
#
#  Si una grabación falla, no se reintenta sola con la misma versión
#  (para no bloquear el arranque); usa el botón para reintentar.
# =====================================================================
set -u

DIR_SCRIPT="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
USUARIO="$(stat -c %U "$DIR_SCRIPT")"
CASA="$(getent passwd "$USUARIO" | cut -d: -f6)"
KLIPPER="$CASA/klipper"
DATOS="$CASA/printer_data"
LOG="$DATOS/logs/firmware.log"
HECHA="$DATOS/.firmware_version"          # última versión grabada con éxito
FALLIDA="$DATOS/.firmware_version_fallida"
FORZAR="$DATOS/.firmware_forzar"          # lo crea la macro ACTUALIZAR_FIRMWARE
CONSTRUIR=/tmp/klipper_firmware

# Las placas se buscan por tipo de chip, no por número de serie: así se
# encuentran aunque lleven todavía el firmware de RatOS (que usa otros
# números de serie, p. ej. btt-ebb36-12-t0). Tras grabarlas quedan con
# btt-octopus-11 y btt-ebb36-12, que son las rutas de config/placas.
buscar() { ls /dev/serial/by-id/usb-Klipper_"$1"_*-if00 2>/dev/null | head -n1; }

mkdir -p "$(dirname "$LOG")"
exec >>"$LOG" 2>&1

version="$(sudo -u "$USUARIO" git -C "$KLIPPER" describe --always --tags --long --dirty 2>/dev/null)"
[ -z "$version" ] && { echo "$(date '+%F %T') No encuentro Klipper en $KLIPPER"; exit 0; }
# Un fallo se recuerda junto con la versión de este repositorio: si se
# corrige el script y llega por actualización, se vuelve a intentar.
repo="$(sudo -u "$USUARIO" git -C "$DIR_SCRIPT" rev-parse --short HEAD 2>/dev/null)"
intento="$version repo:$repo"

forzar=0
[ -f "$FORZAR" ] && { forzar=1; rm -f "$FORZAR"; }

if [ $forzar -eq 0 ]; then
    [ "$version" = "$(cat "$HECHA" 2>/dev/null)" ] && exit 0
    if [ "$intento" = "$(cat "$FALLIDA" 2>/dev/null)" ]; then
        echo "$(date '+%F %T') $version ya falló antes; usa ACTUALIZAR_FIRMWARE para reintentar"
        exit 0
    fi
fi

echo "=================================================================="
echo "$(date '+%F %T') Grabando firmware para Klipper $version (forzado: $forzar)"
echo "Placas USB conectadas:"; ls -1 /dev/serial/by-id/ 2>/dev/null | sed 's/^/  /'
OCTOPUS="$(buscar stm32f446xx)"
EBB36="$(buscar stm32g0b1xx)"

compilar() {   # $1 = nombre, $2 = archivo .config del repositorio
    local cfg="$CONSTRUIR/$1.config" out="$CONSTRUIR/$1/"
    mkdir -p "$out"
    cp -f "$DIR_SCRIPT/$2" "$cfg"
    make -C "$KLIPPER" KCONFIG_CONFIG="$cfg" OUT="$out" olddefconfig >/dev/null &&
    make -C "$KLIPPER" KCONFIG_CONFIG="$cfg" OUT="$out" -j"$(nproc)" >/dev/null
}

grabar_usb() {  # $1 = nombre, $2 = dispositivo
    local cfg="$CONSTRUIR/$1.config" out="$CONSTRUIR/$1/"
    if [ -z "$2" ] || [ ! -e "$2" ]; then
        echo "  $1: no encuentro la placa en /dev/serial/by-id"; return 1
    fi
    local dfu_antes; dfu_antes=$(lsusb | grep -c "0483:df11")
    local chip; chip="$(basename "$2" | sed -E 's/^usb-Klipper_([^_]+)_.*/\1/')"
    make -C "$KLIPPER" KCONFIG_CONFIG="$cfg" OUT="$out" flash FLASH_DEVICE="$2" || true
    sleep 5
    [ -n "$(buscar "$chip")" ] && return 0
    # Igual que RatOS: si la placa se ha quedado en modo DFU, se graba otra vez por su id
    if [ "$dfu_antes" -eq 0 ] && [ "$(lsusb | grep -c "0483:df11")" -eq 1 ]; then
        echo "  $1: sigue en modo DFU, reintento"
        make -C "$KLIPPER" KCONFIG_CONFIG="$cfg" OUT="$out" flash FLASH_DEVICE=0483:df11 || true
        sleep 5
    fi
    [ -n "$(buscar "$chip")" ]
}

ok=1
rm -rf "$CONSTRUIR"; mkdir -p "$CONSTRUIR"

for placa in octopus:octopus_11.config:$OCTOPUS ebb36:ebb36_12.config:$EBB36; do
    IFS=: read -r nombre cfg dev <<<"$placa"
    if compilar "$nombre" "$cfg" && grabar_usb "$nombre" "$dev"; then
        echo "  $nombre: OK"
    else
        echo "  $nombre: ERROR"; ok=0
    fi
done

if compilar rpi rpi.config &&
   make -C "$KLIPPER" KCONFIG_CONFIG="$CONSTRUIR/rpi.config" OUT="$CONSTRUIR/rpi/" flash >/dev/null; then
    systemctl restart klipper-mcu 2>/dev/null
    echo "  rpi: OK"
else
    echo "  rpi: ERROR"; ok=0
fi

chown -R "$USUARIO:$USUARIO" "$KLIPPER"
if [ $ok -eq 1 ]; then
    echo "$version" > "$HECHA"; rm -f "$FALLIDA"
    echo "$(date '+%F %T') Firmware grabado en las tres placas"
else
    echo "$intento" > "$FALLIDA"
    echo "$(date '+%F %T') Alguna placa ha fallado; revisa arriba"
fi
chown "$USUARIO:$USUARIO" "$LOG" "$HECHA" "$FALLIDA" 2>/dev/null
exit 0
