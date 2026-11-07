# Task Plan: Improve unstarted training-plan detail

## Goal
Make an unstarted plan day in the journal show each exercise as a card with one clear row per planned set, including weight, reps and RPE.

## Next Step
No further implementation work remains for this task.

## Current Phase
Phase 5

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

## Decisions Made
| Decision | Rationale |
|----------|-----------|
| Reuse the completed-workout card language | Keeps planned and performed data easy to compare while preserving the app's warm palette. |
| Use a neutral dash for each planned row | Planned sets are neither completed nor skipped. |
| Keep action notes in the exercise card | The AI's technical cues remain attached to the relevant movement. |

## Errors Encountered
| Error | Resolution |
|-------|------------|
