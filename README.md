# Klipper_Modular – RatRig V-Core 3.1 400

Configuración modular de **Klipper oficial** (sin RatOS) para una RatRig V-Core 3.1 400 con BTT Octopus 1.1, toolboard EBB36 1.2, Orbiter 2, Phaetus Dragon HF y BTT Eddy Coil.

La máquina se actualiza desde aquí: cada cambio que se sube a `main` aparece en Mainsail (Máquina → Actualizar) como una actualización de `Klipper_Modular`.

## Estructura

```
ratrig.cfg              Incluye todas las carpetas de config/
config/
  placas/               MCUs (Octopus, EBB36, Raspberry) y sus sensores de temperatura
  motores/              CoreXY, steppers y drivers TMC2209
  hotend/               Extrusor, hotend y ventiladores
  cama/                 Cama caliente
  sonda/                BTT Eddy Coil (offsets, descend_z, tap)
  homing/               Home de X/Y sin finales de carrera y de Z con Eddy + tap
  nivelado/             Z-tilt, malla y velocidades de sondeo
    inactivos/          Módulos desactivados (célula de carga, z-offset por temperatura)
  calibracion/          Input shaper, acelerómetros, skew
  dispositivos/         Sensor de filamento, cámara caliente, NeoPixel, ventilador de la EBB36
  macros/               START_PRINT, END_PRINT, pausa/reanudar, carga/descarga, LEDs, temporizador, utilidades
  sistema/              Botón de actualización de firmware
firmware/               .config de cada placa y script de grabación automática
instalacion/            printer.cfg local, entrada de Moonraker, drop-in de systemd, instalar.sh
scripts/                Scripts auxiliares (inicio programado)
```

Cada carpeta se carga entera. Para **desactivar** un módulo se mueve a una subcarpeta `inactivos/`; para **activarlo**, se saca de ahí.

Las calibraciones (PID, Eddy, tap, malla) las guarda `SAVE_CONFIG` en el `printer.cfg` local de la Raspberry, que no está en el repositorio. Así las actualizaciones nunca pisan una calibración.

## Instalación (tarjeta SD nueva)

1. Raspberry Pi OS Lite + [KIAUH](https://github.com/dw-0/kiauh): Klipper, Moonraker, Mainsail (y Crowsnest, Timelapse y el bot de Telegram si los usas).
2. Clonar e instalar:
   ```
   cd ~/printer_data/config
   git clone https://github.com/MakerManiac3d/Klipper_Modular.git
   bash Klipper_Modular/instalacion/instalar.sh
   sudo systemctl restart moonraker klipper
   ```
3. El primer arranque compila y graba el firmware de las tres placas (2-3 min). Se ve en `logs/firmware.log`.
4. Calibraciones, en este orden:
   - `PID_CALIBRATE HEATER=extruder TARGET=240` y `PID_CALIBRATE HEATER=heater_bed TARGET=100` → `SAVE_CONFIG`
   - Eddy: pasos en la cabecera de `config/sonda/eddy.cfg` (drive current, alturas, `CALIBRAR_TAP PASO=guess|refine|verify`)
   - Eddy en caliente por material: `CALIBRAR_EDDY MATERIAL=PLA|PETG|ABS|ASA|PA|PC` (o `CAMA= CAMARA=`), luego `SAVE_CONFIG`. Temperaturas editables en `config/sonda/calibrar_eddy.cfg` (`_MATERIALES`).
   - Ajuste fino del home sin final de carrera si hace falta (`config/homing/homing.cfg`, `driver_sgthrs` en `config/motores/cinematica.cfg`)

## Firmware de las placas

- **Automático:** al actualizar Klipper desde Mainsail, antes de que Klipper vuelva a arrancar se compila y graba el firmware de la Octopus, la EBB36 y la Raspberry con la nueva versión.
- **Manual:** macro `ACTUALIZAR_FIRMWARE`. `VERSION_FIRMWARE` muestra la versión de cada placa.
- Si una placa falla, no se reintenta sola con la misma versión; se reintenta con el botón.

## Macros principales

| Macro | Qué hace |
|---|---|
| `G28` | Home X/Y con corriente reducida y Z con Eddy + tap en el centro |
| `NIVELAR_CAMA` | Z-tilt (mismos puntos que RatOS), nuevo home+tap de Z y malla con el Eddy |
| `TAP_Z` | Repite el tap y reajusta el cero de Z |
| `CALIBRAR_TAP` | Calibra `tap_threshold` con la corriente de Z reducida. Pregunta el paso con botones (o `PASO=guess\|refine\|verify`) |
| `START_PRINT EXTRUDER_TEMP= BED_TEMP= [CHAMBER_TEMP=]` | Inicio al estilo RatOS (cámara, Z-tilt, malla, purga blob). Sin filamento: calibra, aparca y pide la carga |
| `PURGA_BLOB` | Purga con blob como RatOS PRIME_BLOB |
| `END_PRINT` | Retrae, sube, aparca detrás y apaga |
| `CARGAR_FILAMENTO` / `DESCARGAR_FILAMENTO` | Carga y descarga (también con el botón del Orbiter) |
| `INICIAR_A HORA= ARCHIVO=` | Programa una impresión a una hora |
| `ACTUALIZAR_FIRMWARE` | Graba el firmware de las tres placas |
