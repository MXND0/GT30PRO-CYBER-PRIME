# GT 30 PRO CYBER PRIME (`v1.6.0`)

> **Optimizador térmico, de tasa de refresco, ADPF y telemetría real para Infinix GT 30 Pro (`X6873` / MediaTek `MT6897` Dimensity 8350 / Mali-G615 MC6) en Android 16 / XOS 16.3.0 — diseñado para AxManager (Non-Root `uid=2000`) con compatibilidad opcional para Root (`uid=0`).**

![Version](https://img.shields.io/badge/version-v1.6.0-00ff66?style=for-the-badge)
![Target](https://img.shields.io/badge/target-Infinix%20GT%2030%20Pro%20(MT6897)-00ff66?style=for-the-badge)
![Android](https://img.shields.io/badge/OS-Android%2016%20%2F%20XOS%2016.3.0-29e6ff?style=for-the-badge)
![Mode](https://img.shields.io/badge/mode-Non--Root%20AxManager%20%7C%20Zero--Debloat-ffb300?style=for-the-badge)

---

## Transparencia primero: límites reales sin Root (y qué SÍ funciona)

Este proyecto **no promete magia ni vende placebos**. En Android 16 / XOS 16.3.0 sin Root (`uid=2000` vía Shizuku/AxManager), el sistema operativo impone límites reales que **ningún módulo sin Root puede saltarse** (por ejemplo, no es posible modificar voltajes/frecuencias del kernel, hacer overclock ni forzar downscaling por `GameManager`).

Sin embargo, **dentro de esos límites existen palancas reales y verificadas en hardware** que sí marcan una diferencia tangible en estabilidad térmica, consistencia de fotogramas, control de Hz por juego, compilación ART en reposo y prevención del throttling brusco de fábrica.

### Qué SÍ hace realmente (verificado en hardware en GT 30 Pro)
| Capacidad real | Cómo funciona en XOS 16.3.0 | Beneficio real |
| :--- | :--- | :--- |
| **Telemetría térmica real por sensor** | Lee `dumpsys thermalservice` (`ThermalHAL AIDL 3`: SoC, CPU, GPU, Skin, Batería + cooling device Mali), `tran_board_temperature` y estado de cargador/Bypass. | Distingue picos normales del silicio (85–88°C en Dimensity 8350) del calor sostenido real en chasis y batería. |
| **Máquina térmica calibrada (`ESPORTS` → `SUSTAINED` → `THERMAL_SAFE`)** | Calibrada con las tablas reales de fábrica del GT 30 Pro + filtro **anti-pico de 24 s** + margen extra con **Bypass/AC** (`+1°C` chasis/bat, `+2°C` SoC/GPU). | `ESPORTS` se mantiene minutos reales en vez de caer a los 12 s y se eliminan oscilaciones constantes. |
| **`THERMAL_SAFE` Global + Independiente por Juego** | Plantilla global en `[02] T-SAFE` + editor individual `[T-SAFE]` por cada juego (`game_ts_rules.conf`) con 3 niveles de sensibilidad (`CONSERVADOR`, `ESTANDAR`, `GAMING`). | Puedes dejar cada título con su propia curva térmica, Hz objetivo y prioridad (ej. bajar suavemente de 120 Hz a 90 Hz antes de que XOS haga throttling agresivo a 50°C). |
| **Control reversible de tasa de refresco** | Ajusta `settings system tran_refresh_mode` (`60/90/120/144 Hz`) por juego y/o en `THERMAL_SAFE` respaldando antes tu valor exacto (incluso `10000` Automático). | Es la palanca más efectiva sin Root para controlar calor en pantalla/GPU y se restaura al salir, reiniciar o desinstalar. |
| **ADPF CPU + SurfaceFlinger Hint** | Controla `debug.hwui.target_cpu_time_percent` (ref. AOSP real: `70%`), `debug.hwui.use_hint_manager`, `debug.sf.enable_adpf_cpu_hint` y `debug.graphics.game_default_frame_rate.disabled` (verificados `rc=0` en `debug_prop`). | Modera la carga de capa UI/overlays, mejora respuesta del compositor y permite desbloquear límites externos de 60 Hz por juego. |
| **Telemetría de FPS reales en vivo (Shell puro)** | Lee timestamps reales de `dumpsys SurfaceFlinger --latency` sobre la capa activa del juego (0 Java/DEX, 0 MB extra de RAM). | Muestra FPS reales en el HUD en partida, en `[01] ESTADO` y guarda promedio/mínimo (`fps=avg/min`) en el historial. |
| **AOT Inteligente en Pantalla Apagada** | Cuando el equipo duerme (`mWakefulness != Awake`), batería ≥ 30% y fresco, compila máximo 1 juego pendiente (`verify` → `speed-profile`) y aborta al instante si despiertas el teléfono. | Reduce micro-tirones de compilación JIT sin gastar batería ni calentar durante el uso. |
| **Higiene de trazas + RAM cooperativa para Emuladores** | Silencia trazas de depuración (`atrace`, `skia_tracing`, `perfetto`, `looper_stats`, `stringslog` seguro de MT6897/Mali) y aplica `RUNNING_LOW` suave en clase `EMU` protegiendo apps de mensajería/música/llamadas. | Menos ruido en segundo plano sin cerrar procesos útiles. |
| **Política estricta Zero-Debloat** | **Nunca** congela, desactiva ni borra apps o servicios de XOS. | **XArena**, **GT Triggers**, **Bypass Charging** y **Glass UI** funcionan intactos al 100%. |

### Qué está bloqueado por XOS 16.3.0 sin Root (y NO fingimos hacer)
- **`cmd game` / `device_config put game_overlay`** (downscaling de resolución por app): bloqueados por la ROM sin Root (`Failed transaction` / `SecurityException`). El módulo los detecta automáticamente y oculta esos controles en non-root para no mentir.
- **`SFCOMP` (`debug.sf.*_phase_offset_ns`)**: ignorado en vivo porque MT6897 utiliza `MTKDuration`/`WorkDuration`. Eliminado.
- **`settaskprofile` / `renice` negativo en juegos sin Root**: bloqueado por permisos de cgroups (`system:system 0664` / `Operation not permitted`). Solo se ejecuta si el dispositivo tiene Root real (`uid=0`).
- **Propiedades inexistentes en AOSP** (como `debug.hwui.target_gpu_time_percent`): excluidas por completo.

---

## Capturas de pantalla reales (Infinix GT 30 Pro · WebUI en AxManager)

| Plugin en AxManager | `[01] ESTADO` · Telemetría en vivo | `[02] T-SAFE` · Plantilla Global |
| :---: | :---: | :---: |
| ![AxManager Plugin](docs/screenshots/01-axmanager-plugin.jpg) | ![Estado y Telemetría](docs/screenshots/02-estado-telemetria.jpg) | ![Pre-configurador T-SAFE](docs/screenshots/03-tsafe-global.jpg) |

| `[03] JUEGOS` · XArena y T-SAFE por juego | `[04] MANUAL` · 11 Temas Cyberpunk e Historial |
| :---: | :---: |
| ![Juegos y T-SAFE por juego](docs/screenshots/04-juegos-tsafe.jpg) | ![Temas Cyberpunk y Manual](docs/screenshots/05-temas-manual.jpg) |

---

## Novedades y correcciones de `v1.6.0` (Estable)

Primera versión oficial estable tras el ciclo beta (`v1.5.0-beta` → `v1.5.3-beta-fix`):

- **FPS reales `avg/p5/min` (sin contaminación de menús):** guarda muestras por sesión y reporta `fps=avg/p5:X/min:Y` (percentil 5 calculado sobre muestras de juego `>= 15 fps`), manteniendo también el mínimo absoluto.
- **Trazabilidad completa de disparadores térmicos:** el historial registra la cadena ordenada y deduplicada de motivos que activaron `THERMAL_SAFE` (ej. `trig=TempBat>Skin>EmergBat`) en lugar de solo el último.
- **Persistencia verificada de `debug.hwui.use_buffer_age`:** verificado escribible en XOS 16.3.0 (`u:object_r:debug_prop:s0`, `rc=0`). Ahora `service.sh` lo reaplica de forma rastreada tras cada reinicio (`_set_debug_prop_tracked`) y `uninstall.sh` lo revierte limpiamente.
- **Aviso contextual en `[T-SAFE]` por juego:** informa claramente si elegiste `Sistema (No tocar)` o `Mantener Hz juego` teniendo Hz fijos, evitando que el usuario piense que `THERMAL_SAFE` está fallando si no baja los Hz.
- **Hallazgo documentado sobre `devfreq-13000000.mali`:** verificado en XOS 16.3.0 (`uid=2000`) que `/sys/class/thermal/` y `/sys/class/devfreq/13000000.mali/*` no son legibles y el HAL reporta `mValue=0` incluso a `92.8°C GPU`; se mantiene como telemetría pasiva sin depender de él.
- **Incluye todas las correcciones de `v1.5.3-beta-fix`:** parser `IFS='|' read -r` seguro para `mksh`/`busybox sh`, prioridad de emergencias térmicas (`EMERG_*`) antes de `LOW_BAT`, tiempo real (`dt`) en `E/S/TS` y redondeo unificado, `cmd game help` (Android 16), potencia instantánea (`current_now`) con muestreo único (`avg_w`), preservación de `busybox sh` en `restart` y empaquetado LF-safe (`.gitattributes` + `scripts/build_zip.sh`).

### Capacidades base consolidadas
- **Potencia real (`W/mA/mV`), relojes CPU (`L/B/P MHz`) y banderas XOS** (`Bypass`, `XOS-RR-CAP`, `XArena`, `Esports`).
- **FPS reales con prioridad `(BLAST)` + histéresis de GPU.**
- **`THERMAL_SAFE` independiente por cada juego (`[03] JUEGOS`).**
- **11 Temas Cyberpunk integrados** y badge **`STABLE`** en la cabecera.
- **Interfaz 100% explicada** con `[?]`, `[RECARGAR CONFIG]` vs `[REINICIAR DAEMON]` y barra de cambios sin guardar en `[02] T-SAFE`.

---

## Instalación (AxManager / KernelSU / Magisk)

1. Descarga el archivo **`GT30PRO-CYBER-PRIME-v1.6.0.zip`** desde la sección **[Releases](../../releases)** de este repositorio.
2. Abre **AxManager** (o tu gestor de módulos compatible con WebUI).
3. Instala el `.zip` y reinicia el dispositivo (o pulsa **Action** / reinicia el servicio).
4. Abre la **WebUI** del plugin desde AxManager:
   - En `[01] ESTADO` verifica que aparezca `● ONLINE`.
   - En `[02] T-SAFE` ajusta tu plantilla global (y pulsa `[GUARDAR CONFIG T-SAFE]`).
   - En `[03] JUEGOS` revisa tus juegos sincronizados con XArena y configura Hz o `[T-SAFE]` individual en los títulos que prefieras.

### Desinstalación limpia (100% reversible)
Al desinstalar desde AxManager, [uninstall.sh](uninstall.sh) detiene el demonio, cancela notificaciones y restaura por marcadores (`/data/local/tmp/cyber_prime/markers/`) cada propiedad `debug.*`, ajuste de logging y tasa de refresco original (`tran_refresh_mode`, `min/peak_refresh_rate`).

---

## Estructura del repositorio

```text
GT30PRO-CYBER-PRIME/
├── module.prop                  # Metadatos del plugin (v1.6.0 / versionCode=13)
├── customize.sh                 # Instalador, detección MT6897, respaldos y stringslog seguro
├── service.sh                   # Demonio principal, HUD, FPS en vivo, AotWorker e historial
├── cyber_lib.sh                 # Motor térmico calibrado, reglas por juego y helpers AIDL 3
├── cyber_ctl.sh                 # Controlador CLI atómico invocado por WebUI y action.sh
├── action.sh                    # Botón Action (cicla perfiles y muestra diagnóstico rápido)
├── uninstall.sh                 # Rollback completo por marcadores
├── games_extra.txt              # Lista complementaria de juegos y emuladores
├── webroot/
│   └── index.html               # WebUI Cyberpunk (11 temas, T-SAFE por juego, manual y [?])
├── scripts/
│   └── build_zip.sh             # Empaqueta un .zip instalable limpio sin docs/capturas
├── AGENTS.md                    # Reglas técnicas para agentes IA (Antigravity PC / IDE)
├── HANDOFF_PC_ANTIGRAVITY.md    # Documentación de transferencia técnica completa
└── docs/screenshots/            # Capturas reales en Infinix GT 30 Pro
```

## Compilar el `.zip` instalable (PC o Android)
```sh
sh scripts/build_zip.sh
```
Generará `dist/GT30PRO-CYBER-PRIME-v1.6.0.zip` únicamente con los 9 archivos necesarios del módulo (en formato LF).

---

## Créditos y Licencia
- **Autor:** CYBERxEVO (`@MXND0`)
- **Licencia:** [MIT](LICENSE)
