# Local DHW HR92 control (2026-12-10)

Replaces the Evohome system OFF automation (disabled on 10 December). The living room has no HR92 and remains on its normal schedule; the eight selected Ramses zones 01–08 are temporarily set to 5 C to suppress unwanted circulation. Label ID: dhw_hr92. Individual zone 08 override and schedule reset confirmed; full multi-zone DHW run pending. Three-hour expiry is a fallback if the end trigger is missed, not a guarantee of valve closure or coverage of longer runs. Existing manual overrides are not restored. Do not use the old system OFF automation with 2612.06.

```yaml
alias: DHW - HR92 OFF tijdens DHW-run
description: >
  Temporarily close HR92 valves during DHW production
  using local Ramses communication.
  Restore zone schedules after DHW.
  Leave the living room and Evohome system mode unchanged.
triggers:
  - trigger: state
    entity_id: sensor.panasonic_heat_pump_main_threeway_valve_state
    from: Room
    to: Tank
    id: dhw_start
  - trigger: state
    entity_id: sensor.panasonic_heat_pump_main_threeway_valve_state
    from: Tank
    to: Room
    id: dhw_end
conditions: []
actions:
  - choose:
      - conditions:
          - condition: trigger
            id: dhw_start
        sequence:
          - action: ramses_cc.set_zone_mode
            target:
              label_id: dhw_hr92
            data:
              mode: temporary_override
              setpoint: 5
              duration:
                hours: 3
      - conditions:
          - condition: trigger
            id: dhw_end
        sequence:
          - action: ramses_cc.reset_zone_mode
            target:
              label_id: dhw_hr92
            data: {}
mode: queued
max: 5
```

Validation: verify all eight zone overrides, actual valve closure, unchanged living-room setpoint via OT, reset at DHW end and heating target recovery. Verify I remains constant during compressor-off, DHW, defrost and cooling; P/D remain current. Verify signed integration during HEAT, including cold nights and CH demand off. Check compile limits on actual firmware.
