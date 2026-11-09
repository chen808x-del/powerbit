# powerbit Handoff

Last updated: 2026-11-09

## 1. Project location

- Project: `C:\Users\ASUS\Desktop\fitbit`
- Product name: `powerbit`
- Platform: Flutter, Android and Windows
- Current version: `1.2.8+22`
- Latest stable commit: the `1.2.8` release commit on `main` (see `git log -1`)

Use the existing project directory when starting another agent. Do not create a
new copy unless work must move to another computer.

## 2. Read these files first

1. `PRD.md` — product requirements and acceptance scope.
2. `task_plan.md` — implementation phases and final status.
3. `findings.md` — product, visual and technical decisions.
4. `progress.md` — implementation and verification history.
5. This file — current handoff state and operating constraints.

The `PRD.md` remains the source of product scope. If a later confirmed decision
conflicts with an older statement in another document, use the most recent
decision recorded in this file or in `findings.md`.

## 3. Current working-tree state

At handoff time, the latest commit contains the complete 1.2.8 release, including
its artifacts under `dist/`.

The working tree contains **unstaged deletions of legacy release files under
`dist/`**. These deletions were not included in the latest commit. Do not
restore, commit, or otherwise change them without explicit user approval.

`dist/` also still holds the superseded `powerbit-1.2.5`, `powerbit-1.2.6` and
`powerbit-1.2.7` artifacts; leave them in place unless the user asks to prune them.

Run a fresh status check before making changes:

```powershell
git status --short
git log -5 --oneline
```

Do not reset, clean, or discard the user's local work.

## 4. Product summary

`powerbit` is a local-first powerlifting planning and tracking app for a Chinese
speaking lifter. The user can generate or import an AI-assisted training plan,
execute planned sessions, record sets and RPE, review history and statistics,
manage multiple plans, and synchronize between their own Windows computer and
Android phone over the same Wi-Fi.

The application has no account system. AI use is configured with the user's own
API endpoint, model and API Key. Core training data remains local.

## 5. Current architecture

- UI/application: Flutter
- State management: Riverpod
- Routing: go_router
- Local database: SQLite through `sqlite3`
- HTTP: `http`
- Images and document extraction: local processing, plus image-capable AI calls
- Charts: `fl_chart`
- Windows packaging: Inno Setup

Important source areas:

- `lib/features/plan/` — plan creation, confirmation, preview and editing
- `lib/features/workout/` — workout execution, correction and copy semantics
- `lib/features/journal/` — calendar history, statistics and review
- `lib/features/ai/` — AI gateway, settings, clarification and background jobs
- `lib/features/templates/` — custom-template import, parsing and detail views
- `lib/features/sync/` — same-Wi-Fi synchronization
- `lib/features/backup/` — export, recovery and restore
- `lib/core/storage/` — SQLite and local path handling

## 6. Recently completed behavior

These behaviors are implemented and covered by tests:

- kg, reps and RPE use three visually equal metric cells with centered labels
  and values. Completed rows retain readable high-contrast values.
- Plan preview, generated-plan confirmation and plan-revision diff week cards
  all start collapsed. Scrolling does not automatically expand any week.
- Plan-revision comparison hides exercises whose set count, weight, reps and RPE
  are unchanged. Unchanged weeks remain visible and show `本周计划无改变` when
  expanded.
- New plan generation can continue after the user leaves the setup page while
  the app remains open.
- Custom-template analysis and summary generation have the same background
  behavior and resume their result when the import page is reopened.
- Final AI plan revisions run in the background. The pending plan is not
  replaced until the user reviews and applies the diff.
- Only one AI task may run at once. A second attempt displays exactly:
  `现在ai有一份尚未完成的任务`
- Completed or failed background AI work creates an app-wide notice with a
  route back to the relevant screen.
- Completed and unstarted journal days expose a three-dot menu with `编辑` and
  `复制到某日`.
- Completed workouts edit through `WorkoutCorrectionPage`. Unstarted planned
  days edit through `PlanDayEditorPage`.
- The old bottom `编辑训练记录` button has been removed.
- Copying a workout preserves movements and weight/reps/RPE values but clears:
  notes, workout feeling, workout comment, completion state and skipped state.
  Every copied set starts pending.
- If a target date already has a plan or workout, choices are:
  `覆盖当天计划`, `新增一练`, and `取消`.
- When multiple sessions exist on the target date, overwrite asks which session
  to replace.
- Multiple workouts on one calendar day can be selected individually from the
  journal calendar.
- The home page shows a compact Chinese date header instead of the product
  title, lists every training of the day with `开始` / `继续` / `查看`, and fits
  a 360×792 phone without scrolling.
- Workouts are also resolved by their stored session id, so a copied training is
  resumed instead of duplicated.
- The plan page keeps only its status subtitle; the journal page has no header
  and its tabs sit at the top.
- The bottom navigation background equals the page background in both themes.
- Journal day menus also expose `删除本次训练`, which soft deletes the workout
  record and keeps the plan day.
- Every calendar date opens the day page. Dates without records show
  `当日没有进行训练` with `添加训练`, which creates a blank workout that is not
  linked to a plan session.
- Statistics and journal volume count completed sets plus pending sets that have
  a recorded weight or reps; skipped and empty sets never count.
- A lift with a single completed workout renders value cards instead of a
  single-point chart, and the statistics tab states the counting rule.
- kg, reps and RPE share one metric cell with a fixed value slot and a forced
  strut; RPE uses a half-step picker sheet instead of an inline dropdown.
- The workout header button is `返回` for every entry point: it saves and pops.
  Finishing moved to `设置 → 结束训练`, which asks `完成训练？` (mentioning
  unfinished sets) before the feeling and supplement review. `最小化` saves and
  returns home without rebuilding an empty route stack.
- The selected bottom navigation label uses plate blue in both themes.
- The plan page status line shares the `计划库` heading style and has no rail.
- The journal calendar rows are 76 px tall with tighter internal spacing while
  keeping dates and body-part chips readable.
- The workout header shows `完成` only when the session is today and not yet
  finished; today's finished workout and any other day show `返回`, which saves
  and leaves without changing the completion state.
- Workout status is judged by date first: anything before today reads as
  completed, anything after today as not completed, and today's tick decides
  between in progress and completed. The journal calendar, the day picker and
  the header share this rule.
- Set editing uses the in-app keypad instead of the phone keyboard on the workout
  page, the plan editor and the correction page.
- The keypad switches kg/lb globally, marks a set as a warm-up (`热`), creates
  drop sets under the active set, duplicates the active set with its drop sets
  (`加一组`), copies weight/reps/RPE to the neighbouring set (`一键改 ↑/↓`), and
  opens the RPE picker.
- Warm-up sets never enter `已完成 X / Y 组`, volume or one-rep-max; drop sets
  add volume but not set count.
- The rest bubble can be dragged inside the overview area and tapped to open an
  enlarged overlay in the app palette; closing the overlay keeps the countdown.
- Weights are stored in kilograms; the kg/lb preference is remembered in
  `app_settings` and can be changed from the keypad or `我的 → 训练偏好`.
- The home card draws one block per working set of the day's training and lights a block for each completed set; rest days show no row, and a workout whose working sets are all ticked reads 今日已完成 and opens the log detail.
- PlanProgressBar shows N% · 已完成 A / 共 B 次训练 from finished trainings over the plan's total sessions; a workout created ahead of its date does not count.
- The pencil next to the plan name renames the plan; the dialog is prefilled and an empty name is refused.
- Action notes show as text until their pencil is tapped, on both the workout page and the correction page.
- The correction page edits every kg/次数/RPE value on the in-app keypad, supports 加一组, deleting a set (which removes the exercise at zero sets), 添加动作 from the common list or a custom name (default 20 kg × 8 @ RPE 8, not ticked), grey future-day ticks with 训练还没开始哦，不能完成, and starts a rest countdown when a working set is ticked.
- An empty workout opens no correction page: 编辑 only shows 还没有动作，先添加动作吧.
## 7. Important user expectations

- Confirm ambiguous behavior before implementing whenever the user asks for a
  clarification phase.
- Do not treat a geometry-only widget test as sufficient evidence for a visual
  alignment issue. Inspect the rendered result.
- Do not add automatic plan expansion. Expansion changes only after user action.
- Do not automatically commit. Commit only when the user explicitly asks.
- Preserve existing local data and existing user-created plans/logs.
- Keep the existing visual direction: the Load Sheet system with chalk,
  carbon, plate blue, collar red, loading yellow and plate green.
- A normal implementation request includes proportional verification, but a
  request to inspect or explain does not authorize broad unrelated edits.
- On this Windows host, do not rewrite project files with PowerShell
  `Set-Content`/`Out-File`: they re-encode UTF-8 text and corrupt Chinese
  characters. Use `[System.IO.File]::WriteAllText` with a `UTF8Encoding($false)`,
  or the editor tools.
- The user cares about wall-clock time and token cost. Do not silently run long
  or expensive steps. Tell the user in chat, with a rough time estimate, before:
  a full test suite when only some files matter, a release build (APK, Windows,
  installer), screenshot batches, reading whole multi-thousand-line files, or
  writing a large document in one pass. Prefer narrowing verification to the
  touched areas on non-release rounds and doing docs plus builds once per
  release.
- Always restate the request as a short, concrete requirement list (placement,
  default behavior, edge cases, what must NOT change) and ask to confirm it
  before implementing, instead of filling gaps with guesses. Ask about
  user-visible choices only; resolve code facts by inspection.

## 8. Verification status

Latest checks:

- Dart formatting: passed, no changes required
- `flutter analyze`: passed, no issues
- Full `flutter test`: passed, 141 tests
- Home set blocks: one block per working set, lit per completed set, rest days show none
- Plan progress: `N% · 已完成 1 / 共 4 次训练`; a future-dated blank record is ignored
- Plan rename: pencil opens a prefilled dialog, saves, refuses an empty name
- Notes pencil: the field appears only after tapping the pencil
- Correction page: app keypad, 加一组, delete down to zero removes the exercise, common/custom exercises default to 20 kg × 8 @ RPE 8, future ticks stay grey, ticking a working set starts `03:00` and counts down
- Android release build: passed
- APK metadata: version `1.2.8`, versionCode `22`, label `powerbit`
- APK signature: passed with APK Signature Scheme v2
- Windows release build: passed
- Windows installer: passed
- Installed Windows runtime: uninstall entry reports `1.2.8`, window title `powerbit`, launched against the existing database
- Existing local database retained through the Windows upgrade; main file hash `3C0E0CAFFE35A58E16E3D2F6AE7E24BD2EB920FEF57B2830C27782EAD13EB6A0` unchanged, 21 records, SQLite integrity check `ok`

Artifacts:

- `dist/powerbit-1.2.8.apk`
- `dist/powerbit-Setup-1.2.8.exe`

SHA-256:

```text
976CE53942ABFE589E07DF297D8A34CE8C2ADB70D35D0D707E4DE6F17D2AB8ED  powerbit-1.2.8.apk
8DB4D9055014B1DFA2E2ADED9FEC746E2E7E2FB6116A7091F7CEAC754497391A  powerbit-Setup-1.2.8.exe
```

## 9. Build and test commands

Run from the project directory:

```powershell
flutter analyze
flutter test
flutter build apk --release
flutter build windows --release
```

Build the Windows installer after the Windows release build:

```powershell
& "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe" "installer\windows.iss"
```

Copy the Android artifact to its release name:

```powershell
Copy-Item "build\app\outputs\flutter-apk\app-release.apk" "dist\powerbit-1.2.8.apk" -Force
```

If the version changes, update:

- `pubspec.yaml`
- `lib/features/backup/backup_service.dart`
- `installer/windows.iss`
- `docs/UAT_REPORT.md`
- `dist/UAT_REPORT.md`
- `dist/SHA256SUMS.txt`

## 10. Local data and secrets

The real training database is outside the repository:

```text
C:\Users\ASUS\AppData\Local\PowerliftingTracker\powerlifting.db
```

Related local folders:

- `C:\Users\ASUS\AppData\Local\PowerliftingTracker\attachments`
- `C:\Users\ASUS\AppData\Local\PowerliftingTracker\recovery`

The database contains the user's profile, plans, workout logs, reviews,
template data, drafts, settings and synchronization metadata. It does not
contain the user's API Key.

The API Key is stored in the platform secret store and is not committed.

Do not modify, replace or delete the real database or secret store while
developing. Use in-memory databases or test fixtures in automated tests.

For moving a user's data to another computer, use the app's backup/export and
restore functionality rather than copying a live database.

## 11. External checks still requiring the user's hardware

- Install the latest APK on the user's OnePlus 13 running Android 15.
- Tap `从图片导入` and confirm that the Android 15 photo-picker fix prevents the
  previous immediate crash.
- Confirm real Android rendering and one-handed workout usability on the
  physical device.
- Run a physical Android-to-Windows same-Wi-Fi synchronization test.
- Exercise live AI calls with the user's own configured endpoint and API Key.

These are environment checks, not permission to weaken automated acceptance
criteria.

## 12. Suggested first action for the new agent

Read the required documents, inspect the current Git state, and then ask the user
what task to continue. Do not start changing code from this handoff alone.
