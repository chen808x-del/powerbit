# UAT and Verification Report

- Date: 2026-11-07
- Version: 1.0.10
- Build: 11

## Automated verification

| Check | Result |
| --- | --- |
| Dart formatting | Passed, no changes |
| `flutter analyze` | Passed, no issues |
| `flutter test` | Passed, 60 tests |
| Windows Release build | Passed |
| Android Release build | Passed |
| Windows Release runtime launch | Passed; process remained running |
| Windows installer | Passed; silent per-user install and installed-app launch |
| Windows first-run database creation | Passed; local SQLite database created |
| Windows automatic recovery point | Passed |
| Bundled SQLite native libraries | Passed; Android ARMv7/ARM64/x86_64 and Windows DLL present |
| APK signature verification | Passed with APK Signature Scheme v2; personal sideload certificate is the Android debug signer |
| APK package metadata | Passed; package and Chinese app label present |

## Automated coverage highlights

- Navigation and home states.
- Profile persistence across close and reopen.
- Weekday and interval plan scheduling.
- Plan draft persistence.
- AI request normalization, errors and structured plan validation.
- Candidate and active plan editing permissions.
- Workout resume, performed sets, completion feeling and comment.
- RPE adjustment response parsing.
- DeepSeek thinking-mode disablement, forced JSON output and truncated-output handling.
- Long plans split into bounded AI batches.
- Week expansion state remains stable while scrolling the generated-plan review.
- Generated plan remains available as a draft after leaving the confirmation screen.
- Multiple plans remain stored while only one plan is active.
- Switching plans supports a chosen starting week and starting date.
- Workout overview uses exercise cards, set-progress dots and a running timer.
- Workout detail supports set menus, exercise settings and a rest countdown.
- Minimizing a workout returns home while preserving elapsed training state.
- Training time remains stopped until the first completed set, with pause and resume controls.
- Exercise cards expand and collapse in place.
- Rest countdown appears only while active with a scaled entry animation.
- Workout title text is editable only after tapping the edit icon.
- Opening workout menus dismisses the text-input keyboard.
- Rest countdown uses an opaque 70-pixel control to avoid obscuring nearby values.
- Completed-set fields retain readable labels and values on the accent background.
- kg, reps and RPE use equal-height aligned tiles with labels inside each field.
- Opening settings or set menus dismisses active text-field focus.
- Dialog cancel and confirm actions use equal large touch targets.
- Workout RPE uses 5.0-10.0 in 0.5 steps.
- Completed and skipped sets can be returned to pending.
- Historical volume and estimated 1RM calculations.
- History calendar displays completed training volume and trained body parts.
- Skipped and unfinished sets are excluded from workout and exercise volume.
- Training detail shows total volume, duration, completed/skipped set states and plan comparison.
- Unstarted plan days show each planned set in its own readable row with weight, reps, RPE and action notes.
- Cycle review unlock policy.
- Real local HTTP pairing, synchronization and conflict detection.
- Conflict resolution logic.
- Backup ZIP with attachments, restore, corruption protection and recovery-point pruning.
- API Key excluded from ordinary configuration records.

## External verification still required

The following checks require resources not present in the current environment:

1. Android install/run smoke test.
   - APK build, signature and metadata checks pass.
   - No physical Android device is connected.
   - The local Android emulator remains offline because the Windows host lacks a usable hypervisor driver. Installing that driver requires administrator approval.
2. Live AI provider smoke test.
   - Request/response behavior is covered with a mock HTTP service.
   - No user API Key or service endpoint was supplied for a live call.
3. Cross-device physical LAN test.
   - Real HTTP pairing, synchronization and conflict behavior pass between two local service instances.
   - A final pass on one physical Android phone and one Windows computer remains necessary to confirm the local firewall/router configuration.

These items do not change the implemented acceptance criteria. They are environment-level execution checks.

## Release artifacts

- `dist/powerlifting-assistant-1.0.10.apk`
- `dist/PowerliftingTracker-Setup-1.0.10.exe`

## Build commands

```powershell
flutter analyze
flutter test
flutter build apk --release
flutter build windows --release
```
