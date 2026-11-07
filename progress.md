# Progress Log

## Session: 2026-11-07

### Android picker and review-screen fixes

- **Status:** complete
- New issues:
  - OnePlus 13 / Android 15 crashes immediately when opening image import.
  - AI summary remains a long text dialog with poorly placed actions.
  - Plan diff only exposes collapsed session headers and is hard to compare.
  - Workout metric values still need a guaranteed shared baseline.
- Planned fixes:
  - Try Android Photo Picker without document-only flags, catch failures, and fall back to `ACTION_OPEN_DOCUMENT`.
  - Convert summaries to structured sections and a full-screen review page.
  - Use pair-based before/after cards for changed exercises only.
  - Use one reusable metric-cell layout for labels and values.
- Completed:
  - Android 15 uses the system photo picker; launch failures fall back safely to the document image picker.
  - AI summaries now return goal, changes, preserved items and risks.
  - The summary screen is full-page with fixed bottom actions and no “不正确” button.
  - The diff screen shows only changed exercises in before/after columns with fixed actions.
  - Metric labels and values use shared slots and baselines.
  - Weekly diff cards expand and collapse independently, and unchanged exercises are omitted.
  - Saved custom templates open into a detail page with description, parsed output, source text and images.
  - Confirmed AI plan edits run in the background; completion and failure remain visible from the plan screen.
  - Release version advanced to 1.2.2+16.

### AI clarification and training UI refinement

- **Status:** complete
- Added a shared clarification engine with up to 10 questions per round, one question at a time, yes/no, single, multiple and free-text answers.
- Added editable question history, mandatory understanding summaries, local draft persistence and ten-question supplement handling.
- Template import now supports JPEG, PNG, GIF, WebP, PDF, TXT, CSV, XLSX and DOCX, up to five files at 20MB each.
- Images use `deepseek-flash` vision; PDF and Office files use local text extraction and retain empty/scanned files with an actionable warning.
- Pending-plan AI revision now uses validated session patches, preserves schedule and untouched sessions, retries malformed JSON once and displays before/after set values.
- Token ceilings are 8192 for clarification/summary, 16384 for template parsing and 32768 for plan generation/revision.
- Workout set fields are borderless and aligned; completed sets use a green row with high-contrast values.
- The manual plan-day picker now has a roomy fixed header and a separately scrolling list.
- Replaced the app icon with the latest supplied artwork and rebuilt Android/Windows resources.

## Verification

| Check | Result |
|------|--------|
| Dart formatting | Passed |
| `flutter analyze` | Passed, no issues |
| Full Flutter test suite | Passed, 93 tests |
| Android release build | Passed |
| Android APK signature | Passed, APK Signature Scheme v2 |
| Android metadata | Version 1.2.3, versionCode 17, label powerbit |
| Android native resources | SQLite and bundled fonts present |
| Windows release build | Passed |
| Windows installer | Passed |
| Installed Windows runtime | Version 1.2.3+17, responding, database retained |
| Existing local database after upgrade | Present |
| SHA-256 checksums | Both release artifacts match |
| Android 15 picker build | Passed; photo-picker fallback compiled into 1.2.3 |
| Windows upgrade to 1.2.3 | Passed; local database retained |
| Final static analysis | Passed; no issues |
| Final full regression suite | Passed, 93 tests |
| Final APK verification | Passed; v2 signature, version 1.2.3, versionCode 17 |
| Final release artifacts | `dist/powerbit-1.2.3.apk` and `dist/powerbit-Setup-1.2.3.exe` |

## Error Log

| Timestamp | Error | Resolution |
|-----------|-------|------------|
| 2026-11-07 | `file_selector` required Windows Developer Mode | Removed the plugin and implemented native image/file multi-selection channels. |
| 2026-11-07 | AI type `multiple` was parsed as single choice | Added the missing alias. |
| 2026-11-07 | Manual-edit test could not find a lazily built button | Changed the test to scroll until the button was visible. |
| 2026-11-07 | The plan-picker test scroll finder matched multiple scrollables | Scoped scrolling to the primary scrollable. |
| 2026-11-07 | Weekly diff header was below the fixed action bar in the test viewport | Scrolled the header into view before tapping. |
| 2026-11-07 | Navigation widget test lacked Riverpod scope after the background-job listener was added | Wrapped the test app in `ProviderScope`. |

### Alignment, background AI and journal actions

- **Status:** complete
- Added shared background task activity and single-task enforcement across plan generation, template parsing and plan revisions.
- Added exact busy-state feedback, completion/failure notices and resumable results.
- Reworked workout metric cells into equal, centered visual columns and captured rendered phone-width screenshots.
- Made preview, confirmation and diff week cards default to collapsed and persist explicit expansion state while scrolling.
- Filtered changed actions by set values, while keeping unchanged weeks visible with the confirmed empty message.
- Added journal-day edit/copy menus, removed the old bottom edit button, and implemented overwrite/add/cancel plus specific-session selection.
- Release candidate: 1.2.3+17.
- Final static analysis passed with no issues.
- Final full regression suite passed with 93 tests.
- Android APK verified as version 1.2.3, versionCode 17 with APK Signature Scheme v2.
- Windows runtime verified as 1.2.3+17 after silent installation; the existing local database remained present.
- Release artifacts: `dist/powerbit-1.2.3.apk` and `dist/powerbit-Setup-1.2.3.exe`.
