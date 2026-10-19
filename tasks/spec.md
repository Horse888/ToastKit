# Spec: ToastKit Reliability and Semantic Feedback
> 测试目录修正：下方历史裸 SwiftPM 命令不得直接照抄。按[全局 Apple 规则](/Users/zy/.codex/development-guidelines/apple-platform.md)核验本包 Xcode 目录，使用覆盖所需测试的 Xcode 后端或显式 Swift scratch；不改变本规格的 API、依赖和发行授权边界。


## Objective

Harden ToastKit's existing iOS and macOS presenter without breaking its public
`show`, `hide`, `ToastInfo`, `ToastStyle`, or `CommonToast` call sites. Milestone
1 focuses on defects that can crash the host app, hide the wrong toast, leak
message content, disrupt keyboard focus, waste work during rapid updates, or
ignore Reduce Motion. Milestone 2 adds a researched semantic feedback layer:
top/bottom placement, one action, explicit lifetime, and expandable/pinnable
notification-style presentation.

## Tech Stack

- Swift 6 package
- SwiftUI with UIKit on iOS 16+ and AppKit on macOS 13+
- Swift Testing for package tests
- No third-party dependencies

## Commands

- Package tests: `swift test`
- macOS build: `swift build --sdk "$(xcrun --sdk macosx --show-sdk-path)" --triple arm64-apple-macosx13.0`
- iOS build: `swift build --sdk "$(xcrun --sdk iphoneos --show-sdk-path)" --triple arm64-apple-ios16.0`
- Demo schemes: `xcodebuild -project Examples/ToastKitDemo/ToastKitDemo.xcodeproj -list`
- Diff validation: `git diff --check`

## Project Structure

- `Sources/ToastKit/ToastKit.swift`: package API and presenter state
- `Sources/ToastKit/ToastModels.swift`: public models and style
- `Sources/ToastKit/ToastPolicies.swift`: pure lifecycle and interaction policies
- `Sources/ToastKit/ToastViews.swift`: host and toast views
- `Sources/ToastKit/ToastWindows.swift`: UIKit/AppKit overlay windows
- `Tests/ToastKitTests/ToastKitTests.swift`: pure policy and behavior regression tests
- `Examples/ToastKitDemo/`: real iOS/macOS integration host
- `README.md`: public API and behavior contract
- `tasks/`: specification, implementation plan, and acceptance evidence

## Code Style

Prefer small state policies whose behavior can be tested without constructing
UIKit/AppKit windows. Keep all presentation state on the main actor and make
delayed work conditional on the presentation generation that created it.

```swift
guard lifecycle.finishDismissal(for: presentationID) else {
    return
}
```

## Testing Strategy

- Write failing pure-policy tests first for duration normalization, presentation
  identity, timer pause/resume, and symbol resolution.
- Keep existing model and transition tests green.
- Compile both minimum deployment targets.
- Build both real Demo schemes and use the Demo for platform window validation.
- Treat physical-device haptics, VoiceOver focus, and multi-window acceptance as
  manual checks; builds do not count as those results.
- Add pure contract tests before implementing placement, lifetime, action, and
  expansion behavior.

## Boundaries

- Always: preserve public call-site compatibility, main-actor UI access, existing
  dirty macOS work, and path-scoped Git staging.
- Ask first: new dependencies, breaking API changes, per-scene presenter redesign,
  App Extension target split, or release/version changes.
- Never: log toast message bodies publicly, accept non-finite sleep durations,
  present a modal macOS overlay without an app-owned parent window, or commit
  secrets/build output.

## Success Criteria

- A stale dismissal cannot hide a newer presentation.
- Non-finite, negative, and excessively large durations cannot crash or retain a
  toast indefinitely by accident.
- Explicit `sfSymbolName: nil` hides the symbol as documented.
- `showError` does not write the supplied message body to Unified Logging.
- Non-modal overlay windows do not take keyboard focus; modal windows restore it.
- macOS refuses presentation without a visible app-owned parent and stops
  observing a hidden/closed parent.
- Rapid type transitions keep at most one cleanup task alive.
- hit testing performs no per-event frame-array expansion.
- Reduce Motion removes large entrance/exit, blur, scale, and continuous loading
  animations.
- Demo loading work cannot overwrite a later user-selected toast.
- Existing show call sites remain source-compatible.
- New options can present from the top or bottom with matching motion direction.
- A toast can contain one action without a stale action dismissal hiding a newer toast.
- Automatic lifetime is semantic: loading persists and action feedback gets more time.
- Expandable feedback can be pinned by long press or an explicit control, then resumed or closed.
- Package tests and iOS/macOS package and Demo builds pass.

## Deferred Architecture Work

- Per-scene/per-window independent presenters with an explicit presentation target
- A separate extension-safe core target
- Full VoiceOver announcement throttling and modal focus restoration tests
- Bounded rendering policy for untrusted multi-megabyte message content
- Queue/stack delivery, priority, notification history, and anchored placement
