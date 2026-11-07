# Task Plan: AI clarification and training UI refinement

## Goal
Implement resilient AI clarification for template import and pending-plan revision, add image/document import, refine workout set rows and the plan-day picker, and ship the updated powerbit release.

## Next Step
No implementation work remains for this task.

## Current Phase
Phase 18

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

## Decisions Made
| Decision | Rationale |
|----------|-----------|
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

## Errors Encountered
| Error | Resolution |
|-------|------------|
