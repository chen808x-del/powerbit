# Progress Log

## Session: 2026-11-09

### Home set blocks, plan progress, renaming and the correction editor (1.2.8)

- **Status:** implementation complete, release verified
- Requested changes:
  - The home card's set blocks follow the real working-set count and light up as sets finish.
  - The plan page replaces the segmented track with a progress bar and percentage.
  - A pencil next to the plan name renames the plan.
  - Notes only turn into a field after tapping a pencil.
  - The correction page needs the in-app keypad, set/exercise editing, the common-exercise picker and a rest countdown.
- Completed:
  - `_WorkingSetSegments` / `_SetSegmentTrack` draw the home card blocks; rest days show no row; a workout whose working sets are all ticked reads 今日已完成 and opens the log detail.
  - `PlanProgressBar` shows `N% · 已完成 A / 共 B 次训练`, counting only finished trainings (`isFinishedWorkout`).
  - `PlanRepository.renamePlan` plus `_PlanRenameDialog` behind the pencil; empty names are refused.
  - `_ExerciseNotes` and `_CorrectNotes` hide notes behind a pencil.
  - `workout_correction_page.dart` rebuilt: in-app keypad per value, 加一组, 删除组 (removes the exercise at zero sets), 添加动作 with common exercises and a custom name, grey future-day ticks with the notice, and a rest countdown on ticking a working set.
  - `MetricCell` / `MetricValueCell` shared between the workout and correction pages; the enlarged rest ring's arc is now yellow.
  - Release version advanced to 1.2.8+22.
- Verification:
  - `dart format lib test` reported 0 changes; `flutter analyze` reported no issues; `flutter test` passed 141 tests.
  - Screenshots for the correction page, its keypad and the workout overview were regenerated and reviewed.

## Verification (1.2.8)

| Check | Result |
|------|--------|
| Dart formatting | Passed, 0 changes required |
| `flutter analyze` | Passed, no issues |
| Full Flutter test suite | Passed, 141 tests |
| Home set blocks | Passed; one block per working set, lit per completed set, rest days show none |
| Plan progress | Passed; `N% · 已完成 1 / 共 4 次训练`, a future-dated blank record is ignored |
| Plan rename | Passed; pencil opens a prefilled dialog, saves to the database, refuses an empty name |
| Notes pencil | Passed; the field appears only after tapping the pencil and the text is kept |
| Correction editing | Passed; keypad input without the phone keyboard, 加一组, delete to zero removes the exercise, common and custom exercises default to 20 kg × 8 @ RPE 8 |
| Correction rest timer | Passed; ticking a working set starts `03:00` and counts down, warm-up sets do not, closing the bubble stops it |
| Future day | Passed; tick stays grey and shows 训练还没开始哦，不能完成 |
| Empty workout edit | Passed; 还没有动作，先添加动作吧 is shown instead of opening the correction page |
| Android release APK | Passed; `dist/powerbit-1.2.8.apk`, version 1.2.8 (22), v2 signature, `powerbit` label |
| Windows release build | Passed; `dist/powerbit-Setup-1.2.8.exe`, silent install, installed app launches and opens the existing database |
| Database safety | Passed; `powerlifting.db` SHA-256 unchanged by install and launch, integrity check `ok`, records intact |


## Session: 2026-11-08

### In-app keypad, day-aware status and draggable rest timer (1.2.7)

- **Status:** implementation complete, release verified
- Requested changes:
  - A workout-day decision tree: today's unfinished workout shows `完成`, today's finished or any other day shows `返回`; status colours follow date first.
  - A rest ring that can be dragged and tapped to enlarge, restyled in the app palette.
  - The app's own keypad instead of the phone keyboard while editing sets, with unit switch, warm-up, drop sets, duplicate and copy actions.
- Completed:
  - `workout_day_status.dart` decides completed/in-progress/not-completed by date first and drives the header button, the journal calendar and the multi-workout picker.
  - `WorkoutKeypad` replaces the phone keyboard on the workout page and the plan editor; `NumericKeypad` serves simpler single-value fields.
  - Warm-up sets render `热` and are excluded from set totals, volume and one-rep-max; drop sets render as indented children, count toward volume only, and copy together with their parent.
  - `加一组` duplicates the active set and its drop sets below it; `一键改 ↑/↓` copies weight, reps and RPE to the neighbouring set.
  - The rest bubble is draggable, opens an enlarged overlay in the app palette, and closing the overlay keeps the countdown running; the system back button closes the keypad or the overlay first.
  - `WeightUnit` and `weightUnitProvider` add a remembered kg/lb preference (stored in `app_settings`, weights always saved in kg) with a switch on `我的 → 训练偏好`.
  - Statistics and journal volume use the warm-up/drop-set rules.
  - Release version advanced to 1.2.7+21.
- Verification:
  - `dart format lib test` reported 0 changes; `flutter analyze` reported no issues; `flutter test` passed 127 tests.
  - Rendered screenshots for the keypad, drop sets and rest overlay were regenerated and reviewed.

## Verification (1.2.7)

| Check | Result |
|------|--------|
| Dart formatting | Passed, 0 changes required |
| `flutter analyze` | Passed, no issues |
| Full Flutter test suite | Passed, 127 tests |
| Day-aware header | Passed; today unfinished shows `完成`, past workout shows `返回` |
| Day-aware status | Passed; past in-progress reads completed, today follows the tick, future stays not completed |
| In-app keypad | Passed; keypad replaces the phone keyboard on the workout page and the plan editor |
| Warm-up rule | Passed; `热` chip shown, set excluded from `已完成 X / Y 组` |
| Drop-set rule | Passed; child rows appear, volume counts, set count does not |
| Duplicate and copy actions | Passed; `加一组` copies drop sets, `一键改` writes weight/reps/RPE to the neighbour |
| Units | Passed; switching to lb stores 102.06 kg for 225 lb and persists the preference |
| Rest overlay | Passed; dragging, enlarging and dismissing keep the timer running |
| Android release APK | Passed; `dist/powerbit-1.2.7.apk`, version 1.2.7 (21), v2 signature, `powerbit` label |
| Windows release build | Passed; `dist/powerbit-Setup-1.2.7.exe`, silent install, installed app launches and opens the existing database |
| Database safety | Passed; `powerlifting.db` SHA-256 unchanged by install and launch, integrity check `ok`, 14 records intact |

## Session: 2026-11-07

### Workout exit, navigation contrast and calendar density (1.2.6)

- **Status:** implementation complete, release verified
- Reported issues:
  - Starting a workout on a rest day and tapping `最小化` produced a black screen.
  - The selected bottom navigation label was unreadable against the page background.
  - The plan page kept a large title and a blue rail; its subtitle was smaller than `计划库`.
  - The journal calendar rows were too tall.
  - The workout header needed `返回` instead of `完成`, while finishing moved into the settings sheet.
- Completed:
  - `最小化` now pops the navigator stack to its first route before letting go_router return home, so a workout opened from the journal cannot rebuild an empty stack.
  - `_addTraining` only pops the day page when it is still current, removing the double-pop after a minimize.
  - The workout header button is `返回` for every entry point: it saves the workout and returns to the previous page, and all four bottom actions stay.
  - Finishing lives in `设置 → 结束训练` and still asks `完成训练？` with the unfinished-set count before the feeling and supplement review.
  - The selected bottom navigation label uses plate blue in both themes instead of white.
  - The plan page renders its status line as a plain heading with the same size, weight and colour as `计划库`; the rail and large title are gone.
  - The journal calendar row height dropped from 94 to 76 with tighter internal spacing, keeping dates and body-part chips legible.
  - Release version advanced to 1.2.6+20.
- Verification:
  - `dart format lib test` reported 0 changes; `flutter analyze` reported no issues; `flutter test` passed 112 tests.
  - Rendered screenshots for home, plan, journal and workout were regenerated and reviewed.
  - APK and Windows builds passed; the installer installed silently, the uninstall entry reports 1.2.6, and the installed app launched against the existing database.

## Verification (1.2.6)

| Check | Result |
|------|--------|
| Dart formatting | Passed, 0 changes required |
| `flutter analyze` | Passed, no issues |
| Full Flutter test suite | Passed, 112 tests |
| Rest-day minimize | Passed; no exception and the home quick entries stay visible |
| Rest-day return | Passed; `返回` closes the workout page and shows the journal month |
| Header return semantics | Passed; `返回` saves, keeps the workout in progress, and `设置 → 结束训练` still confirms |
| Bottom navigation contrast | Passed; selected label blue on both themes, label differs from the background |
| Plan page heading | Passed; status line matches `计划库` size, weight and colour, no rail |
| Journal calendar density | Passed; row extent 76, calendar renders without overflow |
| Android release build | Passed |
| APK metadata | Version 1.2.6, versionCode 20, label powerbit |
| APK signature | Passed, APK Signature Scheme v2 |
| Windows release build | Passed |
| Windows installer | Passed |
| Installed Windows runtime | Uninstall entry reports 1.2.6 and the app launched with window title `powerbit` |
| Existing local database after upgrade | Retained; main file hash unchanged and SQLite integrity check ok |
| Release artifacts | `dist/powerbit-1.2.6.apk` and `dist/powerbit-Setup-1.2.6.exe` |
| SHA-256 | APK `5A5CA508…4438CB`, installer `26E3423D…7BC1F9` |

### Home one-screen layout, journal actions and statistics repair

- **Status:** implementation complete, release verification pending
- Reported issues:
  - The home page could not show all content without scrolling.
  - Statistics showed almost no data.
  - Only the first of several same-day trainings could be opened from home.
  - kg, reps and RPE were still not aligned in the workout page.
  - The journal day menu had no delete action.
  - Tapping a date without a record did nothing useful.
- Completed:
  - Home now uses a compact Chinese date header, a single line of sync status, and keeps the quick-entry card; the product title and the large data card are gone.
  - Home lists every session of the day with `开始` / `继续` / `查看` actions, including copied and extra workouts.
  - Workout lookup now also matches the stored session id, so copied training is resumed instead of duplicated.
  - The plan page keeps only its status subtitle; the journal page header is removed and its tabs moved to the top.
  - The bottom navigation background now equals the page background on both themes.
  - The journal day menu gained `删除本次训练`, which soft deletes only the workout record and keeps the plan day.
  - Every calendar date opens the day page; empty days show `当日没有进行训练` with `添加训练`, which creates a blank workout and opens the workout page.
  - kg, reps and RPE now render through one metric cell with a shared strut and a fixed-height value slot; the RPE dropdown became a half-step picker that cannot shift the value.
  - Statistics and journal volume now count completed sets plus pending sets with a recorded weight or reps; skipped and empty sets stay excluded.
  - Single-point statistics render as value cards with a summary; empty states explain the counting rule and offer `全部记录`.
  - The workout header now shows `完成` instead of `返回`; it asks `完成训练？` first, then runs the feeling and supplement review before marking the training completed.
  - Release version advanced to 1.2.5+19.

## Verification (1.2.5)

| Check | Result |
|------|--------|
| Dart formatting | Passed, 0 changes required |
| `flutter analyze` | Passed, no issues |
| Full Flutter test suite | Passed, 108 tests |
| Home single-screen fit | Passed; `maxScrollExtent == 0` at 360×792 and 390×844 |
| Same-day multi-training entries | Passed; second session starts from home |
| Journal delete and blank-day training | Passed; record removed, plan day kept, blank workout created |
| Statistics counting rule | Passed; recorded pending sets count, skipped/empty sets do not |
| Metric alignment | Passed; label and value baselines identical, rendered screenshots reviewed |
| Android release build | Passed |
| APK metadata | Version 1.2.5, versionCode 19, label powerbit |
| APK signature | Passed, APK Signature Scheme v2 |
| Windows release build | Passed |
| Windows installer | Passed |
| Installed Windows runtime | Reports 1.2.5+19 and remained responsive |
| Existing local database after upgrade | Retained, unchanged |
| Release artifacts | `dist/powerbit-1.2.5.apk` and `dist/powerbit-Setup-1.2.5.exe` |
| SHA-256 | APK `B2814B8C…6D61303E`, installer `51AE5AC4…50065866` |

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
