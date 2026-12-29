# GT 30 PRO CYBER PRIME (`v2.3.0`)

> **Motor nativo en Rust (`cyber_prime_d`) + watcher por eventos `ITaskStackListener` (`5.4 KB` DEX clean-room) + WebUI Cyberpunk (11 temas) + notificación Shell con íconos propios, diseñado específicamente para Infinix GT 30 Pro (`X6873` / MediaTek `MT6897` Dimensity 8350 / Mali-G615 MC6) en Android 16 / XOS 16.3.0 — AxManager Non-Root (`uid=2000`).**

![Version](https://img.shields.io/badge/version-v2.3.0-00f0ff?style=for-the-badge)
![Engine](https://img.shields.io/badge/engine-Rust%20ARM64%20(std)-ff5722?style=for-the-badge)
![Target](https://img.shields.io/badge/target-Infinix%20GT%2030%20Pro%20(MT6897)-00ff66?style=for-the-badge)
![Android](https://img.shields.io/badge/OS-Android%2016%20%2F%20XOS%2016.3.0-29e6ff?style=for-the-badge)
![Mode](https://img.shields.io/badge/mode-Non--Root%20AxManager%20%7C%20Zero--Debloat-ffb300?style=for-the-badge)

![Banner](banner.jpg)

---

## ¿Para qué es este módulo y qué busca?

**GT 30 PRO CYBER PRIME** existe para ofrecer **rendimiento sostenido real, menor sobrecalentamiento y telemetría honesta** en sesiones largas de juegos competitivos (`Blood Strike`, `CODM`, etc.) y emuladores (`Crysis 2`, `Winlator`, `GameNative`, `ARMSX2`) en el **Infinix GT 30 Pro** sin necesitar Root.

Su objetivo NO es "desbloquear 240 FPS mágicos" ni romper el sistema operativo: su objetivo es **aprovechar al máximo únicamente las palancas reales que Android 16 y XOS 16.3.0 permiten en `uid=2000` (AxManager / Shizuku)**, automatizarlas por juego, medir resultados reales en vivo y revertir absolutamente todo al salir o desinstalar.

---

## Qué SÍ hace realmente (verificado en hardware en GT 30 Pro)

| Capacidad real | Cómo funciona en XOS 16.3.0 (`uid=2000`) | Beneficio comprobado |
| :--- | :--- | :--- |
| **Motor nativo en Rust (`cyber_prime_d`)** | Binario ARM64 `std`-only (~535 KB, 0 dependencias externas) con snapshot JSON atómico y cero errores de `mksh`/`busybox`. | Solo **~4.0 MB RSS** y **~0.6% de CPU** en uso real (`45s` en `2h 03m`). |
| **Detección por eventos (`CyberFgWatch` `ITaskStackListener`)** | Helper clean-room de `5.4 KB` DEX embebido en el binario, ejecutado vía `app_process` con reflexión sobre `IActivityTaskManager$Stub`. Fallback automático a `dumpsys activity activities`. | Detecta cambios de juego al instante sin polling repetitivo (`0s` de CPU en `2h 14m`, ~`77 MB` RSS compactados en 12 GB de RAM). |
| **Telemetría real `ThermalHAL AIDL 3` + potencia + relojes** | Lee SoC, CPU, GPU, Skin, Batería, `tran_board_temperature`, `current_now`/`voltage_now` (Watts reales), relojes `L/B/P MHz`, `low_power` (Battery Saver) y banderas pasivas XOS (`os_bypass_status`, `tran_high_temperature_limit_refresh_rate`). | Distingue picos normales del silicio del calor real en chasis/batería y alerta una vez si juegas en **`AC` caliente (`>=39°C` sin Bypass)**. |
| **FPS reales, mediana `P95` y `jank%` promedio** | Calcula timestamps reales directamente desde `dumpsys SurfaceFlinger --latency` priorizando capas `(BLAST)` y `SurfaceView`, con filtro opcional de menús/lobbies (`>=40 FPS` en `COMP`). | Ej. real en Blood Strike: **`116 FPS`, `p5:110`, `p95=8.4ms`, `jank=2.5%`**. |
| **Curva térmica calibrada + anti-rebote `180s`** | Transición `ESPORTS → SUSTAINED → THERMAL_SAFE` con filtro anti-pico de `24s`, margen extra en `Bypass/AC` e **histéresis anti-rebote de `180s` + enfriamiento extra** en emergencias de modo `MANUAL`. | Bajó de `11` rebotes de guardián a **`1`** disparo estable (`EmergSkin`) en sesión de 21m. |
| **`THERMAL_SAFE` Global + Independiente por Juego** | Plantilla global en `[02] T-SAFE` + botón individual `[T-SAFE]` por juego (`game_ts_rules.conf`) con 3 niveles (`CONSERVADOR`, `ESTANDAR`, `GAMING`). | Permite dejar cada juego con su propia curva térmica, Hz objetivo y trim de RAM. |
| **`XOS CPU Boost` (`tran_cpupower_mode`) con seguridad** | Verificado en prueba A/B en Blood Strike: fija Little en **`2,200 MHz` (9/9 muestras)** y Big ~`2.6 GHz` (`+0.42W`). Se apaga solo en `THERMAL_SAFE`, `BAT <= 15%` (incluso en `MANUAL`), `Battery Saver` (`low_power=1`) o al salir. | Mayor estabilidad de clocks sin comprometer batería ni temperatura crítica. |
| **Hz por juego (`tran_refresh_mode` + `cmd display`)** | Aplica `60/90/120/144 Hz` **solo mientras el juego está en primer plano**, usando el float exacto de `dumpsys display` (`144.00002`, `120.00001`, etc.) como preferencia extra. Nunca bloquea Hz globales. | Revierte tu modo exacto (ej. `10000` Auto o `120`) y ejecuta `clear-user-preferred-display-mode 0` al salir. |
| **DND opcional por juego (`cmd notification set_dnd`)** | Activa `priority` solo si `zen_mode` estaba en `0` antes de jugar y lo apaga al salir. | No pisa tu modo No Molestar manual. |
| **Tríada opcional de constantes globales (`ENABLE_BG_CONSTANTS`)** | OFF por defecto. Ajusta de forma conservadora `activity_manager_constants`, `job_scheduler_constants` y `app_standby_constants` solo durante partida. | Respalda valores `null` para restaurarlos con `settings delete` (cero residuos). |
| **Respaldo Base64 + Test I/O 1 MB** | Exporta/importa `config.conf`, `game_rules.conf`, `game_ts_rules.conf` y `game_labels.conf` en Base64 (`CYBER_PRIME_BACKUP_V1`). Benchmark rápido `fsync` de 1 MB en `/data/local/tmp` (`~205–217 MB/s` escritura, `883–1411 MB/s` lectura). | Migración rápida entre versiones y diagnóstico real antes de emular. |
| **Notificación Shell con íconos propios (15/30/60s)** | Íconos embebidos en el binario (`-i`/`-I`), telemetría completa y fix `snooze --for 86400000` para Android 16 (donde `cancel` fue eliminado). | Cero app companion necesaria, cero ruidos si silencias el canal `shell_cmd`. |
| **AOT Inteligente en pantalla apagada** | Compila máximo 1 juego pendiente (`verify` → `speed-profile`) en reposo (`>=30%` batería, fresco) y aborta al desbloquear. | Reduce micro-tirones JIT sin calentar al jugar. |

---

## Qué NO hace este módulo (y por qué)

Este proyecto sigue dos políticas estrictas: **Zero-Debloat** y **Zero-Placebo**.

| Qué NO hace | Por qué NO lo hace |
| :--- | :--- |
| **No desactiva apps ni servicios de XOS** | Nunca toca `XArena`, `GT Triggers`, `Bypass Charging`, `Glass UI`, telefonía, audio ni mensajería. Tampoco fuerza `deviceidle force-idle` ni `gmsDoze` porque rompen notificaciones y sincronización. |
| **No aplica `cmd game` / `game_overlay` en no-root** | XOS 16.3.0 lo bloquea (`Failed transaction 2147483646` / `SecurityException`). El módulo lo detecta en vivo y oculta esos controles en lugar de fingir que funcionan. |
| **No usa `service call SurfaceFlinger 1035` en no-root** | Devuelve `Operation not permitted` en `uid=2000`. En no-root `cmd display` actúa como *preferencia*, **no** como bloqueo duro — lo decimos con total transparencia. |
| **No toca `SFCOMP`, `target_gpu_time_percent` ni `IPowerHalMgr`** | `debug.sf.*_phase_offset_ns` es ignorado en MT6897 (`MTKDuration`); `debug.hwui.target_gpu_time_percent` no existe en AOSP `Properties.cpp`; `IPowerHalMgr` devuelve handle `0` sin Root; `cmd power set-fixed-performance-mode-enabled` es no-op. |
| **No incluye "tweaks de red / ping / BBR" ni kernel sin Root** | `/proc/sys/net/ipv4/tcp_congestion_control`, `uclamp`, `sched_upmigrate`, `devfreq` GPU, `/sys/block/sda/device/life_time` y `settaskprofile` / `renice` negativo están bloqueados por permisos de kernel/SELinux sin Root. |
| **No mata procesos térmicos (`stop thermal-engine`) ni altera carga rápida** | Es peligroso y puede dañar batería o hardware. |
| **No hace spoofing de dispositivo (`resetprop`)** | Puede romper audio del sistema y conlleva riesgo de baneo en juegos competitivos. |
| **No incluye telemetría, licencias por Gmail ni código cerrado** | 100% open source, offline y sin leer cuentas del usuario. |
| **No incluye app companion desde `v2.1.0`** | En pruebas reales, XOS 16.3.0 hiberna la app durante el juego y bloquea colores personalizados en notificaciones (`Glass UI`). Quedarnos solo con `cyber_prime_d` + WebUI + notificación Shell con íconos embebidos es más ligero y fiable. *(La carpeta `app/` queda en el repo solo como archivo histórico.)* |

---

## ¿En qué se diferencia de otros módulos que prometen milagros?

| Aspecto | Módulos típicos "gaming ultra/AI" | GT 30 PRO CYBER PRIME |
| :--- | :--- | :--- |
| **Transparencia técnica** | Prometen "boost GPU/red/kernel" incluso sin Root, usando propiedades obsoletas (`SFCOMP`, `NV_FPSLIMIT`, `debug.sf.hw`) o inexistentes. | Cada ajuste incluido fue **probado en vivo en XOS 16.3.0 (`uid=2000`)**. Lo bloqueado se descarta y se documenta. |
| **Seguridad del sistema** | Desactivan `thermal-engine`, fuerzan `gmsDoze`/`deviceidle`, borran ajustes sin respaldo o resetean `settings` de todo el sistema al desinstalar. | **Zero-Debloat** y **rollback exacto por marcadores** (`/data/local/tmp/cyber_prime/markers/`, incluyendo `settings delete` cuando el valor original era `null`). |
| **Privacidad y código** | Binarios cerrados que leen cuentas Google / envían licencias por red. | **100% open source, offline**, sin permisos de red ni telemetría externa. |
| **Riesgo de baneo / hardware** | `resetprop` spoofing, fastcharge forzado o bloqueo agresivo de límites térmicos. | Sin spoofing, sin tocar carga rápida, con corte de seguridad `BAT <= 15%`, aviso `AC` caliente y protección `Emerg*` real. |
| **Calibración real** | Valores genéricos copiados entre dispositivos. | Calibrado específicamente con `ThermalHAL AIDL 3`, `tran_refresh_mode` (`10000` Auto), `tran_cpupower_mode` y `BLAST` del **Infinix GT 30 Pro (`MT6897`)**. |

---

## Notas del parche `v2.3.0` (cambios acumulados desde `v2.0.0`)

### `v2.3.0` — Event Watcher + pulido de snapshot
- **Nuevo helper clean-room `ITaskStackListener` (`engine/java/CyberFgWatch.java` → `fg_watch.dex`, `5.4 KB`)** embebido dentro de `bin/cyber_prime_d` (mantiene el módulo en **11 archivos exactos**).
  - Usa reflexión sobre `IActivityTaskManager$Stub` / `ITaskStackListener$Stub` (cero códigos Binder hardcodeados).
  - Probado en vivo en GT 30 Pro (`READY`, `FG:com.transsion.launcher3`, `FG:com.android.settings`, `FG:com.transsion.launcher3`, `0` errores stderr).
  - Fallback automático a `dumpsys activity activities` si `app_process` falla.
  - Consumo medido en `2h 14m`: `cyber_prime_d` **`45s` CPU / `4.0 MB` RSS**, `CyberFgWatch` **`0s` CPU / `77 MB` RSS** (compactado).
- **Corrección de orden al salir de juego:** restaura `tran_cpupower_mode=0` **antes** de escribir el snapshot final `state.json` (evita mostrar `tran_cpupower: 1` un instante al volver a `idle`).
- **Etiqueta `FG:EVT`** en WebUI y limpieza de `fg_watch.pid` en `uninstall.sh`.

### `v2.2.0` — Utilidades verificadas + DND/Hz por juego
- **Respaldo / Restauración Base64** en WebUI (`[04] MANUAL`, `ctl export_cfg` / `import_cfg`, cabecera `CYBER_PRIME_BACKUP_V1`, Rust puro).
- **DND opcional por juego** (`cmd notification set_dnd priority` / `off`, solo si `zen_mode == 0`).
- **Tríada opcional `ENABLE_BG_CONSTANTS`** (OFF por defecto) para `activity_manager_constants`, `job_scheduler_constants` y `app_standby_constants` con respaldo exacto (`settings delete` al restaurar `null`).
- **Hz preferidos estrictamente por juego** (`cmd display set-user-preferred-display-mode` con float exacto de `dumpsys display` junto a `tran_refresh_mode`, limpiado al salir).
- **Benchmark rápido I/O 1 MB** (`ctl io_bench` con `fsync` real) y lectura de **`global low_power`** (Battery Saver, pausa `XOS CPU Boost` y muestra `[SAVER]`).

### `v2.1.0` — Retiro de app companion + estabilidad térmica
- Eliminados `ping_app_sync`, `APP_CMD_EXT` y espejo externo de `state.json` (~1,050 forks menos por sesión de 3.5h).
- **Histéresis anti-rebote (`180s` + enfriamiento extra)** en emergencias de `MANUAL:ESPORTS` (pasó de `11` rebotes a `1` en Blood Strike).
- **Corte forzado de `XOS CPU Boost` en `BAT <= 15%`** incluso en modo `MANUAL`.
- **Historial `session_log.txt` mejorado:** mediana `p95`, `jank%` promedio y filtro de menús/lobbies (`menu_filtered=1`).
- **Aviso único de carga `AC` caliente** (`>=39°C` sin Bypass) e intervalo configurable de notificación Shell **`15s | 30s | 60s`** (`ctl hud_interval`).
- `uninstall.sh` actualizado con `cmd notification snooze --for 86400000` (fix Android 16).

### `v2.0.1` — Telemetría real y diseño de notificación Shell
- `frame_p95_ms` y `jank_pct` calculados directamente sobre `SurfaceFlinger --latency` (en lugar de `gfxinfo` de UI).
- Íconos propios `notif_small.png` / `notif_large.png` embebidos en el binario y banner sin número de versión (`banner.jpg`).
- Fix de `snooze`/`unsnooze` en Android 16 (descartado selector de color de texto tras comprobar en vivo que XOS 16.3.0 Glass UI fuerza texto blanco).

---

## Capturas de pantalla reales (Infinix GT 30 Pro · WebUI en AxManager)

| Plugin en AxManager (`v2.3.0`) | `[01] ESTADO` · Telemetría + `FG:EVT` | `[02] T-SAFE` · Plantilla Global |
| :---: | :---: | :---: |
| ![AxManager Plugin](docs/screenshots/01-axmanager-plugin.jpg) | ![Estado y Telemetría](docs/screenshots/02-estado-telemetria.jpg) | ![Pre-configurador T-SAFE](docs/screenshots/03-tsafe-global.jpg) |

| `[03] JUEGOS` · XArena, DND y T-SAFE por juego | `[04] MANUAL` · 11 Temas Cyberpunk | `[04] MANUAL` · Acciones, I/O y Base64 |
| :---: | :---: | :---: |
| ![Juegos y T-SAFE por juego](docs/screenshots/04-juegos-tsafe.jpg) | ![Temas Cyberpunk](docs/screenshots/05-temas-manual.jpg) | ![Acciones, I/O 1MB y Base64](docs/screenshots/06-acciones-backup.jpg) |

---

## Instalación y desinstalación

1. Descarga **`GT30PRO-CYBER-PRIME-v2.3.0.zip`** desde **[Releases](../../releases)** (o empaqueta manualmente los 11 archivos del módulo).
2. Instálalo en **AxManager** (o gestor compatible con WebUI) y reinicia el teléfono o inicia el servicio.
3. Abre la **WebUI** desde AxManager:
   - `[01] ESTADO`: verifica `● ONLINE` y `FG:EVT`, elige `AUTO-PILOT` o modo manual e intervalo de HUD Shell (`15s/30s/60s`).
   - `[02] T-SAFE`: define tu plantilla térmica global (recuerda pulsar `[GUARDAR CONFIG T-SAFE]`).
   - `[03] JUEGOS`: ajusta clase, Hz, Uncap, AOT, **DND** y `[T-SAFE]` individual por título.
   - `[04] MANUAL`: temas Cyberpunk, `ENABLE_BG_CONSTANTS`, `[TEST I/O 1MB]` y respaldo/restauración Base64.

**Desinstalación limpia:** [uninstall.sh](uninstall.sh) detiene `cyber_prime_d` y `CyberFgWatch`, cancela/silencia la notificación de Android 16 y restaura por marcadores cada propiedad, `tran_refresh_mode`, `tran_cpupower_mode`, `cmd display`, `zen_mode` y constantes globales.

---

## Estructura del repositorio

```text
GT30PRO-CYBER-PRIME/
├── module.prop                  # Metadatos del plugin (v2.3.0 / versionCode=18)
├── banner.jpg                   # Banner Cyberpunk sin versión
├── customize.sh                 # Instalador, detección MT6897, respaldos y stringslog seguro
├── service.sh                   # Lanzador del demonio nativo cyber_prime_d
├── action.sh                    # Botón Action (cicla perfiles y muestra diagnóstico rápido)
├── uninstall.sh                 # Rollback completo por marcadores + limpieza fg_watch
├── cyber_lib.sh                 # Helpers legacy/compatibilidad
├── cyber_ctl.sh                 # Wrapper CLI hacia cyber_prime_d ctl
├── games_extra.txt              # Lista complementaria de juegos y emuladores
├── webroot/
│   └── index.html               # WebUI Cyberpunk (11 temas, Base64, I/O, DND, T-SAFE por juego)
├── engine/
│   ├── Cargo.toml               # Proyecto Rust ARM64 (std-only)
│   ├── src/                     # main, config, fg_watch, games, hud, json, state, telemetry, thermal, util
│   ├── java/CyberFgWatch.java   # Helper clean-room ITaskStackListener (5.4 KB DEX)
│   └── assets/                  # notif_small.png, notif_large.png, fg_watch.dex (embebidos)
├── scripts/build_zip.sh         # Empaqueta los 11 archivos del módulo con terminaciones LF
├── AGENTS.md                    # Políticas técnicas (Zero-Debloat, Zero-Placebo, mksh)
├── ROADMAP_v2.1.md              # Registro de pruebas en vivo y hoja de ruta
└── docs/screenshots/            # Capturas reales en Infinix GT 30 Pro
```

## Compilar desde fuente
```sh
# 1. Helper DEX (opcional si no modificas CyberFgWatch.java)
javac -source 11 -target 11 -cp $ANDROID_JAR -d build_fg engine/java/CyberFgWatch.java
d8 --min-api 30 --lib $ANDROID_JAR --output build_fg build_fg/*.class
cp build_fg/classes.dex engine/assets/fg_watch.dex

# 2. Binario nativo Rust ARM64
cd engine && cargo build --release --target aarch64-linux-android
cp target/aarch64-linux-android/release/cyber_prime_d ../bin/cyber_prime_d

# 3. Empaquetar los 11 archivos (LF)
sh scripts/build_zip.sh
```

---

## Créditos y Licencia
- **Autor:** CYBERxEVO (`@MXND0`)
- **Licencia:** [MIT](LICENSE)
