# Guía de uso — RCO-EFX1000

## Inicio y entradas

La página online funciona en HTTPS. El MASTER local incluye servidor y Silent Router. Extraer todos los archivos y ejecutar START_RCO_LOCAL.bat. No ejecutar desde dentro del ZIP.

- CONNECT TAB AUDIO: compartir pestaña con audio.
- CONNECT APP AUDIO: compartir ventana con audio de aplicación. El audio general del sistema no equivale al audio de ventana.
- CONNECT AUDIO INPUT: elegir entrada física, por ejemplo M-wave FM1 si aparece como dispositivo de audio.
- DISCONNECT: detener captura y restaurar el ruteo original si estaba activo.

## Ruteo silencioso

El objetivo es escuchar solo la señal procesada. Elegir la misma aplicación (por ejemplo Winamp) en el portable y una salida silenciosa existente (p. ej., cable virtual no monitorizado). Confirmar con CONFIRM WEB ROUTE y comprobar medidores. El helper no incluye drivers. El modo local vincula el helper automáticamente; en Pages, abrir el portable, activar AUTO SILENT ROUTING, copiar su código y pulsar CONNECT ROUTER.

En local, cerrar la pestaña debe restaurar el audio, cerrar el servidor y liberar la carpeta. Cerrar la X de la ventana auxiliar solo la oculta durante la sesión. En modo manual online, cerrar con EXIT / RESTORE.

## Recuperación

Si queda un router anterior, usar EXIT / RESTORE antes de otro ruteo. No finalizar el proceso a la fuerza mientras controla el audio. Si la salida no vuelve, reabrir el helper y usar RESTORE ORIGINAL. El respaldo está en %LOCALAPPDATA%/RCO-SilentRouter; si falla la restauración puede aparecer restore-error.log. Si la página no abre, ejecutar START_RCO_DEBUG.bat y revisar RCO_STARTUP_ERROR.txt si se genera.

## BPM y MIDI

AUTO muestra una estimación progresiva y refina el tempo. En pistas con ambigüedad métrica, usar ½ BPM, 1× o 2×; RE-SCAN BPM reinicia la detección. TAP fija el ritmo manualmente. MIDI RECEIVE toma el clock externo; elegir un puerto y ajustar CLOCK OFFSET. TRANSMIT aún no está disponible.

## Checklist de regresión

- [ ] Abrir y cerrar la web local sin conectar audio; verificar que se pueda mover/borrar la carpeta.
- [ ] Repetir con captura activa y verificar restauración de salida original.
- [ ] Abrir con router anterior activo; comprobar que no impida abrir la página.
- [ ] Capturar pestaña, aplicación y dispositivo físico por separado.
- [ ] Comprobar Delay, Echo y Chorus, niveles, BYPASS y LOW/MID/HI.
- [ ] Medir detección y estabilidad con música real (85 y 170 BPM, reggae/dub y otros géneros).
- [ ] Probar corrección de octava y RE-SCAN.
- [ ] Probar MIDI RECEIVE y CLOCK OFFSET desde Renoise/LoopMIDI.
- [ ] En Pages, comprobar descarga del portable y conexión manual.
