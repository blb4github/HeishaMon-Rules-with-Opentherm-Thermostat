# Changelog

## 2612.15 — 2026-12-23 (candidate)

- Replace DHW EMA with immediate downward integer tracking and 1 C upward hysteresis outside DHW, using max(min(#hwTemp, @DHW_Temp), @DHW_Temp - 1); follow live readings during active DHW/sterilization. Assume valid live DHW readings after initialization (no separate non-positive check). Use #hwTemp consistently for all DHW temperature decisions, #hwTempLast, pump duty and OT publication; no rounding required. The early prediction now detects the first observed integer crossing to one degree above the trigger. Sensor jitter at 46/47 C on 23 December motivated this change; large erroneous low readings recover to within 1 C of the next valid measurement; a decision can still occur during a low glitch.
- Schedule anticipation remains eligible at 12:00–13:59 until actual DHW initiation, loss of eligibility or ordinary heating guards; the 90-minute predicted window and existing 15-minute actual start cadence remain. Preserve PID gains, I-HOLD, TaShift, normal scheduling and sterilization.
- Confine isset() to timer 1 (original eight representative inputs; assume the remaining inputs are ready); initialize existing #Time to -1, use #Time >=0 for the outlet event, remove old TOP6 diagnostics, retain numeric PID validity checks.
- Refactor DHW around shared schedule calculations and start/finish flags. HEAT/COOL-only mode mapping replaces DHW-only fallback; HP request follows compressor state. Retry ForceDHW every 30 seconds when target/OM/HP and ForceDHW readback allow it; retain 40-cycle timeout and failed-marker inhibition. Merge identical completion tests. Remove timer-2 day reset: HA owns ComfortSkip after boot, and the early prediction expires before midnight. No new globals, timers, rules, GPIOs or FW changes.
- Host validation with Alpha-c0e2812 Rules engine: 18 blocks, 170/255 slots, 16,500/49,152 host bytes (previous candidate 17,176). 360 isolated normal-schedule comparisons against the previous .15 candidate agree; 19 isolated DHW scenarios and six full-rule filter/rollover scenarios pass. Commented/loadable executable tokens match. Device and thermal validation pending.


## 2612.14 — 2026-12-22 (candidate)

- Add three global variables: #hwTemp (30-second 19/20 EMA), #hwAnticipationStartTime (confirmed one-degree-above-early-trigger crossing +180 minutes), #hwAnticipation (daytime heating preheat). Expiry +90 minutes; reset on day rollover, invalid inputs, reheating, DHW disable/start. Reuse the 13:00 schedule eligibility during the preceding hour. Preserve the raw tank readings and all DHW start, Next and recovery conditions.
- When anticipation is active, widen the room-stop threshold by 0.3 C, without stacking with GPIO36, including HEMS Dim hysteresis. Hold PID I, retain actual P/D inputs and use a temporary minimum +2 C correction below +0.3 C room deviation. No additional timer, rule or GPIO. Existing TaShift limits remain in charge.
- Host verification against the real Rules engine from Alpha-c0e2812: 18 blocks, 174/255 variable slots (2612.13: 168), 17,612/49,152 byte host mempool. Twelve targeted scenarios pass and 400 normal DHW scheduling comparisons preserve original globals and commands. Annotated and loadable token streams match including string literals. Device/thermal validation pending.

## 2612.13 — 2026-12-19 (candidate)

- Fix the field-observed 14:53–15:03 heating run being stopped when electrical sterilization finished. Shared normal/timeout/inherited DHW recovery maps live OM 3/4→0, 5→1 and leaves other modes unchanged; HP request follows compressor state rather than a saved request. Timer 4 resumes normal control. Remove #hpModePrev and #hpStatePrev.
- Simplify DHW Next to one 40-cycle timeout (~20 minutes, paused during defrost/DHW disable), target retry, and ForceDHW retry at most every two minutes while readback is OFF and target/OM/HP have been confirmed. -1 only inhibits a new marker until 50 C is restored. Preserve scheduling and sterilization conditions. No new globals, locals, rules, GPIOs or timers.
- Host tests: 5,184 recovery combinations, 20,480 ordinary scheduling comparisons, sequential Next HEAT/COOL with delayed readback, retries, timeout, marker inhibit, pause and deadline confirmation. Source equivalence and unchanged non-DHW logic verified; target parser and device behavior (including repeated ForceDHW) remain to be tested.

## 2612.12 — 2026-12-17 (candidate)

- Fix inherited DHW state 3 after Rules reload (field-confirmed on 2612.11, also present in 2612.08): keep timer 1 unchanged, suppress OM/HP writes during the inherited run, and release state 3 in DHW(0) after valve return and no defrost/sterilization. Recovery independent of DHW enable; reset PID handover/overshoot state.
- Prior OM/HP state is lost: adopt actual HP state as at startup; map 3/4→0 and 5→1, preserving other modes. Normal thermostat control resumes existing start/stop decisions. No extra variables, rules, timers, GPIOs or boot checks.
- Host checks of simplified implementation: 576 inherited-state combinations, 12,288 ordinary DHW comparisons, unchanged timer 1 and command guards. Source variants match; on-device parser/jump-limit and physical validation pending.

## 2612.11 — 2026-12-17 (candidate)

- Consolidate DHWStart, DHWRestore and DHWNext plus the existing timer-5 body into one parameterized DHW rule immediately below timer 5. Timer 5 calls DHW(1) every 900 s; timer 8 calls DHW(0) every 30 s. Shared local action dispatch retains a single start and restore path. Only timer 5 updates the 15-minute tank sample; only timer 8 advances the Next timeout.
- Preserve 2612.09/10 DHW conditions, priority, mode/state restoration, 49/50 C marker, ForceDHW, timeout inhibition, sterilis­ation and all normal control logic. 18 rules instead of 20; one local action and one parameter added; no globals, timers or GPIO added.
- Host behavioral comparison: 60,000 single-call comparisons and five-call sequential scenario match final global state and command/log/timer order; annotated/executable equivalence checked. Actual device Rules compilation/jump-range and field validation pending.

## 2612.10 — 2026-12-17 (candidate)

- Timer 4: sustained room-overshoot stop enabled from 09:00, previously 10:00; other stop/start conditions and DHW quiet-mode period unchanged.
- Timer 9: directional anti-windup blocks negative I integration at running frequency below 21 Hz if the candidate rounded PID request is below the current Z1 request and a 1 C downward step would violate TaShift2's 1.8 C outlet margin; only when Z2 does not directly override PID. Positive updates, internal anti-windup, eligibility, gains and timing unchanged. One local diagnostic variable; no new globals, rules, timers or GPIOs.
- Motivation: 16 December field log, I -1.534 to -3.027 C; first run contributed -0.983 C net. See README for the physical-veto predicate and validation scope. Device parser and field validation pending.

## 2612.09 — 2026-12-14 (candidate)

- DHW Next uses the installation-specific DHW target 49 °C as a one-shot request (normal target 50 °C, delta −8 °C). Set 50 °C to cancel before acceptance. Timer 8 evaluates every 30 s; the extra request waits for both #cpState and reported compressor frequency to be zero, no defrost/sterilization, DHW enabled and matching requested/actual operating state. Regular timer-5 triggers retain priority and use 50 °C for their thresholds when the marker is present. A regular or already-active DHW run can consume the marker. Restore 50 °C, save/restore operating mode and HP state, wait for readback, and issue ForceDHW once if needed. If the tank is already at target, clear the marker without a run. One new global (#hwNextForce), one local ($hwTarget), three shared subrules, no new GPIO/timer. Confirmation timeout is approximately ten minutes per phase (paused during defrost or DHW disable); retry inhibition remains until the marker clears if restoration fails. Existing 2612.08b TaShift diagnostics are retained. The 49 °C target is reserved for this installation, not a general-purpose DHW setting. Device parser/jump-limit acceptance, command readback, forced start, cancellation, timeout, normal DHW/sterilization and restoration require field validation.
- Annotated and loadable source checked against the supplied 2612.09 candidate after whitespace normalization; physical validation pending.

## 2612.08 — 2026-12-12 (candidate)

- Timer 9: add `#rtSetpoint >= 17` to integral eligibility. Installation convention: night setback 16 C, normal room heating at least 18 C. Hold I during active night heating as well as existing ineligible operating states. P and D continue; negative integration at normal setpoints remains allowed subject to existing anti-windup.
- Motivation: 12 December field discussion reported negative I accumulation during early compressor heating at the night setpoint and prolonged daytime room-temperature deficit. The threshold is installation-specific, not a universal PID rule.
- Retain Kp 1.6, Ki 0.05, Kd 3 h, EMA, limits, DHW finishing eligibility, timing and TaShift. No new variables or timers. Static executable comparison confirms only the added gate and boot version string. On-device and field validation pending; reload resets I.

## 2612.07 — 2026-12-12 (candidate)

- Timer 9: increase Kp from 1.2 to 1.6 (+33%) to strengthen proportional response to room-temperature error. Keep Ki = 0.05 per five minutes, Kd = 3 h, EMA alpha = 0.08 and all limits unchanged.
- Timer 9: change integral DHW gate from `#hwState < 1` to `#hwState < 2`, permitting integration during electrical DHW finishing when all existing space-heating compressor conditions hold. Active DHW, defrost, cooling and compressor-off still hold I.
- Motivation: 11 December field observations discussed in #26 and PR #28: stable 2612.06 operation, weak morning response to setpoint increase and delayed I resumption during electrical DHW finishing. Static executable comparison confirms only these two functional edits plus the boot version string. No new timers or variables; on-device and field validation pending. Reload still resets I.

## 2612.06 — 2026-12-10 (candidate)

- Timer 9: calculate P and D independent of heat-pump mode; maintain D history through DHW, defrost and compressor stops. Integrate only during actual space-heating compressor operation; otherwise hold I. Remove CH-demand and synthetic 12 C setpoint gates. Retain all gains, limits, anti-windup and timings. No new variables or timers.
- 10 December log: I fell from -1.532 to -2.690 before morning heat production; three subsequent internal compressor stops were observed. Causal contribution is plausible, not proven. Addresses #26.
- HA: local Ramses temporary 5 C overrides for eight HR92 zones, three-hour expiry, reset at DHW end; living-room setpoint preserved. See docs/DHW-HR92-AUTOMATION.md. Full-cycle and on-device validation pending.

## 2612.05 — 2026-12-09 (candidate)

- Naming: replace the `pi` prefix with `pc` (PID Controller) in all 19 controller variables (5 global, 14 local). Update current source comments and naming glossary; historical release descriptions remain unchanged. No additional executable change after reverse mapping, no new variable slots or timers.

- Timer 9: remove only the room-temperature upper-threshold condition from integral eligibility (option A, #26). The former proxy for room heat availability also blocked negative integration above +0.21 °C. With GPIO36 anticipation the room may remain above that threshold while heating continues. Allow signed integral adjustment whenever all other existing conditions permit, subject to unchanged anti-windup and ±5 °C clamps.
- Preserve overnight/temporary-interruption I hold to retain structural weather-curve correction. Kp, Ki, Kd, EMA, output rounding, all timing, TaShift, HEMS, GPIO36 and start/stop logic unchanged. Monitor possible negative I accumulation when other zones demand heat but the living room does not. No new variables or timers. Static executable equivalence checked; device and field validation pending.

## 2612.04 — 2026-12-08 (candidate)

- GPIO36 Schedule Anticipation: initialize OFF; exactly 1 shifts all four temperature-dependent timer-4 start thresholds down by 0.3 °C and raises the timer-8 sustained overshoot threshold from 0.21 to 0.51 °C. GPIO OFF retains 2612.03 behavior.
- Preserve the 07:00 exception, absolute 1.5 °C stop condition, 10-minute overshoot delay, existing start/restart eligibility, HEMS Dim hysteresis, PID, TaShift, DHW, cooling and defrost. No new globals or timers; two new local variables. No watchdog or timeout.
- HA schedule evaluation is separate (PET10-infrastructuur#15). Static source equivalence and start/stop threshold checks performed; firmware parser and field tests pending.

## 2612.03 — 2026-12-07 (candidate)

- Issue #21: combine filtered room-temperature PID and relaxed downward target margin to investigate lower-load modulation before room overshoot stops.
- Timer 9: preserve Kp 1.2, Ki 0.05, existing integration eligibility and ±5 °C limits. Add measurement derivative with Kd 3 h, EMA alpha 0.08 at 5 min and ±1 °C clamp; include D in conditional anti-windup and total output. Reset derivative history at boot and suspended/invalid samples; seed first valid sample without a kick. Hold integral and correction during DHW as before.
- TaShift2: increase maximum outlet overshoot relative to proposed downward target from 0.8 to 1.8 °C; preserve 1 °C step and other overshoot/start protections.
- Two additional globals, no new timers. Static executable equivalence checked; device parser/jump-limit and physical validation pending.

## 2612.02 — 2026-12-04 (candidate)

- Hold the compressor-off TaShift at -5 while `@Main_Inlet_Temp > 25` °C. This absolute inlet guard applies at all outdoor temperatures; it delays the Rules-driven target increase, not a native Panasonic start. Existing restart and heat-demand conditions remain unchanged.
- In `TaShift` and `TaShift2`, change the direct overshoot correction from `ceil(@Main_Outlet_Temp) - 2` to `ceil(@Main_Outlet_Temp - 1.8)`. This avoids a correction to exactly 2 °C overshoot at integer outlet temperatures. The PI-phase 1 °C step cap and Zone 2 override are retained.
- Motivated by the reported short starts at 13:45 and 22:01 on 4 December. The Panasonic internal stop thresholds remain hypotheses. No changes to the 3 °C trigger, 80 s sustained-overshoot timer, 130 s startup phase, DHW, `#chEnable` or other restart conditions. No new timers or variables.
- Annotated and loadable executable token streams compared. On-device load/conditional-jump validation and field testing pending.

## 2612.01 — 2026-12-02 (candidate)

- GPIO34 suppresses only the standard Wednesday comfort check; GPIO35 enables an additional comfort check and overrides GPIO34.
- Both reset on Rules boot; GPIO34 resets on calendar-day change in timer 2 using the existing #Time; GPIO35 resets when timer 5 requests any DHW run.
- Regular DHW, sterilization, start-hour and temperature logic are unchanged. No extra timers or global variables. See README for midnight race and on-device validation requirements.
- Static source comparison performed; firmware compile/jump-limit and physical validation pending.

## 2611.20 — locally deployed baseline (reported 2026-12-02)

- Replace exponential cooling-request filtering with a bounded linear increment/decrement of 0.1 per 30-second sample. Preserve -1 boot sentinel and timer 4 rounding. No additional rounding introduced.
- Author supplied both annotated and running sources; executable comparison matches. This release was not previously published on main.

## 2611.19 — 2026-11-21 (combined 2611.17–2611.19 changes since 2611.16)

**Status:** The author reports 2611.19 running on HeishaMon. This entry consolidates the three locally tested iterations, without separate 2611.17/2611.18 changelog entries.

- **2611.17 — stagger pump and target writes:** `timer=6` starts **47 seconds** after successful initialization rather than 40, while retaining its 60-second recurring interval. The intent is to reduce near-simultaneous `SetMaxPumpDuty` and `SetZ1HeatRequestTemperature` commands, which coincided with some requested temperature changes not being reflected in the Panasonic's readback. That correlation does **not** establish a firmware communication defect or prove the timing change resolves it.
- **2611.17 — suppress unnecessary pump-limit commands:** introduce local `$puLimitCheck` in `timer=6`. For normal compressor-driven space heating with no defrost and `@Pump_Flow >= 8`, write `@SetMaxPumpDuty` only if the calculated limit differs **and** `@Pump_Duty >= min(@Max_Pump_Duty, $puMaxDuty)`. Thus, when the actual duty is below both old and desired limits, changing the maximum provides no immediate hydraulic effect and no command is sent. The existing target calculation, minimum limit of 82, DHW, defrost, cooling, compressor-idle and low-flow overrides remain as before.
- **2611.18 — 10-minute sustained room overshoot:** add global `#rtHighStartTime = -1`. In `timer=8`, save `#Time` at the first `#rtDelta > 0.2` reading and reset to -1 on recovery. In `timer=4`, replace the direct daytime +0.2 °C OFF trigger by `#rtHighStartTime >= 0 && (#Time - #rtHighStartTime + 10080) % 10080 >= 10 && %hour > 9`. Weekly wrap-around is retained; no tick counter or new scheduled timer is introduced. Existing independent `#rtDelta > 1.5` and `#chEnable == 0` for over 30 minutes, compressor run/off, outside temperature and restart conditions are unchanged.
- **2611.19 — one shared upper room-temperature threshold:** add `#rtUpperThreshold = 0.21` in `System#Boot` and replace the **five** former `0.2` literals in (1) `timer=8` overtemperature timing, (2) `timer=4` restart permission, (3) compressor-off `TaShift`, (4) GPIO33/Dim demand hysteresis in `timer=8`, and (5) `timer=9` PI-integrator eligibility. The distinct strict/non-strict operators are unchanged. With the previous threshold of 0.2, observed `#rtDelta = +0.203125` could just trigger the OFF dwell; 0.21 deliberately places that reading below the common boundary.
- **Scope and verification:** the author supplied the annotated and loadable 2611.19 files. Their executable token streams match, with 17 Rule handlers. The annotated source's stale `2611.14` header is corrected and documentation is brought up to date; no extra executable changes were introduced while publishing. Overnight/long-run behavior and reliable acknowledgment of heating-target writes still warrant monitoring.

## 2611.16 — 2026-11-18 (target stability refinements; field validation pending)

**Field-test candidate loaded on HeishaMon.** The author reports that 2611.16 is installed. Outcome of the two stability fixes will be evaluated against the 2026-11-18 HeishaMon log and target/room-temperature graphs.

- **A — PI down-step / overshoot interaction (`TaShift2`):** previously the down-step permission checked `@Main_Outlet_Temp <= @Z1_Heat_Request_Temp + 0.8`, relative to the **old/current** target. Now the next target is calculated first, and a proposed reduction is cancelled if `@Main_Outlet_Temp > #taZ1ReqTemp + 0.8`. Intended to stop short 1 °C PI reductions that are immediately undone by outlet overshoot protection during long compressor runs.
- **B — compressor-off target hysteresis (`TaShift`):** change the hold condition from `#rtDelta > 0 && #taShift == -5` to `#rtDelta > -0.15 && #taShift == -5`. This retains the existing 5 °C reduced request through approximately `-0.1 °C` room deviation and seeks to prevent brief 5 °C target spikes and associated short compressor starts near the setpoint.
- Both changes preserve the existing maximum 1 °C PI step, timing logic, independently active overshoot protection and compressor-off time gate. **They deliberately change target behavior** relative to 2611.15, unlike the 2611.14–2611.15 naming/PI readability refactor.
- Both author-supplied 2611.16 files were verified to have identical executable token streams; outside the two named branches and the boot version message, the executable logic is identical to 2611.15.
- Correct the annotated source's stale `2611.14` version header and document the rationale and field-test checklist in [technical notes](docs/TARGET-STABILITY-2611-16.md).
- **Validation still required:** watch for persistent elevated targets after correction A, remaining off-cycle target pulses/short starts after correction B, and normal recovery of heating demand. Loading 2611.16 does not yet prove improvement.
## 2611.15 — 2026-11-18 (variable naming and equivalent PI cleanup)

**Previous release.** The author supplied both the annotated and firmware-loadable 2611.15 files; on-device execution of this precise version has not yet been separately confirmed.

- Carry forward the **61 approved identifier renames** from PR #14 (55 original naming proposals and six author-selected alternatives). The three existing names `#Time`, `#chEnable` and `#chEnableChangeTime` remain unchanged. See [the decision register](docs/RULES-NAMING-INVENTORY-2611-13.md) and [naming convention](docs/RULES-NAMING-CONVENTION.md).
- Restructure `timer=9` for readability with `$piError = #rtSetpoint - #rtTemp` rather than negating `#rtDelta`. The latter still means actual room temperature minus setpoint and remains unchanged for other control functions.
- Make separate I-term bounds (`$piIMin = -5`, `$piIMax = 5`) and overall correction bounds (`$piMin = -5`, `$piMax = 5`) explicit. Retain `Kp = 1.2`, `Ki = 0.05` per five-minute cycle, the ±5 °C limits, conditional anti-windup, DHW/temporary-OFF hold, and the final whole-degree output rounding.
- **No intentional control-behavior change compared with 2611.13.** Outside `timer=9`, the executable expressions match 2611.13 after the 61-name mapping and version-label normalization. The PI rewrite is equivalent when `#rtDelta = #rtTemp - #rtSetpoint` as maintained by timer 8. No changes to Rule ordering, timer intervals, heat-pump commands or other thresholds.
- Verified the author's **annotated and loadable files have matching executable token streams**. A 250,000-case numerical comparison of old and new PI algebra found no differences; this is not a substitute for on-device release testing.
- Update README and documentation status to reflect the now-published named Rules.

## 2611.14 — 2026-11-18 (intermediate commented-source naming release)

- Apply the decisions from PR #14 to the canonical commented source only; the repository's loadable file remained on 2611.13 at that stage.
- The author confirmed 2611.14 running on HeishaMon with an independently supplied loadable file. The code refactoring changed names and associated documentation, not controller behavior.
- Superseded by the paired annotated/loadable 2611.15 release.
## 2611.13 — 2026-11-16 (two-part TaShift, PI handover and DHW safeguards)

**Current working ruleset.** The author confirmed that 2611.13 loads and runs on HeishaMon; extended operational validation is not implied.

- Replace the interim 24-Rule split with **17 Rules**: `TaShift` handles the heating/DHW/defrost gate, compressor-start logic, effective weather baseline and preliminary target, then calls `TaShift2($WCS)` for controlled PI handover, outlet safeguards, Zone 2 priority and the final target write.
- Calculate the local WAR-adjusted `$WCS` **once** in `TaShift` while the compressor runs and pass it to `TaShift2` as a Rule argument. The compressor-off path retains the `coalesce($WCS, #WCS)` baseline fallback.
- Keep the established original DHW/defrost gate (`#Heat == 1`, three-way valve in heating position, `#DHWRun < 2`, `#NoDefrost == 1`), rather than the temporary extra TaShift/DHW conditions from 2611.12.
- Keep the PI handover's at-most-1 °C accepted target steps. The initial step uses at least 2 minutes with low compressor frequency, or 15 minutes; **subsequent** low-frequency steps use at least **10 minutes** and the fallback remains **15 minutes**.
- In timer 9, hold both `#PIDintegral` and `#RoomTempControl` during DHW and Evohome's temporary 12 °C OFF setpoint. Permit PI updates again when the valve is back in heating position, DHW has ended and `?roomTempSet`/`#RoomSetpoint` are above 12 °C.
- When a Rules-initiated DHW cycle finishes normally, reset `#TaPIStepTime = -1`, `#TaDeltaTimer = 0` and `#TaDelta = 0` before normal heating resumes.
- Keep the established startup, cooling, circulation pump, Quiet Mode and GPIO33 logic. Change the source's waiting-message spacing to match the **author-supplied and tested loadable file** (`timer=1: waiting for HP / OT values`); this is diagnostic text only.
- The prior compilation review reported 193 instructions in `TaShift` and 173 in `TaShift2`, avoiding the 255-instruction conditional-jump overflow. The uploaded annotated and loadable 2611.13 files were checked for matching executable tokens after the diagnostic normalization.
- Update README and add [technical release notes](docs/TA-SHIFT-2611-13.md).

## 2611.12 — 2026-11-16 (intermediate local candidate; superseded)

- Split the oversized TaShift logic across a supervisory Rule and eight helpers (24 Rules in total).
- Add DHW/temporary 12 °C-setpoint PI suspension and post-DHW PI/overshoot reset; those protective behaviors were retained in 2611.13.
- Superseded before repository publication by the simpler 2611.13 structure. Do not use as the current version.

## 2611.11 — 2026-11-16 (local candidate; rejected by firmware jump check)

- Expanded TaShift exceeded the Rules engine's **255-instruction conditional-jump offset** (approximately 360 compiled instructions for the combined Rule); this is separate from the expanded 255-variable-slot table.
- The firmware check correctly rejected loading 2611.11 and retained the previously active Rules. An unchecked overlong jump risks bypassing intended DHW safety conditions.
- Not a usable release; replaced by the split-rule approach in 2611.12 and 2611.13.
## 2611.10 — 2026-11-16 (consistent style and documentation)

**Documentation and formatting only relative to 2611.09.** This release consolidates the current active 16-Rule source; do not confuse this review with the functional PI changes introduced in 2611.08.

- Adopt a consistent format for the complete **annotated source**, retaining all 16 existing Rules, their original order, timer scheduling, conditions and calculations.
- Standardize Rule headers as `Purpose`, `Explanation`, `Result` and `Called by`, describing current behavior rather than accumulating historical change notes.
- Remove obsolete and redundant inline comments. Keep short useful comments aligned in a fixed column **within each Rule**; use a separate comment above a block for non-obvious behavior.
- Apply **8-column tab stops**, tabs only for code indentation and comment alignment, and an approximately **160-column maximum** per line. A different comment column is allowed for each Rule.
- Keep release history in this changelog rather than in the annotated Rules. The commented source is the **single source of truth**; generate the loadable file via minify.
- The waiting diagnostic uses `timer=1: waiting for HP/OT values` consistently in both files; this is a message-text normalization only.
- Confirmed **3,371 identical executable tokens** between the submitted 2611.10 annotated source and loadable counterpart after diagnostic-string normalization. This checks source/minified consistency, **not** physical on-device behavior.
- Update [README](README.md) and add the [Rules coding style](docs/RULES-CODING-STYLE.md) for future maintenance.

## 2611.09 — 2026-11-15 (readability preparation)

- Reintroduce local temporary variables to make complex expressions clearer; in particular, explicit PI parameters/limits in timer 9 and the four weather-curve points `$Ta1`, `$Ta2`, `$Tb1`, `$Tb2` in timer 10.
- Preserve the established Rule ordering and timer cadence.
- The re-expression of the weather curve was intended to preserve its original calculation. This was a preparatory readability release, later followed by the full style review in 2611.10.

## 2611.08 — 2026-11-15 (PI integral contribution and limit corrected)

**Functional controller update relative to 2611.07.**

- In timer 9, retain `Kp = 1.2` but set **`Ki = 0.05` per five-minute update**, with no derivative term.
- Redefine `#PIDintegral` as the integral **contribution in degrees Celsius** instead of an accumulated room-temperature error.
- Clamp the integral contribution independently to **±5 °C** (`$Ilimit = 5`), while separately limiting the combined PI output to **±5 °C** (`$PIlimit = 5`). Changing `Ki` no longer silently changes the integral limit.
- Previously, reducing `Ki` from 0.1 to 0.02 without changing the accumulated-error clamp of ±50 had inadvertently reduced the I contribution limit from ±5 °C to ±1 °C.
- Retain conditional anti-windup and integrator hold across temporary interruptions/setpoint changes; the final correction is still rounded to whole degrees.
- Use `* -1` in place of unary minus on Rules variables for compatibility with the Rules parser.
- **Compatibility change:** the expanded local variables exceed the former 127-slot limit. A 2611.08 load test recorded 16 active Rules and **131/255 variable slots** on a compatible build; builds limited to 127 slots are no longer sufficient. GPIO33 support remains required.

## 2611.07 — 2026-11-15 (startup data-readiness guard)

**Use input readiness rather than a fixed boot delay to initialize rule state.** This is the source provided as the author's current ruleset; dynamic behavior after the change still requires observation.

- In `System#Boot`, schedule **only timer 1** after ten seconds. Previously the boot handler also scheduled timers 2 through 10 independently, allowing their execution before the one-time initialization had succeeded.
- In timer 1, require `isset()` for five selected heat-pump values (`@Heatpump_State`, `@Operating_Mode_State`, `@Outside_Temp`, `@Z1_Heat_Request_Temp`, `@Compressor_Freq`) and three OpenTherm values (`?roomTempSet`, `?roomTemp`, `?chEnable`). Zero is a valid initialized value.
- When a checked input is absent, log `timer=1: waiting for HP / OT values`, retry timer 1 after five seconds, and do not schedule the other periodic timers yet. Once the checked inputs exist, initialize the existing variables and then start timers 2–10.
- Preserve the original normal-case first execution offsets and ordering of timers 2–10 (measured from boot, assuming timer 1 runs at +10 s): 2=+20 s, 3=+35 s, 4=+40 s, 5=+45 s, 6=+50 s, 7=+55 s, 8=+60 s, 9=+65 s, 10=+32 s. On retries, they all shift together.
- No changes to the TaShift and PI control algorithms, GPIO33 demand logic, DHW logic, pump duty or Quiet Mode. Update the rule version string to 2611.07.
- Uploaded readable and ready-to-load files were checked to have the same executable expressions after removing comments/formatting. Their waiting-message text has a harmless spacing difference; both versions are retained exactly as supplied.
- **Motivation:** during the firmware 4.4.0 startup on 2026-11-15, some values were still `NULL` when timer 1 ran. A repeating heat-pump ON/OFF sequence was also observed, but the initialization race is a suspected contributor rather than a proven exclusive cause. See [startup notes](docs/STARTUP-2611-07.md).

## 2611.06 — 2026-11-15 (variable-capacity correction and PI handover)

- Combine the original 2610.08 startup/defrost behavior with the unchanged 2611.01 PI controller, using a stepwise ±1 °C transfer toward the WAR/PI target.
- Require compressor frequency at or below `#CompFreqTarget` after at least two minutes, or a fresh 15-minute escape for **each individual** target step.
- Avoid exceeding the HeishaMon Rules **127-variable limit**: use one `#TaPIStepTime` variable for both phase and timestamp; remove the redundant phase and temporary variables, unused `#Debug`, and `$t3Timer`.
- The author confirmed that 2611.06 loaded successfully and heated the home. [PR #9](https://github.com/blb4github/HeishaMon-Rules-with-Opentherm-Thermostat/pull/9) was merged. See [technical notes](docs/TA-SHIFT-2611-06-REVIEW.md).

## 2611.05 — 2026-11-14 (superseded; rejected on device)

- Proposed controlled stepwise PI transfer after the 2610.08 soft start. This historical change was merged as PR #8, but the device rejected it with `ERROR: maximum number of 127 variables reached`; HeishaMon fell back to its previously loaded rules.
- Replaced by 2611.06, which addressed the variable table limit.

## 2611.01 — review candidate (2026-11-13; not field-tested)

**Combined PI (timer 9) and TaShift update, prepared as one release before initial deployment.**

- Reduce provisional gains to P=1.2 and I=0.02 per five-minute cycle (formerly P=3, I=0.1); remove D.
- Preserve the integral across ordinary setpoint changes; P still responds immediately.
- Integrate only with aggregate heat demand (`#chEnable=1`), available space heating (`#Heat=1`, `#DHWRun<2`, three-way valve in room position, no defrost), and `#RoomTempDelta<=+0.2°C`. This last threshold is a proxy for living-room heat availability, **not** a zone-valve measurement. A temporary compressor stop does not by itself suspend integration.
- Hold the integral without resetting it whenever heating is not available, including during DHW diversion, defrost and night setback.
- Conditional integration prevents additional I accumulation when the **candidate total PI output** exceeds ±5°C; integration in the opposite direction remains possible. Keep absolute integral limits ±50; with I=0.02 they represent at most ±1°C integral contribution.
- Clamp `#RoomTempControl` to ±5°C. Remove obsolete `#PIDpreverror` and `#RoomSetpointP` state variables.
- Offline replay of the 240 five-minute cycles from 2026-11-12: proposed PI ~+2°C at 09:02, 13:32 and 15:02 versus old PID +7/+8/+7°C. This holds the historical room-temperature series fixed and is **not a closed-loop physical forecast**.
- **TaShift included in the same release:** compute effective weather baseline on each call; when the compressor runs normally, honor room PI while keeping the outlet-overshoot target floor. Remove the low-frequency hold that could retain an outdated #SHifT.
- Convert TaDelta and TaDeltaTimer emergency corrections into max() lower-bound safeguards, instead of overriding a positive PI correction.
- Remove the persistent outlet-dependent upper limit on #Z1HRT that previously held the target at 28-30C despite a positive room PI request.
- During compressor idle periods, honor room PI if heat is requested and the existing anti-cycle conditions allow; retain nighttime -5C suppression if the living room is not cold or heating demand is absent.
- Preserve the existing first-130-second high-outside-temperature soft-start exception, ±5C shift limit, defrost/DHW guards and explicit Zone 2 override. TaShift does not add another PI damper or timer.
- Open-loop counterfactual for 12 November: at 09:02 a candidate target of about 33C (old 28C); at 13:32 about 32C (old 30C). Actual room temperatures and compressor response under the new rules remain untested.
- See [TaShift design review](docs/TA-SHIFT-2611-01-REVIEW.md) for assumptions and test scenarios.


## 2610.08 — 2026-10-30

**HEMS Dim mode changes heating-demand selection (timer 8).**

- When `gpio(33) == 1`, ignore Evohome `?chEnable` when calculating internal `#chEnable`. Instead apply living-room temperature hysteresis using `#RoomTempDelta = #RoomTemp - #RoomSetpoint`:
  - With `#RoomTempDelta < 0`, switch internal `#chEnable` from 0 to 1 (room below setpoint).
  - With `#RoomTempDelta > +0.2`, switch it from 1 to 0 (room more than 0.2 °C above setpoint).
  - From 0 through +0.2 °C inclusive, preserve the previous state.
- Reset `#chEnableTimeOff` in Dim mode, so Evohome's off-delay is not applied to this room-temperature demand.
- Keep `#chEnableChangeTime` and the existing elapsed-time calculation when demand changes, preserving timer 4's runtime-dependent decisions.
- With `gpio(33) != 1`, continue to use the existing filtered Evohome `?chEnable` logic with its greater-than-15-minute off delay.
- **Important:** GPIO33 selects the internal heating-demand logic; it does **not** immediately force a compressor or heat-pump stop. Timer 4 continues applying its existing conditions before acting on a changed demand. This supersedes the direct internal demand-block behaviour introduced in 2610.05.
- The upload includes both the tested ready-to-load rules and its commented source; no other executable logic was deliberately changed from 2610.06 aside from the 2610.07 guard below and this timer 8 change.

## 2610.07 — intermediate local version

**Prevent TaShift from running before rule state initialisation.**

- The `on @Main_Outlet_Temp` event now checks `isset(#Time)` before calling `TaShift()`.
- Timer 1 initialises `#Time` and the current compressor state after boot. Previously an early outlet-temperature event could invoke TaShift before that initialisation.
- This specifically addresses early event ordering, including rules/firmware reload scenarios. It does not introduce a target-temperature floor or three-minute target-write restriction; existing TaShift calculations are otherwise retained.

## 2610.06 — 2026-10-20

Changes present in the supplied 2610.06 files since the 2610.04 GitHub release:

- Correct the warm-season check for an early DHW run: `%month > 3 && %month < 9` (April–August) instead of the always-true OR expression.
- Replace the hard-coded DHW comfort-day comparison with `%day == #DHWComfortDay`.
- Retain the GPIO33 HEMS heat-demand block introduced in local version 2610.05.
- No additional running-compressor restart target-write guard is present in the supplied 2610.06 executable code.

## 2610.05 — local intermediate version

- Add a HEMS heat-demand block using `gpio(33)` in timer 8. An explicit value of 1 sets internal `#chEnable` to zero; otherwise the normal Evohome demand logic is applied. The actual heat-pump stop decision remains subject to timer 4 conditions.

## 2610.04 — 2026-10-15

Changes since published version **2610.03**.

### TaShift idle hysteresis

- Add hysteresis to the compressor-off TaShift logic to avoid repeated target switching around the room setpoint.
- Keep a previously active `#SHifT = -5` while `#RoomTempDelta` remains between 0 and +0.1 °C.
- Switch to `#SHifT = -5` when `#RoomTempDelta > 0.1` °C once the compressor-off duration condition is met.
- Release the retained −5 °C shift when `#RoomTempDelta <= 0`, or when the shift was not already −5 °C.
- Existing night-time and `#RoomTempDelta > 0.2` behaviour remains unchanged.

### Room-temperature input

- The rules continue to use `?roomTemp` directly through OpenTherm Data-ID 24.
- During validation, short non-physical Evohome/ramses room-temperature spikes were observed. They can make the rules correctly react to a false temperature step and therefore cause a short heating-target jump.
- In the current installation this is handled upstream in Home Assistant with a low-pass filtered room-temperature sensor (`time_constant: 15`, `precision: 2`) before sending `RT=<temperature>` to the OTGW. This is an integration measure, not a rules-language change.

### Validation

- Confirmed in detailed HeishaMon logging that a short 25 → 30 °C target jump was caused by a `?roomTemp` glitch, not by an unexplained Panasonic target reset: timer 3 explicitly set `#SHifT = 0` and `#Z1HRT = 30` after the false negative room-temperature delta.
- Update the boot version string and repository documentation to 2610.04.

## 2610.03 — 2026-10-11

Changes since published version **2610.01**. Intermediate local version 2610.02 is intentionally included in this release rather than documented as a separate published release.

### Heating startup

- Improve the compressor startup cycle to avoid the previous target-temperature jump from approximately 25 °C to 30 °C during ramp-up.

### OpenTherm room temperature

- Use `?roomTemp` directly as the current room temperature instead of decoding a temperature from `?maxRelativeModulation`.
- Use the OpenTherm Gateway `RT=<temperature>` command, introduced in OTGW firmware 6.7, to provide Room Temperature as OpenTherm Data-ID 24.
- Keep `?roomTempSet` as the room setpoint; in this setup Home Assistant supplies it to the OTGW with `BS=<temperature>` (OpenTherm Data-ID 16).
- Remove the former `maxRelativeModulation` room-temperature encoding, including the fallback in which a value of 100 used the room setpoint.
- Remove the special `#RoomTemp != 15` condition that blocked a new `chEnable` activation. A room temperature of 15 °C is no longer used as a transport sentinel and can again be treated as a normal temperature.
- `chEnable` remains the heating-demand signal and retains the existing filtering of short off periods.

### Documentation

- Update the environment and integration notes for the new `RT=` / `?roomTemp` path.
- Document the OTGW firmware 6.7 requirement for `RT=` and the use of `AA=24` when Data-ID 24 must be injected as an alternative Data-ID.
- Update the boot version string and README to 2610.03.

## 2610.01 — 2026-10-10

Changes since published version **2609.02**.

### Domestic hot water

- Require `#DHWRun < 1` before starting a rules-controlled DHW run. Active, finishing and boot-detected runs cannot re-enter the start branch and overwrite the saved previous operating mode (`#OMP`) or heat-pump state (`#HPStateP`).
- Lower the scheduled sterilisation-day DHW-start threshold from below 55 °C to below 50 °C. At 50 °C or above, that specific scheduled trigger does not request a run. This changes the start trigger, not the sterilisation target temperature; other DHW triggers and the existing sterilisation logic during a DHW run remain unchanged.
- Update the boot version string and DHW explanation in both rules files.

### Loading and recovery

- Document that timer 1 still adopts the current operating mode 10 seconds after boot, and timer 8 enforces `#OMR` every 30 seconds. A previously adopted DHW-only mode is not automatically corrected by this release; initialise the rules with the intended operating mode when recovering from this state.

### Validation

- Confirmed that the commented source and ready-to-load rules contain identical executable content after comments and whitespace are removed.
- Reviewed changes against published 2609.02. Heat-pump runtime behaviour after recovery remains to be verified in the installation.

## 2609.02

Consolidated changes since the previously published GitHub version **2602.22d**. Intermediate local versions are intentionally omitted.

### Heating and TaShift

- Shorten the initial soft-start condition from 150 to 130 seconds.
- Keep the existing shift when the compressor is below 21 Hz and the newly calculated shift would be lower.
- Calculate the normal running shift with a 1.9 °C outlet-temperature margin instead of 2 °C.
- Initialise the high-temperature-difference timer at 10 seconds and reduce its intervention threshold from 180 to 80 seconds. Run TaShift every 15 seconds while this timer is active.
- Add a check for a requested target at least 3 °C above the outlet temperature, alongside the existing high outlet-temperature check.
- Require a positive room-temperature difference for the temperature-dependent idle reduction; night-time and room-overtemperature conditions remain available.
- Store the requested heating temperature in `#Z1HRT`, use `coalesce($WCS, #WCS)` as the weather-compensation fallback, and remove the previous fixed 27 °C minimum. The direct Z2 temperature override remains available.
- Reduce the usual heating switch-on room-temperature threshold from +0.3 to +0.2 °C and the daytime switch-off threshold from +0.7 to +0.2 °C; existing runtime, outside-temperature and demand conditions still apply.

### OpenTherm and timekeeping

- Calculate room temperature before processing heating demand. Ignore a new `chEnable` activation when the decoded room temperature is 15 °C, the value used here to indicate heating is off.
- Calculate compressor elapsed time, `chEnable` elapsed time and the `chEnable` off-delay modulo 10,080 minutes to handle the weekly time-reference rollover in both running and stopped states. Elapsed durations still wrap after a full week.
- Use timer 1 for one-time initialisation and timer 2 for the recurring minute clock; timer 2 now first runs 20 seconds after boot.
- Read `?dhwEnable` directly instead of keeping a duplicate global variable; reduce several other temporary variables and use explicit state comparisons in multiple rules.

### Cooling

- Block thermostat heating/cooling control while sterilisation is active or a rules-controlled DHW run is in progress.
- When the compressor is stopped and outlet temperature exceeds the main target by more than 3 °C, lower the cooling request by 2 °C, subject to the existing limits.
- Compare the actual cooling request with the calculated, limited target before sending an update.
- Apply the running-compressor cooling-temperature limit specifically in compressor state 1, rather than any nonzero state.
- Return to heating/off after cooling only when the requested mode is cooling (1), instead of any nonzero mode.

### Domestic hot water and pump control

- Include equality at the two low tank-temperature trigger thresholds and start the daytime condition at 09:00 rather than after 09:00.
- Change the scheduled sterilisation-day DHW-run trigger from tank temperature below 63 °C to below 55 °C. This is a run trigger, not the sterilisation target temperature.
- Select heat+DHW from previous mode 0, cool+DHW from previous mode 1, and DHW-only for other previous modes.
- Increase the heating idle-pump duty formula from `102 - 4 * Heat_Delta` to `112 - 4 * Heat_Delta` while the heat pump is on, the compressor is stopped and defrost is inactive, to address E62 errors. Other duty limits remain unchanged.

### Repository documentation

- Provide the ready-to-load rules as `HeishaMon_Rules_BlB4.lua` and the documented source as `HeishaMon_Rules_BlB4_commented.lua`.
- Replace the obsolete `.md`/`.txt` rules files and update installation, firmware and Home Assistant integration notes.
- Remove the stale README reference to ExternalOverride; its removal predates this release.
