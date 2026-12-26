# Changelog

All notable changes to Capnia are listed here.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), versions: [SemVer](https://semver.org/).

## [Unreleased]

Version 1.2.0 (in `manifest.xml`), not yet on the Connect IQ Store.

### Added
- Screen tap during a hold logs a contraction (a tap never stops the session).
- Pre-hold alerts at T-30, T-20 and T-10 s with distinct melodies and vibrations, then beeps from T-5 s.
- Custom session (bike, cardio machine, rower, run, walk, static) with a heart-rate cut-off on dynamic holds.
- Apache 2.0 license, `NOTICE.md`, `THIRD-PARTY-LICENSES.md` and this changelog.
- CI: lint, strict build for every watch and unit-test build on each push; signed store package attached to each GitHub release.

### Changed
- Holds and rests up to 10 min (was 5).
- Values are edited with up/down instead of cycling through every value.
- Heart-rate sparkline in red, lungs icon for SpO2.
- Older settings and history are migrated.

## [1.1.0] - 2026-11-16

### Added
- SpO2, heart-rate variability (RMSSD) and respiration rate on static tables (CO2 / O2 / Max), recorded in the FIT file.
- Session history: sessions and best hold per protocol, 7-session RMSSD baseline, "PB!" in the summary.
- PHYSIO summary page, shown when something was measured.
- Live SpO2 next to the heart rate during static tables.
- Activity name translated in Garmin Connect.
- 66 more watches (89 targets), including the fēnix 5 Plus and fēnix 6 Pro families and the Forerunner 945.

### Changed
- Minimum Connect IQ API level lowered to 3.3.0.

## [1.0.1] - 2026-11-14

### Fixed
- START button ignored during a session.

## [1.0.0] - 2026-11-13

First release of **Capnia**, a dry freediving training app: CO2 / O2 tables, contraction analysis,
bradycardia biofeedback and FRC walking apneas. English, French and Italian; Descent compatible.
