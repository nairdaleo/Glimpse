# Low Battery Alert Implementation Plan

**Goal:** an opt-in low battery alert by notification, menu-bar glow and sound.
**Spec:** docs/superpowers/specs/2026-12-18-battery-alert-design.md

- [x] Core: `BatteryAlertSettings` (in `AppSettings.batteryAlert`, missing means off) and `BatteryAlertLatch.update(level:onBattery:settings:) -> Bool`. Tests: fires once at 20, quiet through 22, re-arms at 23, nil changes nothing, plugged in never fires, replugging does not repeat, threshold edits, old documents.
- [x] Monitor: `MetricReading.onBattery`; an enabled alert demands battery. Test: battery is sampled with no battery meter.
- [x] App: `BatteryAlerter` delivers; `MeterImage` draws halo and symbol; General settings section; VoiceOver label. Tests: image grows and contains the halo.
- [x] Strings in all languages (translator, then review), docs, rendered menu-bar images, running app, CPU cost.
