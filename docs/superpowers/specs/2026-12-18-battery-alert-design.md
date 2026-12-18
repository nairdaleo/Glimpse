# Low battery alert

Status: approved 2026-12-18. Size: small change. First of three separate features (then CPU cores, then top apps).

**Why:** tell people their battery is low in a way that suits them, including people who miss a small colour change or a brief banner.

**Non-goals:** several thresholds, a "fully charged" alert, custom sounds, alerts for other metrics.
**Failure would be:** repeated nagging, rapid flashing, or an alert that silently never arrives.

## Decided by the owner

- A checkbox, "Alert me if the battery is low", with a threshold.
- Kinds: notification, menu-bar glow, sound.
- Alerts once below the threshold; resets above it; debounced if needed.
- Friendly to accessibility users.

## Behaviour (proposed)

- Off by default. Threshold 5-50% in steps of 5, default 20%. Turning it on selects notification and glow; sound is opt-in. Kinds combine freely.
- Fires at or below the threshold while on battery power. Re-arms at threshold + 3 points, so hovering cannot repeat it. Unplugging again while still low does not repeat the notification or sound.
- A missing reading changes nothing. Sleep does not re-arm it. Quitting does: relaunching while low alerts once.
- **Notification:** permission is requested when the kind is turned on. If it is denied, settings say so and offer a button to System Settings.
- **Glow (changed by the owner 2026-12-18):** a pulsing halo around the battery meter in a selectable colour (default red). People type the length of a pulse: 0.5 to 10 seconds (default 2), or 0 for steady, because fast pulsing gets attention but can make some people anxious. The lower limit stays under three flashes a second. With Reduce Motion it is always steady. It stays until the battery is plugged in or re-armed. Without a battery meter one appears while the alert is active.
- **Sound:** one system sound. The notification itself is silent, so two sounds never overlap. The app's sound is not silenced by Focus.
- **VoiceOver:** the menu-bar label starts with "Battery low" and the level while the alert is active; an announcement is made when it fires without a notification.
- A "Test alert" button plays the selected kinds. On Macs without a battery the section is replaced by "No internal battery".
- Both editions. Settings live in the General tab, with strings in all shipped languages (translator pass, then review).

## Approaches

1. **Use the existing sampler (picked).** The alert adds battery to the sampled metrics, even without a battery meter. One timer and an adjustable threshold. Battery is read at most every 10 s; an alert can be as late as the chosen refresh interval.
2. **macOS low-battery warning** (`IOPSGetBatteryWarningLevel`). Cheaper, but the threshold is Apple's.
3. **Power-source change notifications.** Prompt, but a second path to the same reading.

## Build notes

- `GlimpseCore`: alert settings (missing in old documents means off) and a small pure latch, unit-tested for fire-once, margin, missing reading and threshold edits.
- `GlimpseMonitor`: the snapshot also reports whether the Mac is on battery power; alert on means battery is demanded.
- `GlimpseApp`: evaluate on each new snapshot, deliver the kinds, draw the glow. The glow must force an icon redraw when it appears or clears.
- Verify: `swift test`, rendered menu-bar icons in light, dark and monochrome, the Test alert button in the running app, and CPU cost against docs/performance.md. A real discharge through the threshold needs a hands-on check.
