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
