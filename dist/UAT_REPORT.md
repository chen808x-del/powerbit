# UAT and Verification Report

- Date: 2026-11-07
- Version: 1.2.2
- Build: 16

## Automated verification

| Check | Result |
| --- | --- |
| Dart formatting | Passed; all Dart sources formatted |
| `flutter analyze` | Passed, no issues |
| `flutter test` | Passed, 85 tests |
| Windows Release build | Passed |
| Android Release build | Passed |
| Windows Release runtime launch | Passed; process remained running |
| Windows installer | Passed; silent per-user install and installed-app launch |
| Windows first-run database creation | Passed; local SQLite database created |
| Windows 1.2.2 upgrade | Passed; installed runtime reports 1.2.2+16 and the existing database remains present |
| Windows automatic recovery point | Passed |
| Bundled SQLite native libraries | Passed; Android ARMv7/ARM64/x86_64 and Windows DLL present |
| Bundled design fonts | Passed; Noto Sans SC and Barlow Condensed assets present |
| APK signature verification | Passed with APK Signature Scheme v2; personal sideload certificate is the Android debug signer |
| APK package metadata | Passed; version 1.2.2, versionCode 16, package ID retained and `powerbit` app label present |
| Launcher icon assets | Passed; legacy, round and adaptive Android icons generated from the supplied artwork |
| Windows icon resources | Passed; multi-size ICO used by the executable and installer |
| Template/document extraction | Passed for TXT, CSV, DOCX, XLSX and PDF fixtures |
| Android picker launch fallback | Passed compilation; photo picker falls back to document image picker on launch failure |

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
- kg, reps and RPE use equal-height aligned borderless fields with labels above the value baseline.
- Opening settings or set menus dismisses active text-field focus.
- Dialog cancel and confirm actions use equal large touch targets.
- Workout RPE uses 5.0-10.0 in 0.5 steps.
- Completed and skipped sets can be returned to pending.
- Historical volume and estimated 1RM calculations.
- History calendar displays completed training volume and trained body parts.
- Skipped and unfinished sets are excluded from workout and exercise volume.
- Training detail shows total volume, duration, completed/skipped set states and plan comparison.
- Unstarted plan days show each planned set in its own readable row with weight, reps, RPE and action notes.
- The app uses the Load Sheet visual system with calibrated plate colors, sleeve rails and segmented progress tracks.
- Bundled Barlow Condensed data typography and Noto Sans SC Chinese typography.
- Primary navigation, home, plan, journal, profile and workout screens use the new visual hierarchy.
- Plan setup, preview, AI settings, templates, sync, backup and editor screens adopt the same responsive design language.
- Motion is limited to functional progress fills, navigation state and workout interactions, with reduced-motion support.
- AI clarification supports one question at a time, typed answers, editable history, ten-question batches and final-summary confirmation.
- Template and plan-edit clarification drafts persist locally across reopening.
- AI plan revision uses validated session patches, preserves unchanged dates/sessions, retries malformed JSON once and displays before/after sets.
- Image, PDF, TXT, CSV, XLSX and DOCX import supports five files at 20MB each; empty scanned PDFs are retained with an actionable warning.
- Completed workout sets receive row-level green emphasis.
- The manual plan-day picker has a fixed spacious header with an independently scrolling list.
- AI summaries use structured goal/change/preserve/risk sections in a full-screen confirmation page.
- Plan differences show only changed exercises in aligned before/after cards grouped by collapsible week.
- Set-number, kg, reps and RPE now share locked metric label and value slots.
- Saved custom templates open into a detail page with their description, parsed structure, source text and local images.
- AI plan revisions continue in the background after leaving the confirmation flow, with completion and failure notices plus a return action.
- The product is branded as `powerbit` across the in-app title, Android label, Windows window and installer.
- Android legacy, round and adaptive launcher icons use the supplied artwork.
- Windows executable resources and installer use a multi-resolution version of the supplied icon.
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
   - The Android 15 OnePlus image-picker crash fix requires a final smoke test with the new `1.2.2` APK on the user's phone.
2. Live AI provider smoke test.
   - Request/response behavior is covered with a mock HTTP service.
   - No user API Key or service endpoint was supplied for a live call.
3. Cross-device physical LAN test.
   - Real HTTP pairing, synchronization and conflict behavior pass between two local service instances.
   - A final pass on one physical Android phone and one Windows computer remains necessary to confirm the local firewall/router configuration.
4. Pixel-level live-window visual review.
   - The Windows app installs, launches, remains running and opens the existing local database.
   - Automated widget tests cover a 390 px phone viewport and primary screens.
   - Computer Use visual inspection was blocked by the Windows automation approval timeout; it was not bypassed.

These items do not change the implemented acceptance criteria. They are environment-level execution checks.

## Release artifacts

- `dist/powerbit-1.2.2.apk`
- `dist/powerbit-Setup-1.2.2.exe`

SHA-256:

```text
CD0A57E17D26A8BA61F233C9F8BCB78DB1A4607E4DF403046C574EEC1BF6BC78  powerbit-1.2.2.apk
A1F59168CA5CE4FCCCC40C24482E6CC1953A93266261C6DE7BB47C9C96CBB501  powerbit-Setup-1.2.2.exe
```

## Build commands

```powershell
flutter analyze
flutter test
flutter build apk --release
flutter build windows --release
```
