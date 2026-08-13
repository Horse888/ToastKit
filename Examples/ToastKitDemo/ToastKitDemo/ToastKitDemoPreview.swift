import SwiftUI
import ToastKit

public struct ToastKitDemoPreview: View {
    @Environment(\.accessibilityReduceMotion) private var accessibilityReduceMotion
    @State private var isModal = false
    @State private var placement = ToastPlacement.top
    @State private var duration = 2.0
    @State private var didRunShowcase = false
    @State private var loadingTask: Task<Void, Never>?

    public init() {}

    public var body: some View {
        ZStack {
            if #available(iOS 18.0, macOS 15.0, *) {
                TimelineView(.animation(minimumInterval: 1 / 30, paused: accessibilityReduceMotion)) { context in
                    MeshGradient(
                        width: 3,
                        height: 3,
                        points: meshPoints(at: context.date),
                        colors: [
                            .blue,
                            .purple,
                            .cyan,
                            .mint,
                            .indigo,
                            .teal,
                            .orange,
                            .pink,
                            .yellow
                        ]
                    )
                }
                .ignoresSafeArea()
            } else {
                LinearGradient(
                    colors: [
                        Color(red: 0.94, green: 0.98, blue: 1.0),
                        Color(red: 0.98, green: 0.96, blue: 0.91),
                        Color(red: 0.95, green: 0.97, blue: 0.94)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("ToastKit")
                            .font(.system(size: 42, weight: .bold, design: .rounded))
                        Text("Elegant, interactive toast notifications for SwiftUI")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                    }

                    VStack(spacing: 14) {
                        Toggle("Modal overlay", isOn: $isModal)
                            .toggleStyle(.switch)

                        Picker("Placement", selection: $placement) {
                            Text("Top").tag(ToastPlacement.top)
                            Text("Bottom").tag(ToastPlacement.bottom)
                        }
                        .pickerStyle(.segmented)

                        HStack {
                            Text("Duration")
                            Spacer()
                            Text(duration == 0 ? "Manual" : "\(duration.formatted(.number.precision(.fractionLength(0))))s")
                                .foregroundStyle(.secondary)
                        }

                        Slider(value: $duration, in: 0...5, step: 1)
                    }
                    .padding(18)
                    .background(.regularMaterial, in: .rect(cornerRadius: 16, style: .continuous))

                    VStack(spacing: 12) {
                        DemoButton(title: "Success", symbol: "checkmark.circle.fill") {
                            show(.success)
                        }

                        DemoButton(title: "Warning", symbol: "exclamationmark.triangle.fill") {
                            show(.warning)
                        }

                        DemoButton(title: "Error", symbol: "xmark.circle.fill") {
                            show(.error)
                        }

                        DemoButton(title: "Loading", symbol: "progress.indicator") {
                            runLoadingDemo()
                        }

                        DemoButton(title: "Custom", symbol: "sparkles") {
                            showCustomToast()
                        }

                        DemoButton(title: "Undo Snackbar", symbol: "arrow.uturn.backward") {
                            showUndoSnackbar()
                        }

                        DemoButton(title: "Expandable Banner", symbol: "rectangle.expand.vertical") {
                            showExpandableBanner()
                        }
                    }

                    Spacer(minLength: 0)
                }
                .padding(24)
            }
        }
        .onDisappear {
            cancelLoadingDemo()
        }
//        .onAppear {
//            configureToastStyle()
//        }
//        .task {
//            guard !didRunShowcase else { return }
//            didRunShowcase = true
//            await runShowcase()
//        }
    }

    private func meshPoints(at date: Date) -> [SIMD2<Float>] {
        let time = date.timeIntervalSinceReferenceDate
            .truncatingRemainder(dividingBy: 240)

        func value(
            center: Double = 0.5,
            amplitude: Double,
            speed: Double,
            phase: Double
        ) -> Float {
            Float(
                center
                    + sin(time * speed + phase) * amplitude
                    + sin(time * speed * 0.93 + phase * 1.7) * amplitude * 0.32
            )
        }

        let topX = value(amplitude: 0.16, speed: 2, phase: 0.2)
        let leftY = value(amplitude: 0.15, speed: 7, phase: 1.3)
        let centerX = value(amplitude: 0.20, speed: 3, phase: 12.1)
        let centerY = value(amplitude: 0.20, speed: 9, phase: 4.2)
        let rightY = value(amplitude: 0.15, speed: 3, phase: 34)
        let bottomX = value(amplitude: 0.16, speed: 5, phase: 5.1)

        return [
            [0.0, 0.0], [topX, 0.0], [1.0, 0.0],
            [0.0, leftY], [centerX, centerY], [1.0, rightY],
            [0.0, 1.0], [bottomX, 1.0], [1.0, 1.0]
        ]
    }

//    private func configureToastStyle() {
//        ToastKit.configure(
//            style: ToastStyle(
//                font: .system(size: 16, weight: .semibold),
//                symbolFont: .system(size: 24, weight: .bold),
//                horizontalPadding: 22,
//                verticalPadding: 13,
//                contentHorizontalPadding: 24,
//                topPadding: 14,
//                shadowRadius: 24,
//                shadowY: 6
//            )
//        )
//    }

    private func show(_ demoToast: DemoToast) {
        cancelLoadingDemo()
        ToastKit.show(
            demoToast.toastInfo,
            options: ToastPresentationOptions(
                placement: placement,
                lifetime: .seconds(duration),
                isModal: isModal
            )
        )
    }

    private func showUndoSnackbar() {
        cancelLoadingDemo()
        ToastKit.show(
            ToastInfo(
                type: .success,
                msg: "Item archived",
                action: ToastAction(title: "Undo") {
                    ToastKit.show(
                        ToastInfo(type: .success, msg: "Archive undone"),
                        options: ToastPresentationOptions(placement: .bottom)
                    )
                }
            ),
            options: ToastPresentationOptions(
                placement: .bottom,
                lifetime: .automatic,
                isModal: isModal
            )
        )
    }

    private func showExpandableBanner() {
        cancelLoadingDemo()
        ToastKit.show(
            ToastInfo(
                type: .warning,
                msg: "Sync needs your attention",
                detail: "Two records could not be uploaded. Long-press or use the details button to keep this banner on screen while you review the full message.",
                action: ToastAction(title: "Retry", dismissAfterPerforming: false) {
                    ToastKit.show(
                        ToastInfo(type: .loading(.blue), msg: "Retrying sync…"),
                        options: ToastPresentationOptions(placement: .bottom)
                    )
                }
            ),
            options: ToastPresentationOptions(
                placement: placement,
                lifetime: .automatic,
                interaction: .expandable,
                isModal: isModal
            )
        )
    }

    private func runLoadingDemo() {
        loadingTask?.cancel()
        loadingTask = Task {
            for progress in loadingProgressSteps {
                guard !Task.isCancelled else { return }

                await MainActor.run {
                    ToastKit.show(
                        ToastInfo(type: .loading(.blue), msg: loadingMessage(for: progress)),
                        options: ToastPresentationOptions(
                            placement: placement,
                            lifetime: .untilDismissed,
                            isModal: isModal
                        )
                    )
                }

                do {
                    try await Task.sleep(for: .milliseconds(loadingDelay(for: progress)))
                } catch {
                    return
                }
            }

            guard !Task.isCancelled else { return }

            await MainActor.run {
                ToastKit.show(
                    ToastInfo(type: .success, msg: "Everything is in sync."),
                    options: ToastPresentationOptions(
                        placement: placement,
                        lifetime: .seconds(duration),
                        isModal: isModal
                    )
                )
                loadingTask = nil
            }
        }
    }

    private var loadingProgressSteps: [Int] {
        [0, 7, 15, 26, 39, 52, 67, 81, 92, 97, 100]
    }

    private func loadingMessage(for progress: Int) -> String {
        let phase: String

        switch progress {
        case ..<15:
            phase = "Preparing upload"
        case ..<52:
            phase = "Uploading assets"
        case ..<92:
            phase = "Syncing records"
        default:
            phase = "Finalizing"
        }

        return "\(phase) \(progress)%"
    }

    private func loadingDelay(for progress: Int) -> Int {
        switch progress {
        case ..<15:
            return 500
        case ..<52:
            return 420
        case ..<92:
            return 380
        default:
            return 480
        }
    }

    private func showCustomToast() {
        cancelLoadingDemo()
        ToastKit.show(
            options: ToastPresentationOptions(
                placement: placement,
                lifetime: .seconds(duration),
                isModal: isModal
            )
        ) {
            HStack(spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.purple)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Designed for your app")
                        .font(.headline)
                    Text("Compose any SwiftUI view to create a toast that feels right at home in your interface.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(nil)
                        .fixedSize(horizontal: false, vertical: true)
                        .layoutPriority(1)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(.regularMaterial, in: Capsule())
            .padding(.horizontal, 24)
        }
    }

    private func cancelLoadingDemo() {
        loadingTask?.cancel()
        loadingTask = nil
    }

    private func runShowcase() async {
        try? await Task.sleep(for: .milliseconds(650))
        ToastKit.show(DemoToast.success.toastInfo, duration: 1.35, isModal: false)

        try? await Task.sleep(for: .milliseconds(1550))
        ToastKit.show(DemoToast.warning.toastInfo, duration: 1.35, isModal: false)

        try? await Task.sleep(for: .milliseconds(1550))
        showCustomToast()

        try? await Task.sleep(for: .milliseconds(1550))
        ToastKit.show(DemoToast.error.toastInfo, duration: 1.45, isModal: true)

        try? await Task.sleep(for: .milliseconds(1700))
        for progress in loadingProgressSteps {
            ToastKit.show(
                ToastInfo(type: .loading(.blue), msg: loadingMessage(for: progress)),
                duration: 0,
                isModal: false
            )
            try? await Task.sleep(for: .milliseconds(loadingDelay(for: progress)))
        }

        ToastKit.show(ToastInfo(type: .success, msg: "Everything is in sync."), duration: 1.1, isModal: false)
    }
}

private enum DemoToast {
    case success
    case warning
    case error

    var toastInfo: ToastInfo {
        switch self {
        case .success:
            ToastInfo(type: .success, msg: "Your changes have been saved. Everything is up to date, so you can continue with confidence.")
        case .warning:
            ToastInfo(type: .warning, msg: "Your connection appears unstable. Some updates may take a little longer.")
        case .error:
            ToastInfo(type: .error, msg: "We couldn’t save your changes. Please check your connection and try again.")
        }
    }
}

private struct DemoButton: View {
    let title: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Image(systemName: symbol)
                    .frame(width: 24)
                Text(title)
                    .fontWeight(.semibold)
                Spacer()
            }
            .padding(.horizontal, 16)
            .frame(height: 50)
        }
        .buttonStyle(.borderedProminent)
    }
}

#Preview("ToastKit Demo") {
    ToastKitDemoPreview()
}
