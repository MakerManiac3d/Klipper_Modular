#!/usr/bin/env bash
# Añade al printer.cfg local los valores iniciales de calibración (PID,
# Eddy, input shaper) si todavía no tiene bloque de SAVE_CONFIG.
# Necesario para quien instaló antes de que estos valores salieran del
# repositorio. No toca nada si el bloque ya existe.
CFG="$HOME/printer_data/config/printer.cfg"
REPO="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
if grep -q "^#\*# <-* SAVE_CONFIG" "$CFG"; then
    echo "printer.cfg ya tiene bloque de SAVE_CONFIG: no cambio nada"
else
    { echo; cat "$REPO/instalacion/bloque_save_config.txt"; } >> "$CFG"
    echo "Bloque inicial añadido a $CFG"
fi
