# ToastKit
开工先读 [任务规格](tasks/spec.md)、[计划](tasks/plan.md)、[任务清单](tasks/todo.md)：保留公开 API、用户未提交改动及发行/依赖变更的专门授权门槛。Apple 包测试须按[全局目录规则](/Users/zy/.codex/development-guidelines/apple-platform.md)先核验本包实际 Xcode DerivedData，优先选择覆盖所需测试的 Xcode 后端；Swift CLI 必须显式使用核验目录作为 scratch，不能裸跑后生成包内 `.build`。


ToastKit is a small SwiftUI feedback presenter for iOS and macOS apps. It supports short status toasts, bottom action snackbars, and expandable notification-style banners in a dedicated presentation window. It also supports blocking modal overlays and interactive dismissal.

## Screenshots
<p align="center">

  <img src="Documentation/Images/loading.png" width="24%">
  <img src="Documentation/Images/success.png" width="24%">
  <img src="Documentation/Images/error.png" width="24%">
  <img src="Documentation/Images/warning.png" width="24%">

</p>

## Requirements

- iOS 16.0+ or macOS 13.0+
- Swift 6.0+
- SwiftUI (UIKit on iOS; AppKit on macOS)
- Xcode with the corresponding iOS or macOS SDK

ToastKit builds with iOS 16 and macOS 13 deployment targets. On newer SDKs it can use the modern glass surface branch when available, while older runtime versions fall back to a colored SwiftUI surface.

## Installation

Add ToastKit with Swift Package Manager:

```swift
dependencies: [
    .package(url: "https://github.com/Horse888/ToastKit.git", from: "1.0.0")
]
```

Then add `ToastKit` to your app target dependencies and import it where you present toasts:

```swift
import ToastKit
```

The semantic placement, action, and expandable-banner APIs documented below are currently available on `main` and will be included in the next tagged release; the `from: "1.0.0"` rule continues to install the latest published tag.

## Basic Usage

Show a built-in toast:

```swift
ToastKit.show(
    ToastInfo(type: .success, msg: "Saved"),
    duration: 3
)
```

Built-in success, warning, error, and loading toasts show a default SF Symbol automatically. On iOS 17/macOS 14 and later, the symbol also uses SwiftUI symbol effects when it appears; older systems show a static symbol. Continuous and spatial symbol effects stop when Reduce Motion is enabled.

Show an error:

```swift
ToastKit.showError("Something went wrong")
```

Hide the current toast manually:

```swift
ToastKit.hide()
```

Use `duration: 0` when the toast should stay visible until you hide it:

```swift
ToastKit.show(
    ToastInfo(type: .loading(.accentColor), msg: "Syncing..."),
    duration: 0
)
```

Positive durations are capped at 24 hours to keep delayed work within a safe range. Negative or non-finite durations fall back to the default three seconds instead of reaching Swift's duration conversion with an invalid value.

## Placement, Lifetime, and Actions

Use the options API for semantic presentation behavior:

```swift
ToastKit.show(
    ToastInfo(type: .success, msg: "Saved"),
    options: ToastPresentationOptions(
        placement: .bottom,
        lifetime: .automatic
    )
)
```

Available lifetimes are `.automatic`, `.seconds(...)`, and `.untilDismissed`. Automatic status toasts use three seconds, action snackbars use eight seconds, and loading feedback remains visible until it is replaced or hidden.

Add one short action for Undo, Retry, or View:

```swift
ToastKit.show(
    ToastInfo(
        type: .success,
        msg: "Item archived",
        action: ToastAction(title: "Undo") {
            restoreItem()
        }
    ),
    options: ToastPresentationOptions(
        placement: .bottom,
        lifetime: .automatic
    )
)
```

The action is a real SwiftUI `Button`. By default, ToastKit starts dismissing the action's own presentation before it invokes the handler, so a replacement shown by the handler receives a new identity and can't be hidden by stale cleanup work. Set `dismissAfterPerforming: false` when the action manages presentation itself.

For longer notification-style content, supply `detail` and enable expandable interaction:

```swift
ToastKit.show(
    ToastInfo(
        type: .warning,
        msg: "Sync needs your attention",
        detail: "Two records could not be uploaded. Review the connection and retry."
    ),
    options: ToastPresentationOptions(
        placement: .top,
        interaction: .expandable
    )
)
```

Pressing pauses the timer. A long press or the visible details control expands and pins the banner; when an automatic timer exists, the user can resume it, and every expanded banner can be closed explicitly. Expand and dismiss are also exposed as accessibility actions.

## Modal and Non-modal Modes

Non-modal mode is the default. The toast floats above your app and taps outside the toast continue to pass through to the underlying UI:

```swift
ToastKit.show(
    ToastInfo(type: .success, msg: "Copied"),
    isModal: false
)
```

Modal mode adds a dimming overlay and blocks interaction with the underlying UI:

```swift
ToastKit.show(
    ToastInfo(type: .warning, msg: "Please wait"),
    duration: 2,
    isModal: true
)
```

Both modes support drag interaction. Drag the toast up or down far enough to dismiss it. While the user is dragging, automatic dismissal pauses; if the drag is cancelled before the threshold, the timer resumes.

## Toast Types

```swift
ToastInfo(type: .success, msg: "Done")
ToastInfo(type: .warning, msg: "Network unstable")
ToastInfo(type: .error, msg: "Save failed")
ToastInfo(type: .loading(.blue), msg: "Uploading")
```

Default symbols:

- `.success`: `checkmark.circle.fill`
- `.warning`: `exclamationmark.triangle.fill`
- `.error`: `xmark.circle.fill`
- `.loading`: `progress.indicator`

Override the SF Symbol for any built-in toast:

```swift
ToastKit.show(
    ToastInfo(
        type: .success,
        msg: "Added to favorites",
        sfSymbolName: "star.fill"
    )
)
```

Pass `nil` explicitly to hide the SF Symbol:

```swift
ToastKit.show(
    ToastInfo(type: .success, msg: "Saved", sfSymbolName: nil)
)
```

## Custom Content

You can present any SwiftUI view:

```swift
ToastKit.show(duration: 4, isModal: false) {
    HStack(spacing: 12) {
        Image(systemName: "icloud.and.arrow.up")
        VStack(alignment: .leading, spacing: 2) {
            Text("Upload complete")
                .font(.headline)
            Text("12 files were backed up")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
    .padding(.horizontal, 18)
    .padding(.vertical, 12)
    .background(.regularMaterial, in: Capsule())
}
```

ToastKit applies the presentation, drag, timer, and modal behavior. Your custom view controls its own layout and visual styling.

## Configuration

Configure the default `CommonToast` style once, usually at app startup:

```swift
ToastKit.configure(
    style: ToastStyle(
        successBackgroundColor: .green.opacity(0.14),
        warningBackgroundColor: .orange.opacity(0.14),
        errorBackgroundColor: .red.opacity(0.14),
        loadingBackgroundColor: .blue.opacity(0.14),
        foregroundColor: .primary,
        font: .system(size: 15, weight: .semibold),
        symbolFont: .system(size: 22, weight: .bold),
        monospacedDigits: true,
        horizontalPadding: 22,
        verticalPadding: 12,
        contentHorizontalPadding: 24,
        maxWidth: 450,
        topPadding: 14,
        bottomPadding: 14,
        cornerRadius: 999,
        shadowRadius: 24,
        shadowY: 5,
        modalOverlayColor: .black.opacity(0.18),
        animationDuration: 0.3,
        hapticFeedbackEnabled: true
    )
)
```

Available style options:

- Background colors for success, warning, error, and loading states
- Border colors for success, warning, error, and loading states
- Text color, text font, SF Symbol font, and monospaced-digit setting (enabled by default)
- Light appearance haptic feedback on iOS (enabled by default)
- Horizontal and vertical content padding
- Maximum toast width and screen-edge padding
- Top and bottom screen-edge padding
- Corner radius, border width, and shadow
- Modal overlay color
- Presentation animation duration

## Behavior Notes

- ToastKit presents from the foreground `UIWindowScene` that owns the current key window on iOS when one is available. On macOS it requires a visible, active app window and attaches a dedicated floating child window to it.
- Showing a new built-in toast of the same kind updates the current toast in place. A different kind can transition inside the current compatible host; incompatible placement, interaction, modal, or timed-versus-persistent semantics create a new presentation. Every accepted update resets the dismissal timer.
- Top toasts enter from above and bottom snackbars enter from below. Dragging toward either edge dismisses; Reduce Motion uses a fade.
- Press, hover, and drag pause automatic dismissal. Expandable banners can be pinned, resumed, or explicitly closed.
- Keyboard focus on an action, details, pin/resume, or close control also pauses automatic dismissal.
- Reduce Motion replaces large entrance, exit, blur, scale, numeric, and continuous loading effects with short fades. Reduce Transparency adds an opaque base behind toast surfaces.
- Built-in message toasts expose combined static-text semantics and request an accessibility announcement. Consecutive loading progress updates are not repeatedly announced.
- `ToastKit.showError` logs only that an error toast was presented; the supplied message body is never written to Unified Logging.
- Callers should still avoid putting passwords, tokens, or other secrets in visible toast text, especially when a screen can be recorded or shared.
- Non-modal mode only captures touches inside the toast hit area; the rest of the overlay window passes touches through.
- Non-modal overlays preserve the current key window and text-input focus. Modal overlays temporarily take focus and restore the previous key window when hidden.
- Drag dismissal reports `.dragUp` or `.dragDown` internally, and programmatic dismissal uses `.programmatic`.

See [the feedback-shape and community research](docs/toast-ux-research.md) for when to choose Toast, Snackbar, Banner, Inline status, Progress HUD, Alert, Sheet, or a system notification, plus the planned queue and multi-window milestones.

## Development

Build the package target for iOS from the command line:

```bash
swift build --sdk /path/to/iPhoneOS.sdk --triple arm64-apple-ios16.0
```

Build and test the macOS package target with standard SwiftPM commands:

```bash
swift build
swift test
```

The iOS target should be built with an iPhoneOS SDK and triple, as shown above.

## Demo App

Open the lightweight example project:

```bash
open Examples/ToastKitDemo/ToastKitDemo.xcodeproj
```

Select the `ToastKitDemo` scheme to run a real app on an iOS Simulator or on macOS. The project references this repository as a local Swift package, so the package source under `Sources/ToastKit` remains directly editable from Xcode while the demo is running.

The demo interface and its SwiftUI previews live entirely inside the example Xcode project. They are not package products and are not compiled or linked when an app depends on ToastKit.

To record a GIF:

```bash
xcrun simctl io booted recordVideo /tmp/toastkit-demo.mov
```

Launch the demo while recording, stop recording with `Control-C`, then convert it:

```bash
ffmpeg -y -i /tmp/toastkit-demo.mov \
  -vf 'fps=12,scale=320:-1:flags=lanczos,split[s0][s1];[s0]palettegen=max_colors=96[p];[s1][p]paletteuse=dither=bayer:bayer_scale=5' \
  Documentation/Images/toastkit-demo.gif
```

## License

ToastKit is available under the MIT license. See `LICENSE` for details.
