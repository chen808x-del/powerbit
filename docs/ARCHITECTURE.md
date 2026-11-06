# Architecture Baseline

## Platform

- Flutter 3.47 stable / Dart 3.13
- Android API 36 build target
- Windows 10/11 x64
- Shared Dart application and domain code

## Product Architecture

- Presentation: Flutter Material 3 and Riverpod.
- Navigation: go_router with Home, Plan, Journal and Profile sections.
- Persistence: local SQLite database plus attachment and recovery directories.
- AI: provider-neutral HTTPS adapter for an OpenAI-compatible chat endpoint.
- Sync: same-LAN direct link, opened only while both applications are running.
- Backup: versioned local archive containing data and attachments.
- Secrets: platform credential protection; never written to the business database.

The first milestone deliberately avoids native third-party plugins because the
host requires an administrator-only Windows Developer Mode setting for plugin
symlinks. Platform-owned bridges will be added where needed, keeping the build
reproducible without weakening the PRD.

## Domain Boundaries

- Profile and preferences
- Custom template and attachments
- Plan definition, schedule and status
- Workout execution and performed sets
- Session and cycle reviews
- Journal and statistics queries
- AI gateway and prompt/response mapping
- LAN synchronization and conflict resolution
- Backup, restore and recovery points

## Fixed Technical Decisions

- All persisted timestamps are UTC ISO-8601 values.
- All business IDs are UUIDs.
- Weight is stored in kilograms; height is stored in centimeters.
- RPE accepts values from 1.0 to 10.0 in 0.5 steps.
- A plan day becomes locked as soon as it starts or its date has passed.
- Estimated 1RM uses `weight * (1 + effectiveReps / 30)`, where
  `effectiveReps = reps + (10 - RPE)`, clamped to a minimum of 1.
- The RPE adjustment prompt is triggered once per set when the absolute
  difference from the prescribed RPE is at least 1.5. Repeated prompts for the
  same set require a new explicit user action.
- Conflict detection is record-based; the merge screen allows field-level
  selection inside the conflicted record.
