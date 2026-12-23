# HeishaMon rules with an OpenTherm thermostat

These are the rules I use to control a Panasonic heat pump with an OpenTherm thermostat. They are tailored to my installation; use them as inspiration and adapt the settings and integration to your own system.

## Current version: 2612.15 (2026-12-23; candidate)

See [CHANGELOG.md](CHANGELOG.md) for the changes in each published version.

| File | Purpose |
| --- | --- |
| [HeishaMon_Rules_BlB4.lua](HeishaMon_Rules_BlB4.lua) | Generated, ready-to-load rules (minified from the annotated source) |
| [HeishaMon_Rules_BlB4_commented.lua](HeishaMon_Rules_BlB4_commented.lua) | **Canonical, documented source**; make maintenance changes here and minify before loading |

The `.lua` extension is a filename convention: these files use the **HeishaMon rules language**, including `on ... then`, `@`, `#`, `$` and `?` variables. They are not standard Lua programs.

## My setup

- Panasonic WH-MDC07J3E5 for heating, cooling and domestic hot water with an external tank; radiators and convectors.
- HeishaMon Large (ESP32-S3), currently on a firmware build identified as **4.4.0**. The Rules require `gpio(33)` support for HEMS Dim; verify that capability in the actual firmware build rather than relying on the version number alone. See the firmware requirement below.
- CZ-TAW1 connected to the proxy port; I do not use it actively.
- Honeywell Evohome with an R8810 OpenTherm bridge, connected through an OpenTherm Gateway.
- Home Assistant with Evohome and OpenTherm Gateway integrations. Home Assistant supplies the living-room target and current temperature through the OTGW as normal OpenTherm room values, because Evohome's `chSetpoint` is not suitable as the primary control input for this heat-pump strategy.
- OTGW firmware 6.7 or newer is required for the `RT=` command used to provide Room Temperature (OpenTherm Data-ID 24).
- Heat-pump settings: `Heating_Mode: 1` (direct), `Cooling_Mode: 1` (direct), `Buffer_Installed: 0`, `DHW_Installed: 1`, `Pump_Flowrate_Mode: 0`, `Optional_PCB: 0`, `Z1_Sensor_Settings: 0`.

## What the rules do

1. Adjust maximum pump duty for heating, cooling, DHW and idle operation.
2. Set Quiet Mode based on compressor frequency, runtime, outside temperature, time of day and operating mode; allow an override through the buffer-tank delta setting.
3. Schedule DHW and sterilisation runs, with additional tank-temperature triggers and live-state restoration of HEAT/COOL and compressor-based HP state.
4. Synchronise heat-pump temperatures and operating status with OpenTherm.
5. Control heating demand using filtered `chEnable`, room-temperature difference, outside temperature and runtime conditions.
6. Calculate weather compensation and use TaShift with room-temperature PID correction to adjust the heating target and support longer compressor runs.
7. Control cooling using Home Assistant/OpenTherm enable and water-temperature requests.
8. Handle the weekly clock rollover in compressor and thermostat elapsed-time calculations.

### DHW temperature and anticipation (2612.14–2612.15)

During daytime space-heating demand, anticipate the regular 13:00 DHW check from 12:00 whenever the schedule qualifies. In 2612.15 the schedule remains eligible during the 13:00 hour until DHW starts, eligibility disappears or the hour ends; ordinary DHW starts still occur at the existing 15-minute checks. This resolves the premature handover on 23 December (13:00 anticipation ended, 13:10 DHW began).

`#hwTemp` is initialized from the live tank measurement in timer 1. Every 30 seconds it follows `max(min(#hwTemp, @DHW_Temp), @DHW_Temp - 1)` outside DHW, and follows the actual measurement during active DHW or sterilization. After the representative-input check in timer 1, all live inputs are assumed valid, including tank temperature; non-positive readings are not separately rejected. All DHW temperature decisions, the periodic `#hwTempLast` sample, DHW pump-duty adjustment and OpenTherm DHW temperature use the resulting integer value, without rounding. A 47→46→47 C sensor transition therefore retains 46 C. A larger upward change is followed with at most 1 C lag: after a bad 35 C reading followed by 47 C the tracked value recovers to 46 C on the next sample. A transient low reading can still trigger a decision before it recovers. The filter can act on the first *30-second sample*, not necessarily the first telemetry update. During DHW the shared value may lag the reported sensor by up to one normal sampling interval.

With the normal 50 C target and -8 C delta, 37 C is the early trigger. A first observed downward crossing to 38 C schedules `#hwAnticipationStartTime` three hours later. The predicted window lasts at most 90 minutes and is cleared by actual DHW start, expiry, disabled DHW or the tank being above the one-degree-above-trigger threshold. The nominal four-hour-per-degree cooling rate is installation-specific. The latest prediction expires before midnight (18:59 + 180 + 90 minutes = 23:29), so timer 2 no longer resets the prediction. No new timers, rules, globals or GPIOs.

When `#hwAnticipation = 1`, widen the permitted room overshoot by 0.3 C (not cumulative with GPIO36), also for HEMS Dim hysteresis. Below +0.3 C room deviation, request at least +2 C PID correction; normal TaShift step limits and safety margins still apply. Hold the I component throughout anticipation, while P and D continue to use actual room temperature and the unchanged room setpoint. Anticipation does not directly request HP ON, alter the DHW target or override cooling, defrost or night setback. The correction returns to normal on the next PID evaluation (within five minutes).

### DHW rule cleanup (2612.15)

The existing parameterized DHW rule shares schedule calculations, one start path and one finish path, using local start/finish flags. Normal scheduling and sterilization still run every 15 minutes; Next and inherited recovery run every 30 seconds. Under this installation's HEAT/COOL operating model, start maps COOL to COOL+DHW (5) and otherwise selects HEAT+DHW (4); finish maps COOL/COOL+DHW to COOL (1) and otherwise selects HEAT (0). The previous DHW-only fallback is intentionally removed. HP request still follows the live compressor state. ForceDHW is retried on the next 30-second fast loop if target, OM and HP are confirmed and ForceDHW readback is OFF. The existing 40-active-cycle timeout, confirmation and marker inhibition remain. No additional globals, timers, rules or firmware changes.

GPIO34 (ComfortSkip) is still initialized OFF at boot but is now maintained by HA, without a timer-2 midnight reset. It is only consulted on the comfort day; if HA is unavailable and the last skip remains set, the next weekly comfort check may also be skipped. GPIO35 is still consumed on a DHW request.

### Live-state DHW recovery and simplified Next (2612.13; historical)

On 19 December, electrical sterilization overlapped with a new space-heating run at 14:53:14. At 15:02 timer 5 restored the pre-DHW HP OFF request even though the compressor was running; it stopped at 15:03:05 and the thermostat requested HP ON again. Remove both saved-state globals (`#hpModePrev`, `#hpStatePrev`), including their initialization.

Normal completion, inherited-run recovery and Next timeout now use one restoration path: map actual OM 3/4 to HEAT (0), 5 to COOL (1), preserve other modes; set `#hpStateReq = #cpState > 0`, `#hwState = 0` and reset the existing PID handover/overshoot counters. Timer 4 resumes its normal heating/cooling decisions. A stopped compressor now requests HP OFF even if HP was previously ON (including circulation-only operation in cold weather). Recovery from state 3 remains independent of DHW enable.

Next retains the 49/50 C marker and the existing start interlocks. Timer 8 retries OM/HP commands as before; DHW retries the target write if necessary. A single positive `#hwNextForce` counter expires after 40 active fast cycles (about 20 minutes total, paused during defrost/DHW disable). ForceDHW is sent only after target/OM/HP readback and while its own readback is OFF, at most once per four cycles (two minutes). A valve/sterilization confirmation or target reached confirms that no more force attempts are needed. A timeout with marker still 49 uses -1 to clear it without starting another extra run. This replaces the two separate positive/negative timeout phases; the repeat behavior of ForceDHW on hardware must still be verified. No changes to the normal schedule thresholds, sterilization scheduling, TaShift, PID, pump, quiet mode, timer intervals or thermostat logic. No new rules, timers, GPIOs or globals; two fewer globals.

Host verification of the translated rule: 5,184 completion/recovery combinations, 20,480 ordinary scheduling comparisons against 2612.12, sequential HEAT/COOL Next, readback delay, retry spacing, timeout and marker clearing, defrost/DHW-disable pause, and confirmation at the deadline. The commented/loadable sources match; all rules other than boot, timer 1 (removed saved-state initialization) and DHW are unchanged. Device parser and field validation remain pending.

### Recover DHW inherited at Rules reload (2612.12, historical)

A field test on 17 December confirmed that reloading 2612.11 during an active DHW run lets the Panasonic finish but leaves `#hwState = 3` indefinitely. The same missing transition is present in 2612.08. Timer 1 is unchanged: it records state 3 if the DHW valve is active at reload. Timer 8 suppresses both OM and HP state commands while in state 3. At the 30-second DHW evaluation, once the valve returns and neither defrost nor sterilization is active, set state 0 and reset PID handover/overshoot counters. Recovery is independent of DHW enable.

The previous OM and HP state cannot be recovered after a reload. Adopt actual HP on/off state as at normal startup, without a separate start/stop decision. Map Heat+DHW (4) and DHW-only (3) to Heat (0), and Cool+DHW (5) to Cool (1). Other modes are preserved. Normal thermostat control in timer 4 resumes its existing start/stop decisions; no forced ON during recovery. No added telemetry checks or initialization changes in timer 1, no new variables, rules, GPIOs or timers. An already finished run before the new Rules load is not identifiable as inherited; inspect live OM/HP state in that case.

Host tests of the simplified translated DHW bodies: 576 inherited-state combinations (modes, HP state, defrost, valve, sterilization, DHW enable and invocation); 12,288 ordinary DHW comparisons against 2612.11. Timer 1 is identical to 2612.11, both command guards and annotated/loadable equivalence verified. Actual device parser/jump-limit acceptance and a reload-during-DHW field test remain pending.

### Unified DHW rule (2612.11)

DHW scheduling and DHW Next now share one rule, `DHW($hwPeriodic)`, immediately below timer 5. Timer 5 invokes `DHW(1)` every 900 seconds for the regular schedule, low-temperature and temperature-drop checks, sterilization, ordinary completion and the tank-temperature sample. Timer 8 invokes `DHW(0)` every 30 seconds, after normal command writes, for the 49 C marker, confirmation, ForceDHW and timeout. Only the fast path advances the confirmation counter. Separate conditional blocks select a local action (0 none, 1 start, 2 restore, 3 timeout restore); a single shared start/restore section performs it. Regular housekeeping remains after dispatch and only on the slow path. No new timer, GPIO or global; two fewer rule blocks (18 vs 20), one additional local action variable and one parameter. All 2612.09/10 thresholds, timing, interlocks and commands are retained.

Host behavioral comparison of the actual old/new DHW bodies (translated for a test harness with mocked telemetry and command callbacks): 60,000 randomized single-call comparisons and a five-call sequential marker/readback/force/valve/completion scenario matched final global state, command/log order and timer calls. Annotated and loadable source match after stripping comments and whitespace. The separate branch structure avoids a single enclosing jump over the whole DHW body; actual target Rules bytecode compilation and the 255-instruction jump-range check remain pending, as does field validation. Reload initializes I as before.

### Morning stop gate and directional TaShift anti-windup (2612.10)

- Timer 4: allow the existing sustained room-overshoot stop from 09:00 instead of 10:00 (`%hour >= 9`); the 10-minute overshoot delay, minimum compressor runtime, outside-temperature gate, restart override and alternative stop conditions are unchanged. The unrelated DHW quiet-mode time window is unchanged.
- Timer 9: retain all integral eligibility gates and internal +/-5 C anti-windup. Block only a negative I update when reported compressor frequency is above zero and below 21 Hz, Z2 does not directly override the PID target, the rounded/clamped candidate PID target (including the existing Z2 baseline adjustment) is below the actual Z1 request, and the 1 C downward step would violate TaShift2's existing 1.8 C outlet margin. Positive integration remains eligible to unwind I. The 10/15-minute handover/step wait is not treated as saturation. This is a conservative physical-veto test, not a change to TaShift itself.
- Evidence: 16 December field log (288 timer-9 evaluations): I fell from -1.534 to -3.027 C; -0.983 C net during the first run. At 09:00 the room was about 0.8 C above setpoint and I was about -2.0 C, versus -2.517 C at 10:00. 74 of 93 negative updates occurred at 19–20 Hz with the actual Z1 target higher than the PID target. This last statistic is diagnostic, not proof that all those updates meet the new physical-veto condition.
- One new local diagnostic variable (`$pcDownBlocked`); no globals, rules, GPIOs or timers added. Gains, D calculation, clamps, DHW Next, TaShift and GPIO36 unchanged. Offline predicate checks passed, including direction, frequency, Z2 and the outlet-margin boundary. A fixed-input replay of the December 16 log reproduced the old final I to within 0.0004 C; the new predicate would have vetoed 73 observed negative updates using logged I, and replay with recalculated I produced about -1.64 C instead of -3.03 C (63 vetoes). This holds historical telemetry and compressor behavior fixed, so is not a prediction of closed-loop behavior or of the earlier stop gate. Device parser/jump-limit acceptance and field validation are pending; a Rules reload initializes I to zero.

### DHW Next (2612.09)

DHW Next uses the installation-specific DHW target 49 °C as a one-shot request (normal target 50 °C, delta −8 °C). Set 50 °C to cancel before acceptance. Timer 8 evaluates every 30 s; the extra request waits for both #cpState and reported compressor frequency to be zero, no defrost/sterilization, DHW enabled and matching requested/actual operating state. Regular timer-5 triggers retain priority and use 50 °C for their thresholds when the marker is present. A regular or already-active DHW run can consume the marker. Restore 50 °C, save/restore operating mode and HP state, wait for readback, and issue ForceDHW once if needed. If the tank is already at target, clear the marker without a run. One new global (#hwNextForce), one local ($hwTarget), three shared subrules, no new GPIO/timer. Confirmation timeout is approximately ten minutes per phase (paused during defrost or DHW disable); retry inhibition remains until the marker clears if restoration fails. Existing 2612.08b TaShift diagnostics are retained. The 49 °C target is reserved for this installation, not a general-purpose DHW setting. Device parser/jump-limit acceptance, command readback, forced start, cancellation, timeout, normal DHW/sterilization and restoration require field validation.

### Night setback integral hold (2612.08)

Timer 9 adds `#rtSetpoint >= 17` to the existing integral eligibility gate. Installation convention confirmed by the author: night setback is 16 C and normal living-room heating uses 18 C or higher. The 17 C boundary is installation-specific and must be reconsidered if that convention changes. This prevents negative integral accumulation when heating other rooms or starting early while the night setpoint remains active. P and D continue normally; negative integration during normal heating remains permitted subject to existing anti-windup. No time window, new variables or timers. Kp = 1.6, Ki = 0.05, Kd = 3 h, EMA, limits, DHW finishing eligibility, TaShift and all other control logic remain unchanged.

The 12 December field discussion identified negative I accumulation during early HEAT operation at the 16 C night setpoint and prolonged room-temperature deficit afterwards. The author confirmed 2612.07 was loaded and running. 2612.08 compilation and field validation are pending; verify I hold during active night heating and resumption at normal setpoint, including signed integration and stable compressor operation. Reload still initializes I to zero.

### PID gain and DHW finishing refinement (2612.07)

Timer 9 raises Kp from 1.2 to 1.6 (+33%) to improve response to room error and setpoint steps. Integral eligibility changes from `#hwState < 1` to `#hwState < 2`: electrical DHW finishing/sterilization no longer blocks integration when the compressor is actually providing space heating. All other eligibility checks, Ki, Kd, EMA, limits, anti-windup, timers and TaShift remain unchanged. No new variables or timers. Loading the Rules resets the integral to zero, as before; account for this when comparing field behavior.

The author reported 2612.06 loaded and running on 10 December; the 11 December field discussion reports stable heating, overnight and DHW integral hold and a preserved living-room setpoint. It also identified delayed integration during electrical DHW finishing and weak response to a morning setpoint increase. These observations motivate the two changes; 2612.07 was loaded and running according to the author; see the 2612.08 section for subsequent observations. Physical HR92 closure and defrost behavior remain to be verified.

### Compressor-based integral hold (2612.06)

Timer 9 computes P from valid room temperature and setpoint, and D from valid measured room temperature regardless of heat-pump operating state. D history resets only for invalid room-temperature samples. I integrates only when the compressor is running for space heating (`#cpState > 0`, heating mode, DHW idle, valve in Room, no defrost). Otherwise the last integral contribution is retained. No time window, CH demand or room-error threshold is used. Gains, EMA, clamps, anti-windup, timing and TaShift are unchanged. Integration samples the operating state every five minutes; it is not runtime-weighted.

The installed HA automation now uses local Ramses zone overrides rather than Evohome system OFF. See [DHW HR92 automation](docs/DHW-HR92-AUTOMATION.md). The living-room setpoint must remain meaningful during DHW; the old 12 C system-OFF workaround is removed. Individual zone override and reset were tested; full DHW cycle and multi-zone operation remain to be validated. The author confirmed 2612.06 loaded and running; see the 2612.07 section for subsequent field observations.

### PID Controller naming (2612.05)

The current controller uses the two-letter functional prefix `pc` (PID Controller), replacing `pi` in all five global and fourteen local identifiers, including `#pcCorrection`, `#pcIntegral`, `#pcStepTime`, `$pcKp`, `$pcKi` and `$pcKd`. Only names and current source comments change; the historical PI sections below retain their original terminology and identifiers. See [naming convention](docs/RULES-NAMING-CONVENTION.md). External diagnostics that refer to old `pi` variable names must use the new names.

### Integral eligibility (2612.05)

Timer 9 no longer requires `#rtDelta <= #rtUpperThreshold` to integrate. This condition originated in 2611.01 as a proxy for living-room heat availability (not a valve measurement), and was changed from 0.2 to 0.21 °C in 2611.19. It also prevented a positive I term from decreasing when the room was more than 0.21 °C above target, particularly relevant with GPIO36 allowing sustained heating up to the widened 0.51 °C stop threshold. Remove the condition entirely (option A): signed integral adjustment is allowed above the threshold, including negative I if justified. The existing aggregate demand, heating mode, DHW, valve and defrost conditions, outer PID validity gate, conditional output anti-windup, I and total output clamps, gains, rounding and timing are unchanged. Retain I overnight and across interruptions to preserve correction of structural weather-curve mismatch; no daily reset or decay. The original concern remains: other zones may demand heat with the living-room valve closed, so monitor negative integral accumulation and comfort under that condition. This is a candidate refinement, not evidence that every observed target variation is caused by I. See #26.

### Schedule Anticipation (GPIO36, 2612.04)

Configure GPIO36 as an unused output with Rules access and MQTT command/state support. GPIO36 is initialized OFF at Rules boot. Exactly 1 enables an additional 0.3 °C comfort margin; all other values use the normal thresholds. In timer 4, the four temperature-dependent start thresholds (0.21, 1, 0 and 2 °C) become −0.09, 0.70, −0.30 and 1.70 °C respectively. The 07:00 exception and all other demand, timing, outdoor-temperature and restart eligibility checks remain unchanged. In timer 8, the sustained room-overshoot timer uses 0.51 °C instead of 0.21 °C; the existing 10-minute stop delay is unchanged. The absolute 1.5 °C stop condition, PID, HEMS Dim hysteresis, compressor-off TaShift, DHW, defrost and cooling are unchanged. Timer 8 evaluates the stop threshold every 30 seconds; timer 4 evaluates starts every 60 seconds. No additional globals, timers, watchdog or timeout. If HA leaves GPIO36 ON, only these bounded margins remain active; normal autonomous protections still apply.

HA schedule logic is separate (blb4github/PET10-infrastructuur#15): within 60 minutes of the next scheduled switchpoint, request ON if the next setpoint rises and current room temperature exceeds the actual setpoint, or if it falls and room temperature is below the actual setpoint; otherwise OFF. No room-setpoint manipulation. Reapply desired state on HA restart; use non-retained commands. Verify pin mapping, boot/reconnect behavior and firmware parser acceptance on the target device. This PR implements the Rules only.

### Room PID correction (2612.03)

Timer 9 retains Kp = 1.2 and Ki = 0.05 per five-minute sample. The derivative acts on measured room temperature, using an EMA of the hourly temperature trend (alpha = 0.08, approximately 60 min), Kd = 3 h and a ±1 °C D clamp. The total output remains limited to ±5 °C and rounded; conditional anti-windup includes D. Boot and suspended/invalid samples reset trend history; the first valid sample seeds it without a derivative impulse. During DHW the previous integral and correction remain held. TaShift2 permits a downward 1 °C target step only when outlet is no more than 1.8 °C above the proposed target (previously 0.8 °C). Existing handover timing and active overshoot protection remain unchanged. Candidate tuning requires on-device and field validation; a lower compressor frequency is not guaranteed.

### TaShift/PI handover (introduced in 2611.06)

Historically, Rules 2611.06 combined the established 2610.08 compressor-start and defrost behavior with the room-temperature PI controller from 2611.01 (timer 9, P=1.2, I=0.02 per five-minute cycle, no D). The heating target is transferred toward the weather-compensation-plus-PI request in **steps of at most 1 °C**. Each step requires the compressor frequency to be at or below `#CompFreqTarget` after at least two minutes, **or** a newly started 15-minute timeout since the last step. Outlet overshoot safeguards and direct Zone 2 request overrides remain in place.

The preceding 2611.05 candidate could not be loaded because it exceeded the Rules engine's **127-variable limit**; 2611.06 removed redundant state/temporary variables. The author confirmed that 2611.06 loaded and heated the home, and merged the fix. See [2611.06 technical notes](docs/TA-SHIFT-2611-06-REVIEW.md).

### Startup initialization in 2611.07

A firmware-startup log from 15 November 2026 showed `timer=1` running before all relevant heat-pump data had been received. Values including `#OutsideTemp` and `#HPStateP` became `NULL`. The same session showed frequent `SetHeatpump` ON/OFF commands; **the causal link was not established conclusively**.

Version 2611.07 addresses the initialization race:

- `System#Boot` initializes local rule state and schedules **only `timer=1` after ten seconds**.
- `timer=1` uses `isset()` to wait for five selected heat-pump fields (`@Heatpump_State`, `@Operating_Mode_State`, `@Outside_Temp`, `@Z1_Heat_Request_Temp`, `@Compressor_Freq`) and three OpenTherm inputs (`?roomTempSet`, `?roomTemp`, `?chEnable`).
- If any checked value is unavailable, it logs `timer=1: waiting for HP / OT values` and retries after **five seconds**. It does not start the dependent periodic timers.
- After successful initialization, it schedules timers 2–10 in their **existing order and original normal-boot cadence**. The application logic, TaShift and PI controller are unchanged.

The guard is deliberately limited to those eight representative values; once they are available, the remaining inputs (including DHW inputs) are assumed ready. From 2612.15, all `isset()` checks are confined to timer 1. This is a representative-input check, not a blanket test for every register. See [2611.07 startup notes](docs/STARTUP-2611-07.md) and [CHANGELOG.md](CHANGELOG.md).

### PI correction and readability updates (2611.08–2611.10)

**2611.08 changed the actual controller behavior** (compared with 2611.07):

- `timer=9` uses `Kp = 1.2` and **`Ki = 0.05` per five-minute sample**; it is a PI controller without a derivative term.
- `#PIDintegral` now stores the **I contribution itself in degrees Celsius of heating-target correction**, not the accumulated room-temperature error. The integral is independently limited to **±5 °C**, regardless of `Ki`. The **total PI correction** is also limited to **±5 °C**.
- Conditional anti-windup avoids integrating further into total-output saturation while allowing the integral to unwind when conditions permit. The integral is retained when room heating is unavailable, during DHW or defrost interruptions and across setpoint changes. The final PI correction is rounded to whole degrees.
- The prior `Ki = 0.02` with an accumulated-error clamp of ±50 had inadvertently limited the integral contribution to ±1 °C. These independent limits correct that coupling.
- Versions **2611.08 and later require a Rules engine with more than 127 variable slots**, as well as support for `gpio(33)`. A successful Rules load was observed with 131/255 slots in the 2611.08 test; it does not guarantee compatibility with other firmware builds.

**2611.09** reintroduced descriptive local variables, including `Kp`, `Ki`, the independent PI/I limits and four weather-compensation curve parameters (`Ta1`, `Ta2`, `Tb1`, `Tb2`). These improve readability without an intended change to the underlying weather-curve formula.

**2611.10** is the agreed **style and documentation revision** of 2611.09. All 16 Rules retain their existing order, scheduling and executable control logic; changes are formatting and explanatory comments. Maintenance uses the annotated file as the single source of truth. The loadable file is generated with the [HeishaMon rules minifier](https://github.com/klaashoekstra94/heishamon_rules_minify). See [Rules coding style](docs/RULES-CODING-STYLE.md) for the formatting and documentation conventions.

### TaShift refactor and DHW-safe PI control (2611.11–2611.13)

**2611.13 established the controller structure retained through 2611.19.** Version 2611.16 makes two targeted stability changes to the target calculation (see below); it is not a behavior-preserving rename-only release. It retains the established compressor-start, defrost, outlet-temperature and Zone 2 safety behavior while reorganizing TaShift to respect the Rules engine's **255-instruction conditional-jump limit**:

- `TaShift()` checks the existing heating/DHW/defrost gate, computes the effective `$WCS` once when the compressor is running, calculates the preliminary Zone 1 target, then calls `TaShift2($WCS)`.
- `TaShift2($WCS)` handles the controlled PI handover, outlet-temperature corrections, direct Zone 2 override and final Zone 1 write. There are **17 Rules** in total (up from 16 in 2611.10). The two subrules were reported as 193 and 173 compiled instructions respectively; the conditional-jump check is a **per-jump** limit, not a maximum total ruleset size.
- The first PI step can occur after 2 minutes when compressor frequency is at or below `#CompFreqTarget`, or after 15 minutes. Subsequent steps use 10 minutes at/below the frequency target or a 15-minute escape, with at most 1 °C change per accepted step. The existing outlet and Zone 2 safeguards still apply.
- `timer=9` **holds both the integral and PI output** during DHW and while Evohome temporarily presents its 12 °C OFF setpoint. Integration resumes only when DHW is finished, the three-way valve is back in heating position and the normal setpoint has returned.
- After a Rules-managed DHW cycle finishes, `timer=5` resets `#TaPIStepTime`, `#TaDeltaTimer` and `#TaDelta` to restart the PI handover and outlet overshoot tracking cleanly.

**Development history:** 2611.11 had an oversized conditional jump (about 360 instructions) and was rejected by a firmware build checking the 255-instruction limit. Version 2611.12 used an intermediate 24-Rule split; 2611.13 replaces that with the simpler two-part structure. Neither candidate superseded the then-working 2611.13 ruleset.

The author confirmed **2611.13 and subsequently 2611.14 running on HeishaMon**; those are load/running observations, not long-term heating, cooling and DHW validation. The supplied 2611.15 files have been compared for identical executable content, but no separate 2611.15 on-device test has been reported yet. See [technical release notes](docs/TA-SHIFT-2611-13.md) and [CHANGELOG.md](CHANGELOG.md).
### Naming and PI readability (2611.14–2611.15)

Version **2611.14** applied the naming decisions from the [2611.13 variable inventory](docs/RULES-NAMING-INVENTORY-2611-13.md) to the annotated Rules only: **61 identifiers renamed** (55 accepted proposals and six author-selected alternatives); `#Time`, `#chEnable` and `#chEnableChangeTime` remain as before. Names follow the [two-letter functional-prefix convention](docs/RULES-NAMING-CONVENTION.md), including `pi`, `rt`, `wc`, `hw`, `hp`, `cp`, `ch` and other domains. The author reported 2611.14 running on HeishaMon.

Version **2611.15** publishes **both the annotated and loadable source** with the approved names and simplifies the equivalent PI expressions in `timer=9`:

- `#rtDelta` continues to mean **actual room temperature minus setpoint** for the heating and GPIO hysteresis logic. The PI error is now written directly as `$piError = #rtSetpoint - #rtTemp`, positive when the room needs more heat.
- Separate explicit I-contribution limits (`$piIMin = -5`, `$piIMax = 5`) and overall PI-output limits (`$piMin = -5`, `$piMax = 5`) replace limits calculated using `* -1`. Gains remain `$piKp = 1.2` and `$piKi = 0.05` per five-minute sample.
- The conditional anti-windup, PI hold during DHW/temporary OFF, integration guard, numeric bounds, timer scheduling and heat-pump control decisions remain unchanged.

The supplied annotated and loadable 2611.15 files have **identical executable token streams**. After mapping approved names, the control expressions outside timer 9 are identical to 2611.13; the PI rewrite is algebraically equivalent under the maintained room-delta invariant. See [CHANGELOG.md](CHANGELOG.md).

### Target stability refinements (2611.16)

Version **2611.16** was loaded on the author's HeishaMon on 2026-11-18. Subsequent field observations motivated the changes in 2611.17–2611.19. The purpose is to address two types of target oscillation observed on 2611.15:

- **A — Prevent premature 1 °C target reductions during long compressor runs:** `TaShift2` now checks the measured outlet temperature against the **proposed lower target + 0.8 °C**, instead of the **current target + 0.8 °C**. This should avoid PI immediately undoing a target increase applied by overshoot protection. The maximum 1 °C PI step, existing 10/15-minute timing and overshoot safety rules are unchanged. **Monitor whether a previously elevated target can still decrease in reasonable time**, since this condition can hold it higher for longer.
- **B — Add modest hysteresis when the compressor is stopped:** `TaShift` retains a previously active `#taShift = -5` while `#rtDelta > -0.15 °C`, instead of only while `#rtDelta > 0 °C`. This should suppress short 5 °C target increases caused by temperature rounding near the room setpoint. The existing compressor-off time/outside-temperature condition still governs whether the low shift is held.

The loadable and commented 2611.16 files have matching executable code. Other Rules and the PI formulation in `timer=9` are unchanged compared with 2611.15. On-device loading was confirmed; long-term field validation remains ongoing. See [the complete observation, rationale and follow-up test plan](docs/TARGET-STABILITY-2611-16.md) and [CHANGELOG.md](CHANGELOG.md).

### Pump command reduction and room-temperature stop filtering (2611.17–2611.19)

**2611.17** staggers the first `timer=6` pump update from 40 to **47 seconds** after startup initialization (its 60-second recurrence is unchanged). During normal space heating, with defrost inactive and `@Pump_Flow >= 8`, `$puLimitCheck` suppresses a `SetMaxPumpDuty` command unless the **actual** `@Pump_Duty` reaches the lower of the current and computed maximum duty. This avoids cycling a limit that the Panasonic is not using. The original DHW, defrost, cooling, compressor-idle and low-flow behavior is preserved. This reduces unnecessary pump commands; it is not proof that earlier closely spaced commands caused unacknowledged temperature requests.

**2611.18** adds `#rtHighStartTime` and requires the room delta to remain above the upper threshold for **10 minutes** before the ordinary overtemperature OFF branch in `timer=4` can run (only from 10:00 onward and still subject to its existing compressor, outside-temperature and restart guards). `timer=8` records the start minute and resets it whenever the delta returns to or below the threshold. Existing independent triggers at `#rtDelta > 1.5` and sustained `#chEnable == 0` are unchanged.

**2611.19** centralizes the five common room-temperature upper-bound comparisons into `#rtUpperThreshold = 0.21 °C` (previously individual literal `0.2` comparisons): the overshoot timer, restart permission, compressor-off TaShift, GPIO33/Dim demand hysteresis and PI-integrator eligibility. The distinct comparison operators (`<`, `<=`, `>`) remain unchanged. The chosen value is slightly above the observed quantized `+0.203125 °C` reading.

The author reports **2611.19 running on HeishaMon**. Its longer-term compressor cycling, room comfort, DHW/defrost and target-write acknowledgement still require field observation; see the single combined [changelog entry](CHANGELOG.md).

### Compressor start stability (2612.02)

The compressor-off `TaShift` keeps the low request (`#taShift = -5`) while `@Main_Inlet_Temp > 25` °C, independent of outdoor temperature. At 25 °C or below the existing conditions govern the target increase. This is not a hard compressor inhibit; native Panasonic control and direct Zone 2 overrides remain possible.

The direct overshoot correction in both `TaShift` and `TaShift2` now uses `ceil(@Main_Outlet_Temp - 1.8)`, matching the existing sustained-overshoot calculation. At integer outlet temperatures this raises the calculated target by 1 °C relative to the old formula. Existing bounds, PI-phase 1 °C step limit, 3 °C direct threshold, 80 s timer and 130 s warm-weather startup phase remain unchanged. The change does not guarantee an overshoot below 2 °C after all limits or communication delays.

Field validation: check the compressor-off target with inlet above and at/below 25 °C, including colder conditions; observe the next warm-weather starts and compare confirmed target, inlet/outlet, frequency and uninterrupted overshoot duration. Verify normal heating, intended compressor stops and DHW/defrost remain unaffected. On-device compilation and validation are pending.

### DHW comfort overrides (2612.01)

Configure unused GPIO34 and GPIO35 as outputs (no physical load). GPIO33 is unchanged. GPIO34=1 suppresses only the default Wednesday comfort check; GPIO35=1 enables the same comfort check on any day, overriding Skip. The normal temperature, start-hour, defrost and DHW-enable conditions still apply. Regular DHW and sterilization conditions are independent. Both pins are cleared at Rules boot. From 2612.15, HA owns GPIO34 after boot (no timer-2 day reset); the shared DHW rule clears GPIO35 when it requests a DHW run. Extra is consumed on request, not confirmed completion; externally initiated DHW is not covered by this reset. HA commands must be non-retained. Set Skip on the comfort day before the schedule check, or clear it from HA outside that day. A late skip may allow one comfort run; if HA is unavailable an earlier skip may persist until HA resets it or rules restart. Verify GPIO status feedback, boot defaults and bytecode acceptance on the target firmware before deployment. No firmware change or new timer/global variable is intended.

## OpenTherm room values

The room setpoint and current room temperature are transported as their normal OpenTherm values instead of encoding room temperature in `maxRelativeModulation`.

- `?roomTempSet` is the room setpoint (OpenTherm Data-ID 16). In this setup Home Assistant writes the living-room target temperature to the OTGW with `BS=<temperature>`. The rules limit the resulting setpoint to 10–22 °C.
- `?roomTemp` is the current room temperature (OpenTherm Data-ID 24). Home Assistant writes the living-room current temperature to the OTGW with `RT=<temperature>`. The `RT=` command requires OTGW firmware 6.7 or newer.
- If the thermostat does not itself provide Data-ID 24, the OTGW can be configured to provide it as an alternative Data-ID (`AA=24`).
- `?chEnable` is the Evohome heating-demand signal in **normal mode** (GPIO33 != 1); short off periods are filtered by the rules with a delay greater than 15 minutes. In **Dim mode** (GPIO33 == 1), internal demand is determined from room-temperature hysteresis instead.

The old use of `?maxRelativeModulation` as an encoded room-temperature transport is no longer used.

### Filtering the room temperature upstream

In this installation the Evohome/ramses room-temperature value occasionally shows short, non-physical spikes or dips. Because `?roomTemp` is used directly by TaShift and the thermostat logic, such glitches can otherwise cause a short target-temperature jump.

Home Assistant therefore filters the raw living-room temperature before sending it to the OTGW with `RT=`. The current setup uses a Home Assistant `filter` sensor with a `lowpass` filter, `time_constant: 15` and `precision: 2`, and the OTGW automation rounds the filtered result to 0.1 °C before sending it. This filtering is installation-specific and is not part of the HeishaMon rules themselves.

## Firmware requirements (GPIO33 and Rules variables)

**Important:** this ruleset uses `gpio(33)` in timer 8 **and requires more than 127 Rules variable slots as of 2611.08**. Conditional jumps must also fit the Rules bytecode's 255-instruction offset; use firmware that detects and rejects oversized conditional jumps rather than silently accepting a corrupted control path. Verify both features in the firmware actually installed; the version label alone is insufficient. The 2611.08 load log showed 131/255 slots on a suitable build. Confirm GPIO support before using HEMS Dim mode.

**Earlier compatible custom firmware release (historical reference):** [HeishaMon Large – GPIO + synchronous webserver (`blb4-gpio-webserver-1.0.0`)](https://github.com/blb4github/HeishaMon/releases/tag/blb4-gpio-webserver-1.0.0). This is an author's pre-release build with extended GPIO support, built from commit [`20df324`](https://github.com/blb4github/HeishaMon/commit/20df32456cdb5a189d614e9424b73c099a19f5dd) and published with the firmware artifact `Heishamon-firmware-Alpha-20df324.zip`. It provides the GPIO functionality needed for the Rules 2610.08 and later HEMS Dim feature. It also contains experimental improvements to the synchronous webserver; it is **not an official upstream HeishaMon release**.

The firmware source is in the [blb4github/HeishaMon fork](https://github.com/blb4github/HeishaMon). The linked pre-release documents an earlier known GPIO-capable build, **not** the firmware now running in the author's installation. When using that earlier release, download its specific firmware attachment; for firmware 4.4.0, verify GPIO support and compatibility with your hardware before flashing.

Firmware without the required Rules GPIO support may fail to parse or evaluate `gpio(33)`; do not assume that a normal build will silently ignore Dim mode. The other parts of this ruleset also depend on the HeishaMon 4.x Rules and OpenTherm functions mentioned above.

## HEMS Dim mode on GPIO33 (2610.08)

Timer 8 uses `gpio(33)` to select how the internal `#chEnable` heating-demand state is determined:

- **GPIO33 is exactly 1 — HEMS Dim mode.** Evohome `?chEnable` is ignored for this demand calculation. Instead the room-temperature difference `#rtDelta = #rtTemp - #rtSetpoint` controls `#chEnable` with hysteresis: heating demand becomes **1 below the room setpoint** (delta < 0 °C), becomes **0 above the room setpoint by more than 0.2 °C** (delta > +0.2 °C), and **retains its previous state** between those thresholds. The normal Evohome off-delay is cleared in Dim mode.
- **GPIO33 is anything other than 1 — normal Evohome mode.** Heating demand follows `?chEnable`; transient Evohome off signals are filtered, requiring an off period of more than 15 minutes before clearing an active `#chEnable`.

Whenever `#chEnable` changes, timer 8 updates `#chEnableChangeTime`; the normal elapsed-time bookkeeping is retained. **This does not directly switch the heat pump on or off**: timer 4 still applies room-temperature, outside-temperature, compressor-runtime, overnight and other conditions before changing the required heat-pump state. In particular, turning on Dim mode is not an unconditional or immediate heat-pump stop.

The 2610.08 Dim behaviour supersedes the simpler GPIO33 heat-demand block from 2610.05/2610.06.

## Startup protection (2610.07 and 2611.07)

The `on @Main_Outlet_Temp` handler originally called `TaShift()` only when `isset(#Time)` was true. Since 2612.15, boot initializes `#Time = -1` and the event checks `#Time >= 0` instead; old TOP6 debug logging is removed. Timer 1 initialises `#Time` and adopts the current heat-pump state, including `#cpState = 2` if the compressor is already running at startup. This prevents the outlet-temperature event from calling TaShift before timer 1 has initialised the rules' state.

This is **an initialisation-order guard**, not a three-minute ban on lowering the heating target. As of 2611.07, `timer=1` also gates the startup of periodic timers 2–10 on eight checked input values. Event-driven Rules, including the `@Compressor_Freq` handler, are not themselves delayed by this timer gate; boot logs should still be reviewed after firmware upgrades.

## Other integration values to check

- `?dhwEnable` enables the rules' DHW control.
- `?CoolingEnable` enables cooling and is smoothed by the rules. Home Assistant supplies `?coolingControl` from its dew-point calculation; the rules apply further water-temperature limits. Configure this external calculation for your installation.
- `@Z2_Heat_Request_Temp` provides a heating-target override: 15–25 corresponds to a −5 to +5 °C shift around 20; values above 25 request a direct temperature.
- `@Buffer_Tank_Delta` below 4 overrides Quiet Mode.
- Review the DHW settings (including `#DHWComfortDay` and `#DHWSterilizationDay`), weather-curve settings, fixed upper curve temperature (36 °C), GPIO33 wiring/mode and pump settings before use.

## Loading and editing

1. Save a copy of your existing rules and check the settings and integration above.
2. Load the contents of `HeishaMon_Rules_BlB4.lua` into the HeishaMon rules editor, without Markdown fences.
3. Check the boot log for `BLB Heishamon_rules_2612.09.lua`. If some inputs are not ready, look for `timer=1: waiting for HP / OT values` and confirm the periodic timers start once initialization succeeds. Check the Rules engine supports more than 127 variable slots and `gpio(33)`.
4. Verify that `#OutsideTemp` and `#HPStateP` are numeric, `?roomTempSet` and `?roomTemp` contain the intended values, and unwanted repeated `@SetHeatpump` commands do not occur.
5. Monitor real operation, including heat-pump starts, compressor frequency, target temperature and defrosts. A successful load does not by itself validate physical control behavior.

For edits, work **only** in `HeishaMon_Rules_BlB4_commented.lua`, then generate `HeishaMon_Rules_BlB4.lua` using the [HeishaMon rules minifier](https://github.com/klaashoekstra94/heishamon_rules_minify). Do not maintain the two files independently. Confirm executable equivalence after minification and review the [coding style](docs/RULES-CODING-STYLE.md).

> Usage is at your own risk. These are personal control rules, including installation-specific heating, cooling and hot-water settings.

Thanks to [HeishaMon](https://github.com/Egyras/HeishaMon), [@CurlyMoo](https://github.com/CurlyMoo) for the rules functionality and [@fbloemhof](https://github.com/fbloemhof) for the documentation inspiration.

Licensed under the [MIT License](LICENSE).
