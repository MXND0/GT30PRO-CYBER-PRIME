# GT 30 PRO CYBER PRIME — Roadmap `v2.1.0`

> Notas persistidas tras el análisis de logs reales (`24–26 dic 2026`, `v2.0.1`) y **pruebas en vivo `uid=2000`** (`28 dic 2026`) en Infinix GT 30 Pro (`X6873` / `MT6897` / Android 16 / XOS 16.3.0, Non-Root `uid=2000`).

## Estado de `v2.1.0` (Implementado)
- App companion retirada; motor nativo `cyber_prime_d` (Rust) + WebUI + notificación shell con íconos embebidos.
- Eliminados `ping_app_sync`, `APP_CMD_EXT` y espejo externo `state.json` (~1,050 forks menos por sesión de 3.5h).
- Histéresis anti-rebote en emergencias `MANUAL` (cooldown mínimo `180s` + margen térmico: Bat `<=42.0°C`, Skin `<=47.5°C`, SoC `<=94.0°C`, HAL `<2`).
- Corte de seguridad `XOS CPU Boost` (`tran_cpupower_mode`) cuando `BAT <= 15%` incluso en `MANUAL` (con aviso único).
- Historial `session_log.txt` con **mediana `p95`**, **`jank%` promedio** y filtro de menú/lobby (`>=40 FPS` en `COMP`, `menu_filtered=1`).
- Aviso único de carga `AC` caliente (`>=39°C` sin Bypass) sugiriendo Bypass Charging.
- Intervalo configurable `HUD_INTERVAL` (`15s | 30s | 60s`) desde WebUI (`hud_interval`).
- Limpiados todos los warnings de código muerto en `engine/src/{games,state,util}.rs`.
- `uninstall.sh` actualizado con fallback `cmd notification snooze --for 86400000` (Android 16).

## Resultados de Pruebas en Vivo en XOS 16.3.0 (`uid=2000`) — Candidatos `Stellar v22.0`
| Candidato | Comando / Recurso Probado | Resultado Real (`uid=2000`) | Decisión |
|---|---|---|---|
| **Bloqueo duro de Hz (`SurfaceFlinger 1035`)** | `service call SurfaceFlinger 1035 i32 1` | **BLOCKED** (`Operation not permitted`) | **NO** en no-root (solo `IS_ROOT=1` opcional) |
| **Modo preferido de pantalla (`cmd display`)** | `cmd display set-user-preferred-display-mode 1224 2720 144.00002 0` | **PARCIAL**: requiere float exacto (`mUserPreferredModeId=1`), pero `mActiveModeId` sigue en `60 Hz` con pantalla estática (NO es lock duro) | **OPCIONAL** como pista extra por juego (junto a `tran_refresh_mode`) |
| **Tríada de constantes globales** | `activity_manager_constants`, `job_scheduler_constants`, `app_standby_constants` | **PASS** (las 3: `PUT_RC=0`, leen exacto y `settings delete` restaura limpio) | **SÍ (`v2.2.0`)** solo en partida con respaldo exacto |
| **No Molestar (DND) por juego** | `cmd notification set_dnd priority` / `off` | **PASS** (`zen_mode`: `0 -> 1 -> 0`) | **SÍ (`v2.2.0`)** opcional por juego con rollback |
| **Benchmark I/O 1 MB** | `dd if=/dev/zero of=/data/local/tmp/cyber_prime/.io_test bs=1048576 count=1 conv=fsync` | **PASS** (`0.003 s`, `333 M/s`) | **SÍ (`v2.2.0`)** en WebUI `[04] MANUAL` |
| **Lectura `Battery Saver`** | `settings get global low_power` | **PASS** (`0`) | **SÍ (`v2.2.0`)** aviso/sync automático |
| **Permisos `com.android.shell` para `app_process`** | `dumpsys package com.android.shell` | **PASS** (`REAL_GET_TASKS`, `MANAGE_ACTIVITY_TASKS`, `ACCESS_SURFACE_FLINGER`, `READ_FRAME_BUFFER`, `WRITE_SECURE_SETTINGS` = `granted=true`) | **SÍ (`v2.3.0`)** helper mínimo Java DEX (`ITaskStackListener`) |
| **Salud UFS (`life_time`)** | `/sys/block/sda/device/life_time` | **BLOCKED** (`Permission denied`) | **NO** en no-root (omitir en UI no-root) |

## Plan de Acción — Integración `Stellar` (`v2.2.0` -> `v2.3.0`)

### Fase 1 — `v2.2.0` (Utilidades seguras + juego + Hz por juego)
1. **Respaldo y Restauración Base64 en WebUI (`[04] MANUAL`):**
   - Exportar/importar `config.conf`, `game_rules.conf`, `game_ts_rules.conf` y `game_labels.conf` como string Base64 copiable (validado en Rust `ctl export_cfg` / `import_cfg`).
2. **DND opcional por juego (`cmd notification set_dnd`):**
   - Añadir campo `dnd` (`0|1`) por juego en `game_rules.conf` (con migración limpia compatible con líneas de 7 columnas).
   - Respaldar `global zen_mode` antes de activar `priority` y restaurar `off` al salir (sin pisar si el usuario ya tenía DND activo).
3. **Tríada de constantes globales en modo juego (opcional, OFF por defecto):**
   - Toggle `ENABLE_BG_CONSTANTS` en `[04] MANUAL`.
   - Al entrar a juego (y solo si no están modificadas previamente), respaldar valores originales en `markers/global.*` (marcando `null` para restaurar con `settings delete`, **nunca** escribir `"null"` literal) y aplicar límites conservadores sin tocar mensajería ni llamadas.
   - Rollback garantizado al salir del juego, en `boot_hygiene` y en `uninstall.sh`.
4. **Modo preferido `cmd display` por juego (complemento opcional de `tran_refresh_mode`):**
   - Mantener los Hz **estrictamente por juego** (nunca global permanente para evitar burn-in/consumo).
   - Leer dinámicamente el float exacto de `dumpsys display` (`144.00002`, `120.00001`, `90.0`, `60.0`) y aplicar `set-user-preferred-display-mode` **solo** mientras ese juego está en primer plano (junto a `tran_refresh_mode`), limpiando con `clear-user-preferred-display-mode` al salir.
   - **Nota honesta en UI:** en no-root XOS 16.3.0 actúa como *preferencia* (no lock duro como `SurfaceFlinger 1035`, que está bloqueado sin Root). Si `IS_ROOT=1`, ofrecer `SurfaceFlinger 1035` como opción experimental con rollback.
5. **Diagnóstico rápido I/O 1 MB (`/data/local/tmp`) y sync `low_power`:**
   - Botón `[TEST I/O 1MB]` en `[04] MANUAL` (`ctl io_bench`) útil para medir latencia antes de usar emuladores.
   - Leer `global low_power` en `telemetry.rs` y mostrar indicador en WebUI (y omitir `XOS CPU Boost` si está activo ahorro de batería del sistema).

### Fase 2 — `v2.3.0` (Reducción fuerte de CPU del daemon)
1. **Helper mínimo `app_process` (`ITaskStackListener`):**
   - Aprovechar que `com.android.shell` tiene `MANAGE_ACTIVITY_TASKS` y `REAL_GET_TASKS` concedidos.
   - Escribir un stub Java clean-room mínimo (~100 líneas) que imprima el paquete foreground por stdout cuando cambie de app, eliminando el polling con `dumpsys activity activities`.
   - Mantener fallback automático al polling actual si `app_process` falla o tras un cambio de ROM.
   - Medir uso de CPU real antes/después en sesión de 30m+ para validar mejora real.

---

## Notas Originales de Arquitectura
- **Dejar fuera la app companion `Cyber Prime`:** tras 3 días de uso real, `app_alive.ts` llevaba 2.5 días sin uso, XOS 16.3.0 hiberna la app en juego (`Hiber/broadcast restricted`) y bloquea colores de texto en notificaciones. Quedarnos solo con **`cyber_prime_d` (Rust) + WebUI en AxManager + notificación shell con íconos propios** es más ligero, confiable y cero mantenimiento.
- **No empaquetar `.zip` al entregar en el teléfono:** entregar siempre la carpeta descomprimida en `/storage/emulated/0/Download/GT30PRO-CYBER-PRIME-v<VER>/` (el usuario empaqueta el `.zip` manualmente).
- **Banner sin número de versión:** mantener [banner.jpg](banner.jpg) sin versión para reutilizarlo entre releases.

## Correcciones y Mejoras Planificadas (`v2.1.0`)
1. **Eliminar overhead de `ping_app_sync` e IPC de la app:**
   - En la sesión de `210m` (3.5h) de Crysis 2, `cyber_prime_d` ejecutó `am broadcast` cada 12s (~1,050 forks innecesarios) aunque la app no se abría.
   - Quitar `ping_app_sync`, `APP_CMD_EXT` y el espejo externo de `state.json` (o desactivarlo por completo en `v2.1`) para reducir uso de CPU en segundo plano.
2. **Histéresis anti-rebote en emergencias de `MANUAL:ESPORTS`:**
   - En la sesión de `98m` de Blood Strike (`24 dic 05:51`), `guard` se disparó **`11 veces`** (`EmergSkin>EmergBat>Manual`) al volver de golpe a `ESPORTS` apenas bajaba ligeramente la temperatura.
   - Añadir *cooldown* mínimo (ej. 3–5 min en `THERMAL_SAFE`) o enfriamiento extra (~4–5 °C por debajo del umbral de emergencia) antes de reactivar `ESPORTS`.
3. **Corte de seguridad `XOS CPU Boost` por batería baja (`<= 15%`) incluso en `MANUAL`:**
   - En `26 dic 23:20` Crysis 2 llegó a `bat_level=1%` (`3693 mV`) con `MANUAL:ESPORTS` y `boost=1`.
   - Forzar apagado de `tran_cpupower_mode` (y aviso discreto) cuando `bat_level <= 15%` y `pwr_mode != BYPASS/AC`, incluso en modo manual.
4. **Métricas de sesión más precisas (`session_log.txt`):**
   - Calcular la **mediana de `p95`** y **`jank%` promedio** de toda la sesión (en lugar de sobrescribir `last_p95` con la última muestra).
   - Separar (o etiquetar) muestras de juego activo vs menús/lobby para evitar promedios sesgados (ej. `Blood Strike 22m: fps=67 | p95=8.4ms`).
5. **Aviso inteligente de carga `AC` en caliente:**
   - En `26 dic 03:47–04:21` Crysis 2 en `AC +8W` bajó a `18–20 FPS`, mientras que en `BYPASS` subió a `44–53 FPS`.
   - Detectar cuando se juega en `AC` con `bat >= 39°C` y `os_bypass_status == 0` para mostrar un aviso sugiriendo activar Bypass Charging.
6. **Intervalo configurable para la notificación shell (`HUD_60S`):**
   - Permitir elegir frecuencia (`15s` / `30s` / `60s`) desde la WebUI para tener la notificación shell casi en vivo sin depender de la app.
7. **Mantenimiento menor:**
   - Revisar y silenciar los 7 warnings de código muerto en `engine/src/{games,state,util}.rs`.
   - Actualizar `AGENTS.md`, `README.md` y `HANDOFF_PC_ANTIGRAVITY.md` al cerrar `v2.1.0`.

## Ideas Evaluadas desde `Stellar v22.0` y `Aimi-AI (Nova-Ultra v8.0)`

> Análisis estático en solo lectura (sin ejecutar binarios ni scripts externos, sin copiar código). El teléfono no estaba conectado durante este análisis, por lo que los candidatos nuevos marcados como "Probar en vivo" deben verificarse con `uid=2000` en XOS 16.3.0 antes de integrarse (política **Zero-Placebo**).

### A. Candidatos REALES para `v2.1+` (Non-Root `uid=2000`)
1. **Helper Java mínimo por `app_process` (`ITaskStackListener` + `TaskFpsMonitor`):**
   - `Stellar` evita hacer polling con `dumpsys activity activities` cada pocos segundos registrando un `ITaskStackListener` por Binder.
   - **Por qué vale oro para nosotros:** reduciría drásticamente el tiempo CPU de `cyber_prime_d` (35m16s en 20h) y detectaría entrada/salida de juegos de forma casi instantánea. *(Probar en vivo si XOS 16.3.0 permite registrar `ITaskStackListener` desde `uid=2000`.)*
2. **Tríada de constantes globales en modo juego (`settings put global`):**
   - `activity_manager_constants`, `job_scheduler_constants`, `app_standby_constants` (p. ej. subir `min_ready_jobs_count`, bajar `max_job_count_active` y desactivar jobs en segundo plano **solo durante partida**, con respaldo exacto en `markers/global.*` y rollback al salir).
   - **Riesgo bajo si se respalda correctamente.** *(Probar en vivo si `uid=2000` tiene permiso y si no afecta notificaciones de WhatsApp/mensajería.)*
3. **Respaldo y Restauración de configuración en Base64 (WebUI):**
   - Exportar/importar `config.conf` + `game_rules.conf` + `game_ts_rules.conf` como código Base64 copiable. Cero riesgo, 100% útil al reinstalar o actualizar módulo.
4. **Diagnóstico rápido de salud/velocidad de almacenamiento (WebUI):**
   - Leer nodos `life_time` de UFS si son legibles en `uid=2000`, más prueba segura de lectura/escritura secuencial de 1 MB y latencia en `/data/local/tmp/` (útil para emuladores como Crysis 2/Winlator).
5. **Control opcional de No Molestar (`cmd notification set_dnd`) por juego:**
   - Alternativa limpia si alguien no usa XArena DND, con respaldo/restauración. *(Probar en vivo en `uid=2000`.)*
6. **Bloqueo directo de modo de pantalla (`SurfaceFlinger` `Mode ID` / `cmd display`):**
   - Como alternativa opcional al override `tran_refresh_mode` cuando XOS ignore el setting. *(Probar en vivo en `uid=2000`.)*
7. **Aviso / detección de `Battery Saver` del sistema y `SCREEN OFF/ON`:**
   - Stellar sincroniza perfiles con ahorro de batería del sistema y al apagar/encender pantalla.
8. **Soporte dual ARM64 + ARMv7 o detección limpia de ABI** (solo si se planea distribuir fuera del GT 30 Pro; para X6873 basta ARM64).

### B. Solo aplicables con Root (`IS_ROOT=1` opcional)
- **Red:** `tcp_congestion_control=bbr` / `tcp_fastopen=3` (`/proc/sys/net/ipv4/*`) — **no escribibles en `uid=2000`**. Además, `Stellar v21.0` terminó retirando tweaks de red en su propio changelog.
- **Kernel/SoC:** `sched_downmigrate`/`sched_upmigrate`, `uclamp`, `devfreq` GPU max OPP, `vfs_cache_pressure`/`swappiness`, `FEAS` (`sched_lib_name`), `posix_fadvise` preloader de librerías del juego, y nodos `bypass_charger` (`/sys/devices/platform/charger/tran_aichg_disable_charger`, `/proc/mtk_battery_cmd/current_cmd`).

### C. Descartados (Placebo, Riesgosos o Anti-Política)
- **`Aimi-AI / Nova-Ultra v8.0` (casi todo):**
  - `debug.sf.*.duration` y `debug.sf.*_phase_offset_ns` (confirmados ignorados en MT6897 XOS 16.3.0).
  - `CMD display` (escrito en mayúsculas en `service.sh`, ni siquiera ejecuta).
  - `uninstall.sh` borra `tran_refresh_mode` sin respaldo (rompe Auto `10000`) y ejecuta `device_config put game_overlay` (bloqueado en no-root).
  - `stop thermal-engine` (peligroso: riesgo real de sobrecalentamiento/daño).
  - `debug.sf.hw`, `persist.sys.NV_FPSLIMIT`, `windowsmgr.max_events_per_sec` (obsoletos/placebo en Android 16).
  - `dumpsys deviceidle force-idle` + `auto_sync_data 0` (afecta apps/mensajería — viola Zero-Debloat).
- **`Stellar v22.0` (partes que NO debemos copiar):**
  - **Telemetría / licencias:** envía el Gmail del dispositivo por TLS (`rustls` + `AccountManager`) a un servidor externo. Nuestro proyecto sigue 100% open source y offline.
  - **`device spoofing` (`resetprop`):** root-only, rompió audio en Stellar Release 5 y conlleva riesgo de baneo en juegos competitivos (`Blood Strike`, `CODM`).
  - **`uninstall.sh`:** ejecuta `cmd settings reset global/secure` por paquete en todo el sistema (muy destructivo).
  - **`debug.hwui.target_gpu_time_percent`:** confirmado inexistente en AOSP `Properties.cpp`.
  - **`gmsDoze` / `killLogger` / `fastcharge 6000mA`:** inestables, agresivos o riesgosos para batería/hardware.
  - **Red en no-root:** `Stellar` mismo solo valida BBR vía `/proc/sys/net/...` (root). No hay tweaks reales de red TCP/ping seguros y sin root en AxManager.

