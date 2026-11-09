# Task Plan: Home set blocks, plan progress, renaming and a full correction editor

## Goal
Show the real working sets on the home card, report plan progress as a finishing ratio, let plan names and action notes be edited behind a pencil, and give the correction page the in-app keypad, set and exercise editing, and a rest countdown.

## Next Step
Wait for the user's smoke test of 1.2.8 before committing or releasing further changes.

## Current Phase
Phase 36

## Phases

### Phase 1: Requirements & Discovery
- [x] Compare the current and requested screenshots
- [x] Define the per-set presentation and empty-workout behavior
- [x] Document in findings.md
- **Status:** complete

### Phase 2: Planning & Structure
- [x] Locate the unstarted-plan detail view
- [x] Choose a reusable planned-set row structure
- **Status:** complete

### Phase 3: Implementation
- [x] Replace compressed set text with exercise cards and per-set rows
- [x] Preserve action notes and the existing app palette
- [x] Add regression coverage for planned-set rendering
- **Status:** complete

### Phase 4: Testing & Verification
- [x] Run formatting and targeted tests
- [x] Run static analysis and the full automated test suite
- [x] Build and verify current Android and Windows artifacts
- **Status:** complete

### Phase 5: Delivery
- [x] Review the final UI implementation and generated artifacts
- [x] Record release paths and verification results
- [x] Deliver to user
- **Status:** complete

### Phase 6: Product & Visual Direction
- [x] Define target users, core tasks and content characteristics
- [x] Choose a subject-specific color, type, layout and motion system
- [x] Critique the direction against generic AI-design defaults
- **Status:** complete

### Phase 7: Design Foundation
- [x] Add bundled fonts and design tokens
- [x] Build reusable plate-rail and load-status components
- [x] Apply the new global theme, navigation and motion rules
- **Status:** complete

### Phase 8: Primary Experience Redesign
- [x] Redesign home around the current training decision
- [x] Redesign plan and journal surfaces around dense training data
- [x] Redesign profile and workout execution surfaces
- **Status:** complete

### Phase 9: Secondary Flow Consistency
- [x] Align setup, preview, AI, template, sync and backup screens
- [x] Verify desktop and mobile responsive behavior
- [x] Preserve all actions, labels and data access
- **Status:** complete

### Phase 10: Verification & Release
- [x] Update and run widget tests for the redesigned navigation and core screens
- [x] Run final static analysis and the full test suite
- [x] Build, verify and package Android and Windows releases
- **Status:** complete

### Phase 11: Brand Asset & Name Audit
- [x] Identify Android and Windows icon assets
- [x] Find all user-visible application-name references
- [x] Decide how to preserve existing user data and installation identity
- **Status:** complete

### Phase 12: Icon Generation & Branding
- [x] Generate platform-specific launcher and executable icons
- [x] Rename visible app, window, installer and package labels to powerbit
- [x] Update tests and release documentation
- **Status:** complete

### Phase 13: Verification & Packaging
- [x] Verify icon dimensions and platform packaging
- [x] Run full tests and static analysis
- [x] Build, install-check and package Android and Windows releases
- **Status:** complete

### Phase 14: AI Clarification Foundation
- [x] Define question, answer, batch and summary models
- [x] Persist template and plan-edit clarification drafts locally
- [x] Add structured JSON, retry and token-budget handling
- **Status:** complete

### Phase 15: Image & Document Import
- [x] Add image-picker and multi-file picker entry points
- [x] Extract text from PDF, TXT, CSV, XLSX and DOCX locally
- [x] Preserve partial text and handle empty/scanned PDFs safely
- **Status:** complete

### Phase 16: Clarification Flows
- [x] Add sequential one-question-at-a-time UI with editable answers
- [x] Generate summaries and require explicit confirmation
- [x] Revise pending plans through validated local patches and show diffs
- **Status:** complete

### Phase 17: Workout & Picker UI Refinement
- [x] Remove inner set-value boxes and align the numeric row
- [x] Keep the action-note frame and green completed-row treatment
- [x] Rebuild the plan-day picker header and scrolling structure
- **Status:** complete

### Phase 18: Verification & Release
- [x] Add tests for clarification, extraction, patch validation and UI
- [x] Run static analysis and the complete regression suite
- [x] Build, verify and package Android and Windows releases
- **Status:** complete

### Phase 19: Android Picker Crash Fix
- [x] Add Android 15 photo-picker launch fallback
- [x] Catch picker launch/copy failures without terminating the app
- [x] Verify multi-image selection and file selection
- **Status:** complete

### Phase 20: Structured Summary & Diff Review
- [x] Convert AI summaries into structured confirmation data
- [x] Replace the summary dialog with a full-screen review page
- [x] Replace the diff dialog with fast before/after comparison cards
- **Status:** complete

### Phase 21: Metric Alignment & Regression
- [x] Align the set number, kg, reps and RPE on shared label and value baselines
- [x] Preserve the note card and green completed-row treatment
- [x] Add widget coverage for both review pages and picker-safe behavior
- **Status:** complete

### Phase 22: Verification & Release
- [x] Run formatting, analysis and the full test suite
- [x] Build and verify Android and Windows packages
- [x] Verify installer upgrade and local data preservation
- **Status:** complete

### Phase 23: Visual Metric Alignment
- [x] Rework kg, reps and RPE into visually equal columns
- [x] Verify rendered alignment at phone and desktop widths
- **Status:** complete

### Phase 24: Stable Plan Expansion And Filtered Diffs
- [x] Default all plan weeks to collapsed
- [x] Keep expansion state stable while scrolling
- [x] Show changed exercises only and explicit empty-week feedback
- **Status:** complete

### Phase 25: Unified Background AI Work
- [x] Support background plan generation and template parsing
- [x] Keep plan revisions on the shared background task mechanism
- [x] Allow only one active AI task at a time with the confirmed message
- [x] Add completion, failure and resume notifications
- **Status:** complete

### Phase 26: Journal Action Menu And Copy
- [x] Add edit and copy-to-date actions for completed and planned days
- [x] Remove the duplicate edit-record button
- [x] Support overwrite, add-another and cancel conflict handling
- [x] Preserve copied values while resetting completion and excluding review data
- **Status:** complete

### Phase 27: Verification & Release
- [x] Add regression tests for every confirmed behavior
- [x] Run formatting, analysis and the complete test suite
- [x] Build and verify Android and Windows release artifacts
- **Status:** complete

### Phase 28: Home Single-Screen And Multi-Session Entries
- [x] Remove the product title and keep only the Chinese date and weekday
- [x] Fit the whole home page on a 360×792 phone without scrolling
- [x] List every training of the day, including copied and extra workouts
- [x] Resolve workouts by session id so copied training is not duplicated
- **Status:** complete

### Phase 29: Page Header And Navigation Cleanup
- [x] Remove the plan page title and keep the status subtitle
- [x] Remove the journal page header and move the tabs to the top
- [x] Make the bottom navigation use the page background color
- **Status:** complete

### Phase 30: Journal Delete And Blank-Day Training
- [x] Add `删除本次训练` to the journal day menu with confirmation
- [x] Open every calendar date, including days without records
- [x] Add `添加训练` that creates a blank workout and opens the workout page
- **Status:** complete

### Phase 31: Metric Alignment And Statistics Repair
- [x] Render kg, reps and RPE with one shared metric cell and shared strut
- [x] Replace the RPE dropdown with a half-step picker inside the same cell
- [x] Count recorded sets in statistics and journal volume
- [x] Render single-point statistics as value cards with a counting note
- **Status:** complete

### Phase 32: Verification & Release
- [x] Add regression tests for every confirmed behavior
- [x] Run formatting, analysis and the complete test suite
- [x] Build and verify Android and Windows release artifacts
- **Status:** complete

### Phase 33: Complete Training Entry
- [x] Replace the workout header `返回` button with `完成`
- [x] Ask `完成训练？` before ending and keep the existing review flow
- [x] Cover cancel and confirm paths with widget tests
- **Status:** complete

### Phase 34: Workout Exit, Navigation Contrast And Calendar Density
- [x] Turn the workout header button back into `返回`, saving and returning, and move finishing to `设置 → 结束训练`
- [x] Fix the blank screen when minimizing a rest-day blank workout by popping to the first route instead of rebuilding an empty stack
- [x] Raise the selected bottom navigation label contrast on both themes
- [x] Drop the plan page rail and render its subtitle at the `计划库` heading style
- [x] Compress the journal calendar row height while keeping labels legible
- [x] Add widget and design-system regression tests, including rest-day minimize and return flows
- [x] Run formatting, analysis and the complete test suite
- [x] Build and verify Android, Windows and installer artifacts for 1.2.6
- **Status:** complete

### Phase 35: In-app keypad, day-aware status and rest timer
- [x] Decide the 完成/返回 rule from the training date and completion tick
- [x] Add warm-up and drop-set data with backward-compatible JSON
- [x] Build the in-app keypad and wire it into workout and plan editing
- [x] Make the rest ring draggable with an enlarged overlay in the app palette
- [x] Add a remembered kg/lb preference while storing kilograms
- [x] Apply warm-up and drop-set rules to volume, set counts and one-rep-max
- [x] Add widget, rule and screenshot coverage
- [x] Run formatting, analysis and the complete test suite
- [x] Build and verify Android, Windows and installer artifacts for 1.2.7
- **Status:** complete

### Phase 36: Home set blocks, plan progress, renaming and the correction editor
- [x] Show one block per working set on the home card and light it as sets finish
- [x] Replace the plan segmented track with a progress bar and percentage of finished trainings
- [x] Rename a plan from the pencil next to its name
- [x] Hide action notes behind a pencil on the workout and correction pages
- [x] Rebuild the correction page with the in-app keypad, set/exercise editing and the common-exercise picker
- [x] Start a rest countdown when a working set is ticked on the correction page
- [x] Turn the enlarged rest ring's progress arc yellow
- [x] Add widget, rule and screenshot coverage
- [x] Run formatting, analysis and the complete test suite
- [x] Build and verify Android, Windows and installer artifacts for 1.2.8
- **Status:** complete

## Decisions Made
| Decision | Rationale |
|----------|-----------|
| Home card shows working sets only | Warm-up sets are not part of the session's progress and would make the blocks misleading. |
| Plan progress counts finished trainings | The plan's own denominator is sessions, so progress must read as finished sessions over total sessions. |
| Correction page reuses the workout keypad | One number-entry experience everywhere keeps muscle memory between pages. |
| Rest countdown starts only on working sets | A warm-up tick should not eat into working-set rest. |
| Reuse the completed-workout card language | Keeps planned and performed data easy to compare while preserving the app's warm palette. |
| Use a neutral dash for each planned row | Planned sets are neither completed nor skipped. |
| Keep action notes in the exercise card | The AI's technical cues remain attached to the relevant movement. |
| Replace warm cream/terracotta styling with a plate-coded load-sheet system | The old palette is a generic AI-design tell and does not express the subject deeply. |
| Use plate colors as semantic status colors | Blue, red, yellow and green then carry real powerlifting meaning instead of decorating unrelated UI. |
| Keep the navigation model unchanged | Existing routes, state and tests remain intact while the visual shell is replaced. |
| Keep the internal Windows executable and data directory stable | Existing users retain training data and upgrade behavior; the visible product becomes powerbit. |
| Use the supplied artwork without redrawing it | Preserves the user's chosen brand mark across Android and Windows. |
| Use a shared clarification engine | Template import and plan revision need the same question types, persistence, summaries and retry behavior. |
| Revise plans through validated patches | Avoids truncating a complete 10-week, 30-session JSON document and protects untouched sessions. |
| Preserve all schedule defaults | The pending plan keeps its weeks, dates and session count unless the user confirms a schedule change during clarification. |
| Use native platform pickers | Avoids the Windows Developer Mode requirement introduced by the file_selector plugin. |
| Use full-screen review pages | Long AI summaries and set diffs need scrolling, fixed actions and clear visual comparison on phones. |
| Fall back from Android Photo Picker to the document picker | OEM picker availability and implementation differ even on recent Android versions. |
| Keep the summary as structured AI JSON | Short goal/change/preserve/risk sections are easier to scan than a paragraph inside a dialog. |
| Compare only changed exercises | Removes irrelevant weeks and keeps the decision focused on actual plan differences. |
| Group differences into collapsible week cards | Keeps a 10-week review scannable while preserving full set detail on demand. |
| Keep AI revision running outside the review route | The user can leave the confirmation page without losing generation or blocking the app. |
| Open saved custom templates into a dedicated detail page | Users can inspect the original source and AI interpretation without starting a new import. |
| Keep one dark hero card only for a single today session | Multi-session days need compact rows so the page still fits one screen. |
| Delete a workout without touching its plan session | Plan and performed records stay separate, so the day returns to its planned state. |
| Create blank workouts for journal days without a plan | Users train off-plan; a blank record is the least surprising way to log it. |
| Count recorded pending sets as performed | The user records weights but does not tick every set; statistics and volume must reflect real work. |
| Show single-point statistics as value cards | A one-point line chart is unreadable and fl_chart collapses the axis range. |
| Judge workout status by date before the stored status | A past training is finished whether or not the user ticked the last box; only today's tick distinguishes in progress from completed. |
| Keep the phone keyboard for the correction page | Old records are edited rarely and the system keyboard is familiar there; new training entry uses the in-app keypad. |
| Render drop sets as indented child rows | The parent working set and its drop sets stay one visual unit while each drop remains independently editable. |
| Store all weights in kilograms | Unit switching stays a display concern and keeps sync, backups and statistics consistent. |

## Errors Encountered
| Error | Resolution |
|-------|------------|
| Weekly diff header was below the fixed action bar in the compact test viewport | Scroll the header into view before tapping. |
| Navigation test lacked a Riverpod scope after background-job listening was added | Wrap the test app in `ProviderScope`. |
| Rewriting a Dart file through `Set-Content` broke its UTF-8 Chinese strings | Restore the file from Git and re-apply changes with the edit tool. |
| The exercise card starts collapsed, so `weight-field-0` did not exist | Tap the exercise name to expand it before touching a set field. |
| A two-set exercise with one warm-up shows `已完成 0 / 1 组` | The denominator counts working sets, matching the PRD rule. |
