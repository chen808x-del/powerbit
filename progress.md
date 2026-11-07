# Progress Log

## Session: 2026-11-07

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
| Full Flutter test suite | Passed, 80 tests |
| Android release build | Passed |
| Android APK signature | Passed, APK Signature Scheme v2 |
| Android metadata | Version 1.2.0, versionCode 14, label powerbit |
| Android native resources | SQLite and bundled fonts present |
| Windows release build | Passed |
| Windows installer | Passed |
| Installed Windows runtime | Version 1.2.0+14, responding, title powerbit |
| Existing local database after upgrade | Present |
| SHA-256 checksums | Both release artifacts match |

## Error Log

| Timestamp | Error | Resolution |
|-----------|-------|------------|
| 2026-11-07 | `file_selector` required Windows Developer Mode | Removed the plugin and implemented native image/file multi-selection channels. |
| 2026-11-07 | AI type `multiple` was parsed as single choice | Added the missing alias. |
| 2026-11-07 | Manual-edit test could not find a lazily built button | Changed the test to scroll until the button was visible. |
| 2026-11-07 | The plan-picker test scroll finder matched multiple scrollables | Scoped scrolling to the primary scrollable. |
