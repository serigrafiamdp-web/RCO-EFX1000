# Changelog

## 2026-12-05 — MASTER / TEST004G

- Conserva detector FAST BPM de TEST004F y motor DSP/MIDI de esa prueba.
- Silent Router TEST002B: ciclo de vida asociado a la página local, restauración del audio y cierre del servidor/helper.
- Heartbeat y watchdog de recuperación.
- Inicio independiente de router anterior, puerto alternativo si el habitual está ocupado y protección contra rutas simultáneas.
- Lanzadores normal y de diagnóstico.
- Publicación de interfaz, código fuente portable, ZIP auxiliar y documentación.
- Validación: usuario informó mejora en Windows; falta regresión completa.

## TEST004F — FAST BPM

- Estimación progresiva y refinamiento tras bloqueo inicial.
- Corrección de octava ½/1×/2× y RE-SCAN BPM.
- Fallo de inicio en Windows; reemplazado por TEST004G.

## TEST004D y anteriores

- Integración del helper de ruteo silencioso, captura de audio y diagnóstico lateral.
- Interfaz Classic y MIDI de recepción en evolución.

## Limitaciones abiertas

- Estabilidad del BPM en música real, especialmente mitad/doble tempo.
- Aislamiento de bandas, ganancia en bypass y clipping.
- MIDI OUT/TRANSMIT y controles externos pendientes.
- Captura de ventana y acceso local dependen del navegador.
- En Pages, el portable manual requiere EXIT / RESTORE; cierre automático propio del MASTER local.
