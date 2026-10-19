# Implementation Plan: ToastKit Hardening and Semantic Feedback
> 下方 `/tmp` 与既往命令只记录当时验证，不是当前目录默认。后续构建/测试按[全局 Apple 规则](/Users/zy/.codex/development-guidelines/apple-platform.md)核验真实 Xcode 目录，当前任务限制优先，历史通过不代表新版验收。


## Overview

Deliver three rollback-friendly slices: first make the presentation state and
inputs deterministic, then harden platform windows and reduce hot-path work, and
finally align accessibility, Demo behavior, and documentation. Milestone 2
follows with a contract-first semantic options API and three independently
testable capabilities: placement, action/lifetime, and expansion/pinning.

## Architecture Decisions

- Use a monotonically increasing presentation ID rather than allowing delayed
  animation tasks to mutate unscoped global state.
- Model duration and pause/resume rules as pure state so boundary cases are tested
  without wall-clock sleeps.
- Preserve the existing reusable macOS `NSHostingView`, but reset SwiftUI identity
  for every logically new presentation.
- Do not add dependencies or redesign the public API in this milestone.
- Keep legacy show overloads and add `ToastPresentationOptions` instead of a set
  of loosely related booleans.
- Treat action feedback as Snackbar semantics and long-form pinned feedback as a
  Notification Banner while reusing the existing window presenter.

## Task List

### Phase 1: Correctness and Input Safety

- [x] Add RED tests for duration, symbol, presentation generation, and timer policies.
- [x] Implement normalized duration and stale-dismissal protection.
- [x] Respect explicit nil symbols and remove public error-message logging.

### Checkpoint: State Safety

- [x] Focused policy tests and all existing tests pass.

### Phase 2: Window and Hot-Path Hardening

- [x] Preserve input focus for non-modal overlays and restore it after modal overlays.
- [x] Reject parentless macOS presentation and clean parent observers.
- [x] Cache expanded hit frames and coalesce transition cleanup work.

### Checkpoint: Platform Builds

- [x] iOS 16 and macOS 13 package builds pass.

### Phase 3: Accessibility and Experience

- [x] Honor Reduce Motion throughout presentation, dismissal, transitions, and symbols.
- [x] Cancel Demo loading work when another action wins.
- [x] Align README behavior and symbol documentation with the implementation.

### Checkpoint: Complete

- [x] Package tests pass.
- [x] Both Demo schemes build.
- [x] Runtime stress check is completed where the local environment allows it.
- [x] Five-axis review and secret/diff checks pass.

### Phase 4: Research and Contract

- [x] Compare Apple/WCAG/Material guidance and representative GitHub libraries/issues.
- [x] Record the component-selection matrix and staged roadmap.
- [x] Add RED tests for placement direction, semantic lifetime, action visibility, and pin state.

### Phase 5: Semantic Feedback API

- [x] Add backward-compatible placement, lifetime, interaction, action, and options types.
- [x] Scope action dismissal and pin/resume behavior to the active presentation ID.
- [x] Render a single real Button and preserve assistive-technology access.

### Phase 6: Notification-style Interaction

- [x] Support top and bottom layout/animation.
- [x] Pause on press, hover, drag, and keyboard focus.
- [x] Expand and pin on long press or explicit control; provide resume and close controls.
- [x] Honor Reduce Motion for every new transition.

### Checkpoint: Semantic Feedback Complete

- [x] Package tests and both minimum-target package builds pass.
- [x] Both Demo schemes build.
- [x] macOS Demo exercises top/bottom, action, pin, resume, close, modal block, and non-modal pass-through paths.
- [ ] iOS Simulator/device interaction matrix is exercised (build passes; current Simulator is shared with another active test run).
- [x] README and Demo expose the new semantic API.
- [x] Independent review has no unresolved required findings.

## Verification Evidence — 2026-08-13

- `swift test --scratch-path /private/tmp/toastkit-final-tests`: 27/27 passed.
- iOS 16 package build: passed with the iPhoneOS 27 SDK and `arm64-apple-ios16.0` triple.
- macOS 13 package build: passed with the macOS 27 SDK and `arm64-apple-macosx13.0` triple.
- iOS Simulator Demo scheme: passed with code signing disabled.
- macOS Demo scheme: passed with code signing disabled.
- macOS runtime: verified top and bottom placement, Undo replacement, explicit expand, pin beyond the original eight-second timeout, resume-to-dismiss, explicit close, modal background blocking, and non-modal background interaction.
- Independent correctness and UX reviews: no unresolved Critical/Required findings after fixes.
- Not claimed: physical long-press feel, VoiceOver modal containment, iOS runtime interaction, haptics, and multi-window acceptance remain manual/future checks.

## Risks and Mitigations

| Risk | Impact | Mitigation |
| --- | --- | --- |
| Reused hosting view preserves old SwiftUI state | High | Apply presentation ID through `View.id` and test lifecycle rules |
| Focus changes differ by platform | High | Separate modal/non-modal code paths and build real Demo targets |
| Accessibility animation branches drift | Medium | Centralize motion choices and verify both environment states |
| Existing uncommitted macOS optimization is overwritten | High | Keep its behavior intact and review the combined diff against `HEAD` |

## Open Questions

- Per-scene presentation and App Extension compatibility remain separate,
  potentially breaking architectural milestones.
