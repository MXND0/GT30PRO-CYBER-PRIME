# GT 30 PRO CYBER PRIME — Handoff Técnico para Antigravity PC

Este documento condensa **100% de la investigación empírica, pruebas en hardware real, arquitectura y decisiones de diseño** realizadas directamente sobre el **Infinix GT 30 Pro** del autor (`@MXND0` / `CYBERxEVO`), para que al abrir este repositorio en **Antigravity de PC** el agente pueda continuar el desarrollo sin perder contexto ni repetir pruebas ya concluidas.

---

## 1. Perfil real verificado del dispositivo objetivo
- **Equipo:** Infinix GT 30 Pro (`X6873`)
- **SoC / GPU:** MediaTek Dimensity 8350 (`MT6897`) / Mali-G615 MC6
- **Pantalla:** AMOLED 144 Hz (`tran_refresh_mode`: `10000` = Auto, `60`, `90`, `120`, `144`)
- **Sistema:** Android 16 / XOS 16.3.0
- **Entorno principal:** AxManager / Shizuku **Non-Root (`uid=2000`)** (con soporte automático adicional si corre bajo Root `uid=0`)
- **Estado en tiempo de ejecución:** `/data/local/tmp/cyber_prime/`

---

## 2. Hallazgos empíricos reales (extraídos de logs en vivo del equipo)

### 2.1 Tablas reales de fábrica de `ThermalHAL AIDL 3` (`dumpsys thermalservice`)
- **`SOC` (`mType=13`):** `SEVERE = 85.0°C`, `CRIT = 90.0°C`, `EMERG = 100.0°C`, `SHUTDOWN = 117.0°C`
- **`CPU/GPU` (`mType=0/1`):** `SEVERE = 105.0°C`, `CRIT = 90.0°C`, `EMERG = 100.0°C`, `SHUTDOWN = 117.0°C`
- **`SKIN` (`mType=3`):** `LIGHT = 44.0°C`, `MODERATE = 52.0°C`, `SEVERE = 54.0°C`, `CRIT = 56.0°C`
- **`BATTERY` (`mType=2`):** `SEVERE = 50.0°C`, `CRIT = 55.0°C`, `EMERG = 59.0°C`
- **Comportamiento térmico real comprobado en Blood Strike y CODM:**
  - En Dimensity 8350 es completamente normal que el silicio (`SOC`) alcance `85–88°C` a los 15 s de partida estando la batería a `36°C` y la carcasa a `41°C`. Por eso la curva `ESPORTS → SUSTAINED` exige `Bat >= 39.5°C` / `Skin >= 43.0°C` / `SoC >= 89.0°C` con **persistencia anti-pico de 24 s (2 ticks de 12 s)**.
  - Cuando el chasis (`SKIN`) se acerca a `49–51°C` y la batería a `43.5–44°C`, el demonio térmico de fábrica de XOS/MediaTek recorta TDP de SoC/GPU (clavando SoC en ~83°C y bajando FPS hasta ~30). Bajar suavemente a `90 Hz` en `THERMAL_SAFE` (con `TS_OVERRIDE_RR=1` / `Bajar con T-SAFE`) frena el calor antes de llegar a ese recorte brusco.

### 2.2 Lectura real de FPS en shell puro (Android 16)
Verificado en vivo sobre Blood Strike (`com.netease.newspike`):
1. `dumpsys SurfaceFlinger --list | grep -F "$pkg"` devuelve líneas con formato Android 16:
   `RequestedLayerState{com.netease.newspike/com.netease.game.MessiahNativeActivity#219928 parentId=...}`
2. Al limpiar `RequestedLayerState{`, `parentId=...`, `z=...` y `}` y consultar `dumpsys SurfaceFlinger --latency "<layer>"`, devuelve 3 columnas en nanosegundos (~`8.325 ms` entre cuadros = `120.1 FPS`).
3. Cuando coexisten varias capas del mismo paquete (una activa y otra vieja), `_read_live_fps` elige la capa con el timestamp válido más reciente en columna 2 (filtrando `0` y `INT64_MAX`), comparando en `awk` para evitar overflow de enteros de 32 bits en `mksh`.

### 2.3 AOSP real vs valores calibrados
- `debug.hwui.target_cpu_time_percent` tiene valor por defecto real **`70%`** en AOSP (no `52%`).
- El módulo usa `68%` (`ESPORTS`), `60%` (`SUSTAINED`), `55%` (`BALANCED`) y `45%–65%` configurable (`52%` por defecto en `THERMAL_SAFE`). Solo afecta capa UI/HWUI de Android vía ADPF (`debug.hwui.use_hint_manager=true`), no el motor 3D Vulkan del juego.

### 2.4 Comandos y ajustes bloqueados en XOS 16.3.0 sin Root (NO re-agregar)
- `cmd game` / `device_config put game_overlay` → bloqueados por la ROM (`Failed transaction 2147483646` / `SecurityException`).
- `debug.sf.*_phase_offset_ns` (`SFCOMP`) → ignorado por `MTKDuration`/`WorkDuration`.
- `settaskprofile` / `renice -n -5` sobre procesos de juegos sin root → permisos cgroups/kernel (`system:system 0664` / `Operation not permitted`). Solo activos si `IS_ROOT=1`.
- `debug.hwui.target_gpu_time_percent` → no existe en AOSP.

---

## 3. Arquitectura actual (`v1.6.0`, `versionCode=13`)

### Archivos del módulo (9 archivos)
1. `module.prop` — Identidad del plugin (`id=gt30pro_cyber_prime`, `version=1.6.0`, `versionCode=13`, `axeronPlugin=13000`).
2. `cyber_lib.sh` — Biblioteca compartida:
   - Configuración global (`config.conf`), reglas por juego (`game_rules.conf`, 7 campos) y **reglas `THERMAL_SAFE` independientes por juego (`game_ts_rules.conf`, 9 campos: `pkg|sens|rr|hwui|hint|sf_adpf|keep_uncap|override_rr|trim`)**, parseadas con `IFS='|' read -r` (100% seguro en `mksh` y `busybox sh`).
   - `_read_power_draw` (W/mA/mV vía `current_now` con fallback a `current_avg`), `_read_cpu_clocks` (clusters L/B/P), `_read_xos_flags` (Bypass, RR-Cap, XArena, Esports).
   - `_resolve_effective_ts_params "$pkg"` (resuelve `GAME` vs `GLOBAL`).
   - `_trigger_pretty` (`TempBat`, `Skin`, `SoC`, `GPU`, `Mali`, `HAL-Mod`, `HAL-Sev`, `BatBaja`, `EmergBat`, `EmergSkin`, `EmergSoC`, `Manual`, `Enfriando`).
   - `_compute_target_game_mode` (emergencias térmicas priorizadas antes de `LOW_BAT` + histéresis de GPU), `_apply_unified_game_state`, `_read_thermal_hal`, `_read_battery_info`, `_read_live_rr`, `_read_live_fps` (prioridad `(BLAST)`), `_discover_games_all`, `_prep_emulator_memory`.
3. `service.sh` — Demonio persistente:
   - Loop idle (10 s, pausa detección con pantalla apagada, `AotWorker` seguro tras ≥ 2 min dormido con trampa anti-zombis `/proc/$cpid/status`).
   - Loop en juego con medición de delta real `dt` entre iteraciones (sin deriva por `dumpsys`) y muestreo único de potencia (`_record_session_power`).
   - Historial enriquecido (`session_log.txt`, últimas 30 partidas): `E/S/TS`, temperaturas, `ts=GAME|GLOBAL(SENS)`, `trig=...`, `hz=...`, `fps=avg/min`, `guard=N`, `pwr=MODE(avgW)`, `xos_cap=1`.
4. `cyber_ctl.sh` — Interfaz CLI atómica usada por WebUI y `action.sh`:
   - Subcomandos: `set`, `set_ts`, `set_game_ts`, `del_game_ts`, `set_sens`, `set_opt`, `hud`, `status`, `apps` (con sección `===TSRULES===`), `set_label`, `set_rule`, `add`, `del`, `rescan`, `silence_ui`, `art_boost`, `reload`, `restart` (preserva `busybox sh` de AxManager cuando está disponible), `log`.
5. `customize.sh` — Instalador no destructivo, migración segura de `config.conf`, respaldo `_backup_prop_once debug.hwui.use_buffer_age`, creación de `game_ts_rules.conf`, escaneo `stringslog` seguro y sincronización XArena.
6. `action.sh` — Rotación rápida de perfiles y diagnóstico en consola (incluye W/mA, relojes CPU y banderas XOS).
7. `uninstall.sh` — Reversión completa por marcadores (`system.*`, `global.*`, `prop.*`, `rr_override_active`) y limpieza de `/data/local/tmp/cyber_prime` (`cmd game help` compatibilidad Android 16).
8. `games_extra.txt` — Lista complementaria de juegos y emuladores.
9. `webroot/index.html` — WebUI single-file compatible con `ksu.exec` / `Axeron.exec`:
   - 4 pestañas (`[01] ESTADO`, `[02] T-SAFE`, `[03] JUEGOS`, `[04] MANUAL`) con tarjetas de potencia W/mA, banderas XOS y relojes CPU.
   - **11 temas Cyberpunk**, modal independiente `[T-SAFE]` por juego, botones `[RECARGAR CONFIG]` / `[REINICIAR DAEMON]`, timeout configurable en `execShell` y manual acordeón.

---

## 4. Evolución de versiones
- **`v1.4.3`:** Base inicial con ThermalHAL AIDL 3 y descubrimiento XArena.
- **`v1.5.0-beta`:** Limpieza total de placebos en non-root, pre-configurador dedicado `THERMAL_SAFE`, control reversible `tran_refresh_mode` (preservando `10000`), `AotWorker` seguro en pantalla apagada, popups explicativos `[?]` y corrección de marcadores `markers/system.*` + trampa zombi `mksh`.
- **`v1.5.1-beta`:** Calibración exacta contra tablas de fábrica Dimensity 8350, persistencia anti-pico 24 s para `ESPORTS` y `SoC/GPU`, sensibilidad de 3 niveles (`CONSERVADOR/ESTANDAR/GAMING`), lector de FPS reales en shell puro (`SurfaceFlinger --latency`) e historial enriquecido.
- **`v1.5.2-beta`:** `THERMAL_SAFE` independiente por cada juego (`game_ts_rules.conf` + modal `[T-SAFE]`), 11 temas Cyberpunk en WebUI, etiquetas claras de disparo térmico (`[Por:TempBat]`, `[Por:Skin]`, etc.) y aviso visible de cambios sin guardar.
- **`v1.5.3-beta` (+ fixes):** Potencia real en batería (`W/mA/mV`, preferiendo `current_now`), relojes CPU en vivo (`L/B/P MHz`), banderas nativas XOS (`Bypass`, `RR-Cap`, `XArena`, `Esports`), prioridad `(BLAST)` en FPS, histéresis real de GPU, `reload` vs `restart` (preservando `busybox sh`), `_backup_prop_once debug.hwui.use_buffer_age`, fix `mksh` de parseo `|` (`IFS='|' read -r`), prioridad `EMERG_*` antes de `LOW_BAT`, tiempo real `dt` en historial, `cmd game help`, muestreo único de potencia y empaquetado LF-safe (`.gitattributes` + `scripts/build_zip.sh`).
- **`v1.6.0` (Estable):** FPS `avg/p5/min` (percentil 5 en juego `>=15 fps`), cadena completa deduplicada de disparadores térmicos (`trig=TempBat>Skin`), persistencia rastreada de `debug.hwui.use_buffer_age` tras reinicio en `service.sh`, aviso contextual en `[T-SAFE]` cuando `rr=off` o `ovrr=0` con Hz fijos, badge `STABLE` y hallazgo empírico documentado de `devfreq-13000000.mali` (siempre `0/64` en XOS 16.3.0; `/sys/class/thermal/` y `/sys/class/devfreq/13000000.mali/*` no legibles en `uid=2000`).

---

## 5. Cómo continuar en Antigravity de PC
1. Clona el repositorio:
   ```bash
   git clone https://github.com/MXND0/GT30PRO-CYBER-PRIME.git
   ```
2. Abre la carpeta `GT30PRO-CYBER-PRIME` como workspace en **Antigravity de PC**.
3. `AGENTS.md` se cargará como guía del proyecto; si inicias una conversación nueva, puedes decirle al agente: *"Lee `HANDOFF_PC_ANTIGRAVITY.md` y continuemos con la siguiente versión"*.
4. Antes de publicar cualquier nueva versión:
   - Ejecuta `sh -n *.sh` (o `bash -n` / `mksh -n`).
   - Actualiza versión en `module.prop`, `cyber_lib.sh`, `service.sh`, `cyber_ctl.sh`, `customize.sh`, `action.sh`, `uninstall.sh`, `games_extra.txt` y `webroot/index.html`.
   - Empaqueta con `sh scripts/build_zip.sh` para generar el `.zip` limpio en `dist/`.
