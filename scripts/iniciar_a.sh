#!/usr/bin/env bash
# Espera hasta HH:MM y lanza una impresión por la API de Moonraker.
#   iniciar_a.sh 14:30 pieza.gcode     -> programa (sustituye a la anterior)
#   iniciar_a.sh cancelar              -> cancela la programada
PIDFILE=/tmp/iniciar_a.pid

if [ -f "$PIDFILE" ]; then
    kill "$(cat "$PIDFILE")" 2>/dev/null
    rm -f "$PIDFILE"
    [ "$1" = "cancelar" ] && { echo "Inicio programado cancelado"; exit 0; }
elif [ "$1" = "cancelar" ]; then
    echo "No hay ninguna impresion programada"; exit 0
fi

HORA="$1"; ARCHIVO="$2"
if ! [[ "$HORA" =~ ^[0-9]{1,2}:[0-9]{2}$ ]] || [ -z "$ARCHIVO" ]; then
    echo "Uso: INICIAR_A HORA=14:30 ARCHIVO=pieza.gcode"; exit 1
fi
if [ ! -f "$HOME/printer_data/gcodes/$ARCHIVO" ]; then
    echo "No existe el archivo $ARCHIVO en gcodes"; exit 1
fi

objetivo=$(date -d "$HORA" +%s) || exit 1
ahora=$(date +%s)
[ "$objetivo" -le "$ahora" ] && objetivo=$((objetivo + 86400))
espera=$((objetivo - ahora))

nohup bash -c "sleep $espera && curl -s -X POST 'http://127.0.0.1:7125/printer/print/start' \
  -H 'Content-Type: application/json' -d '{\"filename\": \"$ARCHIVO\"}' >/dev/null; rm -f $PIDFILE" \
  >/dev/null 2>&1 &
echo $! > "$PIDFILE"
echo "Impresion de $ARCHIVO programada para las $(date -d "@$objetivo" +%H:%M) (faltan $((espera / 60)) min)"
