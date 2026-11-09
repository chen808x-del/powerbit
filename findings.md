# Findings & Decisions

## Requirements
- When an unstarted plan day is opened from the training-log calendar, show each planned set clearly instead of compressing sets into slash-separated text.
- Each exercise card should show the movement name, planned zero-volume state, numbered set rows, and readable `weight × reps · RPE` data.
- Preserve action notes and match the app's warm paper, dark ink and orange accent colors.

## Research Findings
- Screenshot 1 currently displays set groups as a single line, for example `82.5kg×3@6 / 94.5kg×3@7 / 106kg×3@8`.
- Screenshot 2 uses one exercise card with a numbered row per set, for example `77 kg × 5 次 · RPE 6`, plus a trailing dash for an unperformed set.
- The code path is `_PlanOnly` in `lib/features/journal/journal_detail_page.dart`; completed workouts already use a separate per-set row implementation.

## Technical Decisions
| Decision | Rationale |
|----------|-----------|
| Add a dedicated planned-set row | Planned sets are not completed or skipped; a neutral dash communicates that distinction. |
| Show `0 容量` for the unstarted action | Matches the requested visual reference and makes clear no sets have contributed volume. |
| Keep the action note below set rows | Preserves coaching detail without competing with the primary set values. |

## Issues Encountered
| Issue | Resolution |
|-------|------------|

## Resources
- `lib/features/journal/journal_detail_page.dart`
- `test/journal_history_test.dart`
- `C:\Users\ASUS\Documents\Tencent Files\857249276\nt_qq\nt_data\Pic\2026-11\Ori\91dde6ae9663dcd3d5e7bf924d2fd861.jpg`
- `C:\Users\ASUS\AppData\Local\Temp\codex-clipboard-815bb45f-268c-4f17-bbbc-9e1e5411a979.png`

## Visual/Browser Findings
- Reference 1: the unstarted plan day has a heading and simple exercise cards; each description is a wrapped slash-separated set list.
- Reference 2: the exercise header is followed by light-gray full-width set rows. Every row begins with its set number, shows values in a clear sentence, and ends with a neutral dash.
- The requested result prioritizes scanability during a workout while retaining the existing warm neutral background and orange action icons.

## 2026-11-07 App-wide redesign brief

### Target user
- A Chinese-speaking intermediate or advanced raw powerlifter.
- Trains the squat, bench and deadlift with RPE-based autoregulation.
- Usually trains alone, logs sets on a phone, and reviews the cycle on a Windows computer.
- Needs to know what to do now, record it with one hand, and compare actual work against the plan without decoding dense text.

### Core tasks
1. Check today's training decision and resume or start the session.
2. Generate, preview, edit or switch a structured training plan.
3. Log weight, reps and RPE quickly while moving between sets.
4. Review completed volume, set details, estimated max and body-part history.
5. Manage AI, profile, templates, backup and same-Wi-Fi synchronization when needed.

### Content characteristics
- Dense but highly structured numbers: weeks, sets, kilograms, reps, RPE and volume.
- Status-heavy data: planned, active, completed, skipped, missed, rest and review.
- Chinese labels mixed with established lifting notation such as SBD, RPE, 5/3/1 and peaking.
- Values must remain legible at arm's length, in poor gym lighting, and in one-handed use.
- Training data is the hero; AI and settings are supporting tools.

### Visual concept: Load Sheet
- Treat each training day like a meet loading sheet clipped to the platform, not a generic dashboard.
- A thin "sleeve rail" runs through primary surfaces. Colored plate markers encode real state.
- The visual system borrows from calibrated plates, barbell collars and written attempt cards.
- Layout is left-aligned and information-dense, with one strong anchor per page and quieter rows around it.

### Token system
- `Chalk #E9EAE4`: cool mineral background, deliberately distinct from cream.
- `Carbon #121719`: primary text and high-emphasis surfaces.
- `Plate Blue #2C62FF`: active plan, primary action and selected navigation.
- `Collar Red #D9483B`: intensity, destructive action and missed training.
- `Loading Yellow #F2C94C`: current rest/warning/high-attention state.
- `Plate Green #2F7D5B`: completed work.
- Surface uses a chalk-white derivative rather than a seventh core hue.

### Typography
- Display/data: Barlow Condensed SemiBold/Bold with tabular numerals, giving a scoreboard and loading-sheet voice.
- Chinese/body: Noto Sans SC variable, with strong weight contrast and generous line height.
- Numbers and SBD abbreviations use Barlow Condensed; Chinese labels never depend on condensed Latin glyphs.
- Main heading scale: 32/26/20/16/14; body 15 with 1.5 line height.

### Layout concept
```
┌ chalk page ─────────────────────────┐
│ PLATE RAIL  page title + live status │
│ ▌           current training anchor  │
│ ▌           dense data rows          │
│ ▌           quieter secondary tools  │
└──────────────────────────────────────┘

Primary surfaces: rail + asymmetric header + open data field
Rows: squared data tracks, not uniform floating cards
Navigation: a loaded bottom rail with one highlighted plate
```

### Motion
- One entry moment per primary page: the sleeve rail fills once, 320–420 ms.
- Action-triggered motion only: completing a set fills its status track; opening a card reveals detail; active navigation snaps to a plate marker.
- Reduced-motion mode replaces animation with immediate state changes.

### Critique against generic defaults
- Rejected the current warm cream, terracotta accent and uniform rounded-card kit because it reads as a generic AI fitness dashboard.
- Rejected near-black plus acid green and broadsheet hairline styling as unrelated defaults.
- Kept rounded surfaces only where they improve thumb interaction; data rows use squared tracks and rails so structure encodes state.
- Avoided decorative barbell illustrations. The plate colors and loading rail do functional work on each screen.

### Implemented design system
- Bundled Noto Sans SC and three Barlow Condensed weights with OFL licenses.
- Added `LoadTrack`, `LoadPill`, `PlateDot`, `SleeveSurface`, `LoadedRow` and `AppPageHeader`.
- Added adaptive page padding capped at 760 px on desktop.
- Primary pages now use colored sleeve rails, dark load-sheet anchors and plate-coded completion/rest/error states.
- Plan setup uses the load track as its step indicator; the new navigation bar uses the same segmented language for the active section.

## 2026-11-07 Rebrand brief

### Supplied icon
- The source is a square app icon with a black rounded-square field.
- The lower-left contains three diagonal plate bars in white, blue and red.
- A white upward arrow rises through the center, with a sharp white performance line on the right.
- The icon already carries the Load Sheet brand language, so it can be used without visual redrawing.

### Naming decision
- User-visible product name: `powerbit`.
- Preserve existing application data paths and internal executable identifiers where changing them would risk data or update compatibility.
- Update window title, Android app label, in-app title, installer display name, shortcuts and release artifact names.

### Asset audit
- Supplied image: 992×1058 RGBA PNG with an opaque white background outside the rounded black artwork.
- Android currently uses legacy `48/72/96/144/192` launcher PNGs and has no adaptive-icon resources.
- Windows uses a single `windows/runner/resources/app_icon.ico`.
- Visible brand references exist in Flutter title, home header, Android label, Windows window title/version resource, installer name and release documentation.

## 2026-11-07 AI clarification and UI refinement

### Confirmed behavior
- Clarification asks one question at a time and displays the position within the current batch.
- A batch contains at most 10 AI questions. Rejecting a summary may start a new batch of up to 10 more questions.
- Users can revisit and change answers across the current and previous batches.
- Every question supports an optional free-text supplement. Question types include yes/no, single choice and multiple choice.
- Summary confirmation does not count toward the 10-question batch.
- No generation occurs until the user confirms the AI summary.
- Template import and plan revision both auto-save clarification progress locally.

### Plan revision behavior
- Only pending plans awaiting confirmation can be revised.
- Preserve the 10-week schedule, three training days per week, original dates and all 30 sessions by default.
- Ask before any schedule change. Change only what the user explicitly requested.
- Return validated patch operations, merge them into the original plan, then show a summary and before/after set details.
- Retry malformed structured output once. If it fails again, preserve the original plan and show an actionable error.
- Output budgets: analysis 8192 tokens, template parsing 16384, plan generation/revision 32768.

### Import behavior
- Entry points are “从图片导入” and “从文件导入”.
- Supported formats: JPEG, PNG, GIF, WebP, PDF, TXT, CSV, XLSX and DOCX.
- Mixed image/document selection is allowed, up to five files total and 20MB per file.
- Images are sent to `deepseek-flash`, which DeepSeek's official documentation confirms supports JPEG, PNG, GIF and WebP.
- Documents prefer local text extraction. Empty or scanned PDFs are not saved as empty templates; the original file remains so the user can retry.

### UI behavior
- Remove the white inner boxes around kg, reps and RPE while retaining editable values.
- Keep the action-note frame.
- Align the numeric columns to shared baselines.
- Completed set rows use a green row-level emphasis.
- Plan-day picker uses a roomier fixed header and an independently scrolling list.

## 2026-11-07 Follow-up fixes

### Crash
- Device: OnePlus 13 on Android 15.
- Tapping “从图片导入” terminates the app immediately, before an error dialog can appear.
- Current native flow starts `MediaStore.ACTION_PICK_IMAGES` with document-picker-only options and does not catch launch failures.
- Required repair: photo-picker-first launch, compatible extras, explicit exception handling, and fallback to `ACTION_OPEN_DOCUMENT`.

### Summary review
- The existing single long paragraph is difficult to scan and the dialog actions are misaligned.
- The “不正确” action should be removed.
- Required sections: understood goal, requested changes, preserved items, risks/notes.
- Bottom actions: “稍后继续” and “返回修改答案” as secondary actions; “确认理解” as the fixed primary action.

### Plan diff
- Show only changed sessions and exercises.
- Use paired before/after cards with labels and set values aligned.
- Highlight changed values and keep unchanged content out of the way.
- Use fixed summary and action areas rather than one oversized modal.

### Alignment
- All metric labels must share one horizontal baseline.
- kg, reps and RPE values must share one value baseline.
- The set number and completion control remain fixed at the row edges.

### Final implementation and release verification
- Custom-template detail pages expose the name, description, AI-parsed structure, original text and local images.
- A confirmed plan edit is persisted as a background result; the pending plan is only replaced after the user reviews the before/after page and applies it.
- Before/after review lists only changed actions and groups them into independently collapsible week cards.
- The test viewport initially placed the first week header beneath the fixed action bar; tests now scroll the header into view before toggling it.
- Full regression suite: 85 passing tests.
- Android APK: version 1.2.2, versionCode 16, `powerbit`, APK Signature Scheme v2, bundled SQLite for ARMv7, ARM64 and x86_64.
- Windows runtime and installer: 1.2.2+16; silent upgrade completed and the existing local database remained present.

## 2026-11-07 Alignment, expansion, background AI and journal actions

- Metric alignment uses a single repeated cell structure: equal-width containers, centered 23px label tracks, and centered 34px value tracks. Actual rendered screenshots were generated at a 390×844 logical viewport for active and completed rows.
- All plan week groups now receive their expansion state from the page. The first week is no longer treated as expanded by default in preview, confirmation or diff views.
- Diff sessions are built from the union of the original and revised plans. Metadata changes remain visible, but an exercise appears only when its set count, weight, reps or RPE changes. Notes-only changes do not create a visible action comparison.
- Every week card remains present. An unchanged week shows “本周计划无改变” only after the user opens that card.
- Plan generation, template analysis/summary and final plan revision use one shared activity provider. Only one may run at a time; a second attempt uses the exact message “现在ai有一份尚未完成的任务”.
- Background results live in Riverpod providers outside the page route, so navigating away does not cancel them while the app remains open.
- Journal details expose edit and copy-to-date actions for both completed workouts and planned sessions.
- Copying preserves movement values while resetting all sets to pending and removing notes, feelings, completion and skipped states.
- Target-day conflicts offer overwrite, add another workout, or cancel. Overwrite with multiple sessions opens a specific-session selector.

## 2026-11-07 Home one-screen, journal actions and statistics repair

### Verified root causes

- The local database held two workouts on 2026-11-07: one completed session with only 1 of 12 sets ticked, and one copied bench session still `inProgress`. `TrainingStats` accepted only ticked sets of completed workouts, so squat produced a single point and bench produced none.
- `_ChartCard` used `minX: 0` and `maxX: points.length - 1`, which collapses to a zero-width axis for a single point, so the only dot was pinned to the left edge.
- `WorkoutRepository.findSync` only looked up `workout_<sessionId>`; copied workouts use `copied_workout_<uuid>` ids, so `startOrResume` created a duplicate instead of resuming.
- `HomePage` used `plan.sessionOn(today)`, which returns the first session of the day only, hiding every additional session.
- The set row mixed a `TextFormField` for kg/reps with a `DropdownButton` for RPE and an absolutely positioned RPE arrow inside the value slot, so the three values could not share a baseline.

### Confirmed decisions

- The workout header exposes `完成` instead of `返回`; finishing always asks `完成训练？` first and then runs the existing feeling/supplement review.
- Statistics count sets that are either ticked complete or still pending with a recorded weight or reps. Skipped and empty sets never count, and only completed workouts enter the statistics.
- Journal volume uses the same rule so the day summary and the charts always agree.
- Deleting a training removes only the workout record; the plan day stays and can be started again.
- A date without records opens an empty state whose `添加训练` creates a blank workout that is not linked to a plan session.
- The home page shows the dark hero card only when the day has exactly one training; multi-training days use compact rows so the page still fits one screen.

## 2026-11-07 Workout exit, navigation contrast and calendar density

### Verified root cause of the blank screen

- `_minimize()` called `context.go('/')` directly. The workout page opened from `JournalDetailPage._addTraining` was pushed with `Navigator.push`, not through go_router, so `go('/')` rebuilt the shell with an empty stack and the screen went black. The fix pops the navigator stack to its first route first and only then lets go_router bring the shell to `/`.
- The same double-navigation hazard existed in `_addTraining`: after the pushed workout page was removed, its continuation popped the day page again. The continuation now checks `context.mounted` and `ModalRoute.isCurrent` before popping.

### Confirmed decisions

- The workout header button is `返回` again for every entry point: it saves the workout and returns to the previous page (home when there is none). Finishing lives in `设置 → 结束训练` and still asks `完成训练？` with the count of unfinished sets before the feeling/supplement review.
- All four bottom actions (`最小化`, `加动作`, `写心得`, `设置`) stay; the user explicitly rejected removing them.
- The selected bottom navigation label uses plate blue in both themes instead of white so it stays readable on the light page background.
- The plan page keeps a single status line rendered as a plain heading with the same size, weight and colour as `计划库`; the rail and the large title are gone.
- The journal calendar row extent dropped from 94 to 76 with tighter internal spacing; the date, volume badge and part chips keep their font sizes so they stay legible and do not overlap.

## 2026-11-08 In-app keypad, day-aware status and draggable rest timer

### Why the phone keyboard had to go

- Every numeric input was a `TextField` with `TextInputType.number`, so entering a set covered the set rows with the OS keyboard. The app already had a strong "load sheet" visual language, but no numeric surface of its own; the keypad doubles as the place where warm-up, drop sets and copy actions live.
- The system keyboard is still used on the correction page and in dialogs, where the user edits legacy data and expects the familiar keyboard.

### Day-first status rule

- A workout record only knows `inProgress`/`completed`. Because a user often finishes training without ticking the last box, the display now decides by date first: anything before today reads as completed, anything after today reads as not completed, and only today's record uses the stored tick to distinguish in progress from completed.
- The same helper decides the header button: `完成` only for today with a planned session and not yet completed; every other case shows `返回`, which saves and leaves without changing the completion state.

### Warm-up and drop sets

- A warm-up is a set flag, not a special exercise: it renders with a `热` chip on the left, is excluded from `已完成 X / Y 组`, from volume and from one-rep-max, but still saves its weight and reps.
- A drop set is a child of a working set with its own weight, reps and completion tick. Drop-set volume counts toward the training volume, but the set count only counts the parent working set. JSON defaults keep old records loadable.
- `加一组` duplicates the active set together with its drop sets and inserts it directly below, so the copied block stays together. `一键改` copies weight, reps and RPE to the previous or next set.

### Rest timer

- The 70×70 ring is now a draggable bubble; its offset is clamped inside the overview area and kept in page state.
- Tapping it opens a centered overlay with a 214px ring, an app-palette blue progress arc, `-10s`/`+10s` and `完成`; tapping any blank area closes the overlay while the countdown keeps running.

### Units

- Weights are always stored in kilograms. `WeightUnit` converts on display and on typed input; a typed value is rounded to 0.5 of the chosen unit before conversion so the stored kilogram value stays stable.
- The preference lives in the existing `app_settings` key/value store under `weight_unit`, is toggled from the keypad or from `我的 → 训练偏好`, and survives restarts.

## 2026-11-09 Home set blocks, plan progress and the correction editor

- The home card used to spend a progress row on the plan's overall schedule, which told the lifter nothing about the session in front of them. It now draws one block per working set of that day's training: planned sessions show the count, a started workout lights a block per completed set, and rest days show no row at all.
- A day counts as finished for the card once every working set is ticked, even if the workout has not been closed with 完成训练 yet; skipping the remaining sets is enough. The card's button then reads 查看训练记录, while an unfinished workout goes back into the workout page instead of the log detail.
- Plan progress is the ratio of finished trainings to the plan's total sessions rather than the ratio of elapsed dates. A workout record created ahead of its date (the blank-workout flow) must not count, so `isFinishedWorkout` treats only `completed` or a date that is already past as finished.
- Renaming a plan needs a dialog that owns its `TextEditingController`. Disposing the controller in the caller right after `showDialog` returns throws "A TextEditingController was used after being disposed" while the dialog is still animating out, and this reproduces on device, not only in tests.
- The correction page had to become a full editor: the in-app keypad for every kg/次数/RPE value, 加一组 copying the last set, 删除组 down to zero (which removes the exercise), 添加动作 with a fixed common-exercise list plus a custom name, notes behind a pencil, and a grey tick on future days with the notice 训练还没开始哦，不能完成. Ticking a working set starts the same rest countdown the workout page uses; warm-up sets do not.
- Set rows, notes and the correction cells now share `MetricCell` / `MetricValueCell` so the workout page and the correction page cannot drift apart visually.
- An empty workout is not worth a correction page: 编辑 shows 还没有动作，先添加动作吧 and stays on the day page.
