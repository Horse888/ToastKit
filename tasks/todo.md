# ToastKit Hardening Todo

- [x] Task 1: Guard presentation state and duration inputs
  - Acceptance: stale finishes are ignored; dangerous durations are normalized; explicit nil symbols remain hidden.
  - Verify: `swift test`
  - Files: `Sources/ToastKit/ToastKit.swift`, `Sources/ToastKit/ToastModels.swift`, `Sources/ToastKit/ToastPolicies.swift`, `Tests/ToastKitTests/ToastKitTests.swift`

- [x] Task 2: Harden iOS/macOS overlay lifecycle
  - Acceptance: non-modal focus is preserved; modal focus restores; macOS requires a valid parent and removes observers.
  - Verify: iOS 16/macOS 13 package builds and both Demo builds.
  - Files: `Sources/ToastKit/ToastKit.swift`, `Sources/ToastKit/ToastWindows.swift`

- [x] Task 3: Reduce animation and hit-test overhead
  - Acceptance: one transition cleanup task; no hit-test frame-array allocation; Reduce Motion has no large or continuous motion.
  - Verify: package tests, builds, and rapid-switch runtime check.
  - Files: `Sources/ToastKit/ToastKit.swift`, `Sources/ToastKit/ToastPolicies.swift`, `Sources/ToastKit/ToastViews.swift`, `Sources/ToastKit/ToastWindows.swift`

- [x] Task 4: Fix Demo task ownership and public documentation
  - Acceptance: a later user action cannot be overwritten by loading progress; README matches actual symbols and privacy behavior.
  - Verify: both Demo builds and documentation review.
  - Files: `Examples/ToastKitDemo/ToastKitDemo/ToastKitDemoPreview.swift`, `README.md`

- [ ] Task 5: Final review and delivery
  - Acceptance: correctness, readability, architecture, security, and performance review has no unresolved required findings.
  - Verify: full test/build matrix, `git diff --check`, staged secret scan, scoped commit/push only if all required gates pass.

- [x] Task 6: Research Toast alternatives and community demand
  - Acceptance: official guidance, project comparison, issue evidence, component matrix, and staged roadmap are documented.
  - Verify: source links reviewed on 2026-08-13.
  - Files: `docs/toast-ux-research.md`, `tasks/spec.md`, `tasks/plan.md`

- [x] Task 7: Add semantic presentation contracts
  - Acceptance: legacy API remains compatible; placement, lifetime, interaction, action, and options are explicit public types.
  - Verify: contract-first Swift Testing coverage.
  - Files: `Sources/ToastKit/ToastModels.swift`, `Sources/ToastKit/ToastPolicies.swift`, `Tests/ToastKitTests/ToastKitTests.swift`

- [x] Task 8: Implement bottom, action, and expandable/pinnable feedback
  - Acceptance: placement controls layout and motion; one action is accessible; press/hover pauses; expand pins; resume/close work; stale action completion cannot hide new content.
  - Verify: package tests, iOS/macOS builds, and Demo runtime paths.
  - Files: `Sources/ToastKit/ToastKit.swift`, `Sources/ToastKit/ToastViews.swift`, `Sources/ToastKit/ToastWindows.swift`

- [x] Task 9: Demonstrate and document the semantic API
  - Acceptance: Demo exposes placement, action, expandable detail, and persistent lifetime; README defines when to choose each form.
  - Verify: both Demo schemes and documentation review.
  - Files: `Examples/ToastKitDemo/ToastKitDemo/ToastKitDemoPreview.swift`, `README.md`
