# Development and validation

## Build and run

The current verified development toolchain is Xcode 27.2. Select it with `xcode-select` as appropriate for your installation. SwiftPM resolves the pinned Sparkle 2.10.1 framework; no other package manager is required. The package manifest uses Swift tools 5.9; older developer toolchains have not been tested. The app deployment target is macOS 12, which is separate from the macOS version needed to run Xcode.

```bash
swift test
./scripts/build-app.sh
open build/Glimpse.app
```

The app runs in the menu bar without a Dock icon. Clicking its icon toggles detailed status. Settings has a drag-to-organize shelf of one to eight meters, width scale, assignment/order, palette, optional threshold colours/direction, monochrome meters, bandwidth readout/units, interface, refresh and reset. Add or select **Upload / Download** for a two-colour meter: upper half upload, lower half download. Exact rates remain independent in the tooltip and detail panels.

The Detailed View tab has a + Add panel menu. Panels are selected for immediate editing and dragged into order, removed only in the settings organizer. Up to 32 panels can be saved; repeated metrics have independent UUIDs and configurations. Both organizers show a drag preview, faded source and blue insertion marker; dropping on the left/right half inserts before/after. Canceling does not save a move. Meters and graph colours have the native colour picker and suggested swatches. Choose 1–8 cards per row and a shared card width; each card has size, graph colour and history options. Clicking a dropdown card opens its editor. The popup sizes to its row maxima and column widths, with scrolling when constrained by the screen. The gear opens settings, including opt-in login/update controls. Reopening the app opens settings. For a direct settings launch:

```bash
open build/Glimpse.app --args --settings
```

The output is `build/Glimpse.app`, ad-hoc signed by default. Ad-hoc builds are marked as development builds (`GlimpseDevelopmentBuild` in Info.plist): a DEV banner on the app icon and a DEV marker in the dropdown panel and in About. Builds signed with a certificate, including release candidates, are not marked. The App Store edition has blue icon bars. `CODESIGN_IDENTITY` selects a certificate for development signing; no private key is exported. The script bundles/re-signs Sparkle and the login helper before signing the main app. The script is safe to rerun. To build both native architectures:

```bash
ARCH=universal ./scripts/build-app.sh
lipo -info build/Glimpse.app/Contents/MacOS/Glimpse
xcrun vtool -show-build build/Glimpse.app/Contents/MacOS/Glimpse
codesign --verify --deep --strict build/Glimpse.app
```

Start at login is configured in the General settings tab. **Remove Glimpse…** there uninstalls (login item off, optional settings removal, app to Trash, quit); manually, turn it off, quit via the status panel and move the app to the Trash. Remove any separately/manually added login item in macOS Login Items. Preferences remain in the `com.tastyjam.glimpse` defaults domain; remove them separately only if you want to reset saved choices. Update signing and distribution details are in [updates.md](updates.md).

To quit, click **Quit** in the dropdown panel (⌘Q while it is open). `defaults delete com.tastyjam.glimpse` resets saved settings.

## Mac App Store edition

```bash
APP_STORE=1 ./scripts/build-app.sh                            # sandboxed, no Sparkle → build/AppStore/Glimpse.app
build/AppStore/Glimpse.app/Contents/MacOS/Glimpse --diagnose  # readers inside the sandbox
scripts/make-pkg.sh --version 1.0.0                           # + installer package; unsigned without store certificates
```

Its settings live in the sandbox container (`~/Library/Containers/com.tastyjam.glimpse`). Signing and upload are in [releasing.md](releasing.md#mac-app-store).

## Running the CI checks by hand

The same steps CI runs:

```bash
swift test
ARCH=universal ./scripts/build-app.sh && build/Glimpse.app/Contents/MacOS/Glimpse --diagnose
APP_STORE=1 ARCH=universal ./scripts/build-app.sh && build/AppStore/Glimpse.app/Contents/MacOS/Glimpse --diagnose
GLIMPSE_RENDER_ARTIFACTS="$TMPDIR/cards" swift test --filter MetricCardRenderingTests
gitleaks detect --source . --log-opts=--all   # optional: brew install gitleaks
```

On GitHub, CI runs on every push to `main` and every pull request:

```bash
gh workflow run ci.yml --ref <branch>   # or Actions → CI → Run workflow
gh run list --workflow ci.yml --limit 5
gh run watch                            # follow the latest run
gh run view <run-id> --log-failed       # logs of failed steps
gh run download <run-id>                # card renders uploaded by CI
```

Dependabot opens weekly pull requests for Sparkle and the pinned GitHub Actions.

## Reader diagnostic

```bash
build/Glimpse.app/Contents/MacOS/Glimpse --diagnose
```

This terminal mode reads all metrics twice, separated by 1.1 seconds to establish rate baselines. It prints current values and the measured interface without launching the menu-bar UI. It does not change settings, export private diagnostics, launch shell polling, or upload anything.

## Card render audit

```bash
build/Glimpse.app/Contents/MacOS/Glimpse --render-cards /path/to/folder
GLIMPSE_RENDER_ARTIFACTS=/path/to/folder swift test --filter MetricCardRenderingTests
```

`--render-cards` samples live readings for about five seconds, then writes PNGs of every saved panel at every card size (compact, regular, large vertical, large horizontal) in light and dark appearance. Use it to check readability with real data before shipping layout changes; the images contain local addresses, so keep them local. The test variant renders every metric and size with fixed sample data. SwiftUI squeezes or truncates content inside a card rather than drawing outside it, so these renders need a visual review; a pixel-margin check cannot detect cut-off text.

## Architecture

Modules, data flow, threading, editions and the build pipeline are described in [architecture.md](architecture.md).

### Sampling and demand details

A new install (and Reset settings) starts with the layout from the App Store screenshots: CPU, memory, combined upload/download and battery meters; a large CPU card, a large network card with connection details, compact disk and battery cards and a regular memory card, three 188 pt slots per row (`AppSettings.initial`). Older saved settings keep their own layout. Each network meter and panel chooses Auto or its own interface; the optional numeric readout has a separate choice. NetworkHistory stores bounded histories by actual interface identity and direction. A single native counter read feeds all demanded interfaces, with Auto and explicit duplicates sharing one rate calculation. Interface type, local addresses and service-scoped DNS/search domains are cached for ten seconds while settings/network details are visible. No remote address lookup or visited-domain collector is implemented. Legacy global interface selections migrate into existing network meters/cards; explicit Auto choices remain independent in new settings. The optional bandwidth block also demands upload. Opening status demands only configured Detailed View panels; removed panels add no demand unless a meter needs the same metric. Opening settings permits network inventory enumeration for the picker without publishing hidden readings or creating rate baselines. CPU and network read at the selected cadence; memory caches for 2 seconds, battery for 10, disk capacity for 30 and thermal state for 5. Low Power Mode imposes a 5-second minimum cadence. Sampling pauses during system sleep and rate baselines are reset before wake sampling. Settings changes preserve elapsed-time rate calculations; a newly selected interface begins with an unavailable baseline reading.

## What the numbers mean

- CPU: busy tick deltas divided by total tick deltas across the machine; normalized 0–100%, not per-core percentages added together.
- Cores: the same calculation per logical CPU. Performance and efficiency cores are told apart only when macOS names exactly those two levels; otherwise, and on Intel, the cores form one unnamed group. A group percentage is the average of its cores. Threshold colours follow the combined CPU value.
- Top apps (direct download only): differences between two readings, added up per app; processes macOS won't let Glimpse read are missing. CPU is CPU time as a share of all cores together, the same scale as the CPU meter. Power ranks the energy macOS attributes to each process and shows no number. Network is received plus sent bytes per second from NetworkStatistics, the private framework behind `nettop`; loopback traffic is excluded. A connection names its process only after its description has been requested once. If the framework or one of its functions is missing, the card says it isn't available.
- Memory: active + wired + compressor physical pages divided by physical RAM. Inactive cache is excluded. This is explicitly labelled usage, not memory pressure; Activity Monitor's category accounting is different. Absolute used/total capacities appear in detail.
- Network: 64-bit native interface-counter deltas divided by measured monotonic elapsed time. Automatic selection prefers the primary active physical interface, with an active physical fallback. IPv4 and IPv6 primary metadata are considered. A single explicitly selected tunnel is allowed. Physical and tunnel counters are never summed. Interface and read failures reset the baseline rather than creating a spike.
- Disk: root volume total minus Foundation available capacity; no summing of APFS volumes. This is capacity, not disk I/O throughput.
- Battery: IOKit internal battery current/max capacity, with charging/power-source status. A desktop without a battery is unavailable, not 0%.
- Thermal: the supported system thermal-state ordinal, displayed as Nominal/Fair/Serious/Critical. No estimated Celsius temperature or fan RPM is shown.

Bandwidth units are decimal B/s, KB/s, MB/s, etc., or decimal bits/s when selected. The **Network column full at** field follows the selected units: its default is 12.5 MB/s in byte mode or 100 Mb/s in bit mode. Switching units converts the displayed number and label without changing the stored bytes/second ceiling; edits in either mode convert back to bytes/second. That is a display scale, not measured link capacity. Percentage fill and threshold colours do not diagnose hardware health.

History is bounded to five minutes and at most 600 points per metric. Cached readings keep their collection timestamps and are not appended repeatedly. Unavailable samples and periods where a previously collected metric is no longer demanded break the graph. Closing the panel does not keep panel-only collectors running.

## Evidence and limits

Current evidence on the Apple silicon development Mac:

- Core arithmetic, settings migration/repair, history bounds/gaps, native route parsing/64-bit counters, interface policy, failure recovery, demand and cache behaviour have automated tests.
- The suite covers layout migration/limits, identity-safe reordering, hidden panel demand, threshold boundaries, native counter accuracy, and widget geometry/raster creation. Exact current counts are recorded in verification output rather than treated as a product requirement.
- A live integration test and terminal diagnostic exercise actual CPU, VM, network, battery, disk and thermal readers without a privileged helper.
- A universal release build contains native arm64 and x86_64 slices. Both declare macOS 12.0 minimum deployment. The local ad-hoc bundle signature verifies. Xcode warns that x86_64 is deprecated on the development SDK; this does not establish older Intel runtime support.

Owner-verified: runtime on Intel hardware with macOS 12.7.6, including start at login across a restart and a log out and back in. Not verified: live VPN/physical-interface transitions, actual system sleep/wake, VoiceOver/keyboard/appearance/crowded-menu-bar behaviour, eight-hour stability, and release performance budgets. Computer-use inspection could not start because its Node runtime was unavailable. Successful compilation and native-reader tests do not prove these UI and hardware behaviours.

The proposed CPU/RSS/energy budgets in the design are still acceptance targets. Source-derived architecture choices are not performance measurements. Signed update installation, login registration/logging out, notarization and sandboxed App Store distribution need runtime/release validation. There is no public notarized release, tip jar/review integration, sensor-temperature implementation, import/export UI, or disk-I/O meter yet. Track these investigations in the [GitHub project](https://github.com/users/nairdaleo/projects/10).

## Secret scan before every push

`.githooks/pre-push` runs [betterleaks](https://betterleaks.com) on the commits being pushed and blocks the push if it finds a secret. `./setup.sh` installs betterleaks (after asking) and enables the hook; by hand:

```bash
brew install betterleaks
git config core.hooksPath .githooks
```

Without betterleaks installed the hook refuses to push rather than skipping the scan. Mark a false positive with a `betterleaks:allow` comment on its line, or list it in `.betterleaksignore`. CI also scans the full history with gitleaks on every push.

## Editing saved settings by hand

The direct build stores settings in `~/Library/Preferences/com.tastyjam.glimpse.plist` (key `glimpse.settings.v1`, JSON data). Once the sandboxed App Store edition has run, `defaults read/write com.tastyjam.glimpse` targets the sandbox container (`~/Library/Containers/com.tastyjam.glimpse`) instead. Pass the plist path to `defaults` to edit the direct build's settings, and quit Glimpse first.

## Screenshot mode

Store screenshots must not show this Mac's network details. Screenshot mode replaces every interface's addresses with documentation-only values (192.0.2.x, 2001:db8::, the MAC 02:00:5e:00:53:24, example.com) while every reading stays live:

```bash
open build/Glimpse.app --args -GlimpseScreenshotMode YES                 # one launch
defaults write com.tastyjam.glimpse GlimpseScreenshotMode -bool YES      # until deleted; restart Glimpse
defaults delete com.tastyjam.glimpse GlimpseScreenshotMode               # back to real values
build/Glimpse.app/Contents/MacOS/Glimpse -GlimpseScreenshotMode YES --render-cards <dir>
```

For the App Store edition, `defaults` must target its sandbox container (see "Editing saved settings by hand"). Captions and the app's language are separate: launch with `-AppleLanguages '(de)'` so the UI matches each locale's screenshots.

## Localization

User-facing text lives in `Sources/GlimpseApp/Resources/Localizable.xcstrings` (en source; de, es-MX, fr, fr-CA, ja, ko, pt-BR). SwiftPM writes `.stringsdata` files for every compiled source; sync them into the catalog with `xcrun xcstringstool sync`. **Build both editions** (a normal build and `GLIMPSE_APP_STORE=1`), because `#if APP_STORE` code such as the tip jar only compiles in the store edition. Literals inside `Text("…")`, `Button("…")` and other SwiftUI initializers are localized automatically; strings built in code need `String(localized:)`, and computed button labels need a `Text` per case. Translate with the translator MCP, then review every string (glossary: `docs/l10n/glossary.md`).
