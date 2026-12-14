# Design principle: comfort and energy efficiency, not continuous compressor operation

## Objective

Minimise electrical energy consumption while maintaining comfortable room temperatures and a controlled number of compressor starts. Long compressor runs are a means to this end, not an objective in themselves.

The author's older, reasonably retro-insulated house has wooden floors and radiators/convectors rather than a large thermally active floor slab. Its usable heat storage is relatively limited. Above a certain outdoor temperature, the building heat loss falls below the heat pump's minimum thermal output. Continuous operation then supplies excess heat unless heat demand increases. Regular, controlled heating cycles can be appropriate; trying to store excess heat in the house is not an objective.

## Control strategy

- Prefer continuous modulation when the building can use the minimum thermal output.
- Use weather compensation, room-temperature correction and TaShift to maintain long useful runs and avoid premature compressor stops.
- When sustained room-temperature overshoot indicates insufficient demand, permit a controlled full heat-pump stop (including circulation) subject to the thermostat, outdoor-temperature, runtime and operating-mode gates.
- Restart anticipatively, before room temperature necessarily falls below its target, to account for circulation, compressor startup and emitter response delays.
- Distinguish controlled cycling from unwanted short cycling. Preserve the existing runtime safeguards and Panasonic's internal protections.

In the 2612.08/08b logic, timer 4 decides the requested heat-pump state; timer 8 transmits it. With normal CH demand, outdoor temperature between 2 and 11 °C (upper bound exclusive), no Schedule Anticipation and no exceptional conditions, a room overshoot above the configured upper threshold (observed 0.21 °C) for ten minutes can permit a stop, subject to the remaining gates (including outdoor temperature >4 °C and compressor runtime >60 min for an ordinary daytime running-compressor stop). Restart is permitted below the same room threshold. This time-filtered control anticipates thermal lag rather than waiting until the room is below setpoint. Other start/stop paths and DHW/defrost/sterilisation exclusions remain unchanged.

## Why stop circulation?

Most residual heat in indoor pipes and emitters eventually enters the heated envelope even without forced circulation. Pipes in the crawl space and the outdoor monoblock are exceptions. Continued circulation consumes electricity and can transport residual indoor heat to these cooler locations. At low outdoor temperatures the existing control intentionally retains circulation where applicable.

On 14 December 2026 the author observed inlet and outlet temperatures rising when circulation restarted, consistent with cooler stagnant water in the outdoor unit being replaced by warmer indoor circuit water. This is qualitative evidence of a temperature difference, not a quantified heat-loss measurement. It does not establish that the compressor restarts sooner: Panasonic may evaluate start conditions after circulation resumes.

## Field observation — 14 December 2026

Panasonic WH-MDC07J3E5, outdoor temperature approximately 8–9 °C, living-room target 19 °C. Grafana showed a long morning run at approximately 19–20 Hz, followed by controlled stops and restarts; room temperature briefly reached approximately 18.9 °C after restart.

The following figures are the previously reported analysis of Home Assistant electrical energy counter and time-integrated heat-meter power exports (history(7).csv and history(8).csv). Raw exports are not included in this repository; this note records the reported results, not an independently repeated integration.

| Metric | Continuous 08:00–12:00 | Cycling 12:00–15:28 |
| --- | ---: | ---: |
| Electrical energy | 2.137 kWh | 1.185 kWh |
| Integrated thermal energy | 11.692 kWh | 6.955 kWh |
| Mean electrical power | 534 W | 342 W |
| Mean thermal power | 2923 W | 2006 W |
| Period COP (thermal/electrical energy) | 5.47 | 5.87 |

Normalised to time, electrical consumption was about 36% lower, thermal output about 31% lower, and period COP about 7% higher. The two effects are distinct: less heat was supplied and less electricity was used per unit of supplied heat. Minimum compressor frequency is not necessarily the maximum-COP operating point; auxiliary loads, compressor operating point and water temperatures may contribute.

These are unequal-duration observational windows, not a controlled experiment at equal heat delivery or equal initial/final stored heat. Weather, solar/internal gains, water temperatures and thermal storage may differ. The power integration reportedly held the last valid value over a short unavailable/unknown interval around 15:09. The coarse 1 kWh heat counter gave a broadly consistent comparison. The COP difference is indicative, not a proven general or causal improvement from cycling. Validate over multiple comparable days and complete cycles before attributing a persistent COP advantage or quantifying annual savings.

## Historical rationale

- [2023 thermostat design](https://github.com/blb4github/HeishaMon-Rules-with-Opentherm-Thermostat/blob/Phase_202311/README.md): separate forced compressor stops and full heat-pump stops, retaining circulation in cold weather.
- [History branch](https://github.com/blb4github/HeishaMon-Rules-with-Opentherm-Thermostat/blob/History/README.md): separate thermostat heat-pump control and TaShift objectives.
- [2612.08 annotated source](https://github.com/blb4github/HeishaMon-Rules-with-Opentherm-Thermostat/blob/rules-2612.08-night-integral-hold/HeishaMon_Rules_BlB4_commented.lua): timer 4, timer 8, TaShift and TaShift2.

This note documents the design intent and field observation; it changes no executable Rules or release version.
