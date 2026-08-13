//
//  ToastModels.swift
//  ToastKit
//

import Foundation
import SwiftUI

public enum ToastPlacement: Sendable, Hashable {
    case top
    case bottom
}

public enum ToastLifetime: Sendable, Equatable {
    case automatic
    case seconds(TimeInterval)
    case untilDismissed
}

public enum ToastInteraction: Sendable, Equatable {
    case standard
    case expandable
}

public struct ToastPresentationOptions: Sendable, Equatable {
    public var placement: ToastPlacement
    public var lifetime: ToastLifetime
    public var interaction: ToastInteraction
    public var isModal: Bool

    public init(
        placement: ToastPlacement = .top,
        lifetime: ToastLifetime = .automatic,
        interaction: ToastInteraction = .standard,
        isModal: Bool = false
    ) {
        self.placement = placement
        self.lifetime = lifetime
        self.interaction = interaction
        self.isModal = isModal
    }
}

public struct ToastAction: Sendable {
    public let id: UUID
    public var title: String
    public var dismissAfterPerforming: Bool
    private let handler: @MainActor @Sendable () -> Void

    public init(
        title: String,
        dismissAfterPerforming: Bool = true,
        handler: @escaping @MainActor @Sendable () -> Void
    ) {
        id = UUID()
        self.title = title
        self.dismissAfterPerforming = dismissAfterPerforming
        self.handler = handler
    }

    var resolvedTitle: String? {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? nil : title
    }

    @MainActor
    func perform() {
        handler()
    }
}

public struct ToastInfo: Sendable {
    public var type = ToastType.success
    public var msg: String?
    public var sfSymbolName: String?
    public var detail: String?
    public var action: ToastAction?

    public init(
        type: ToastType = .success,
        msg: String? = nil,
        detail: String? = nil,
        action: ToastAction? = nil
    ) {
        self.type = type
        self.msg = msg
        sfSymbolName = type.defaultSFSymbolName
        self.detail = detail
        self.action = action
    }

    public init(
        type: ToastType = .success,
        msg: String? = nil,
        sfSymbolName: String?,
        detail: String? = nil,
        action: ToastAction? = nil
    ) {
        self.type = type
        self.msg = msg
        self.sfSymbolName = sfSymbolName
        self.detail = detail
        self.action = action
    }

    var resolvedSFSymbolName: String? {
        guard let sfSymbolName, !sfSymbolName.isEmpty else {
            return nil
        }

        return sfSymbolName
    }

    var accessibilityAnnouncement: String? {
        guard let msg else {
            return nil
        }

        let announcement = msg.trimmingCharacters(in: .whitespacesAndNewlines)
        return announcement.isEmpty ? nil : announcement
    }
}

public enum ToastType: Sendable {
    case success
    case warning
    case error
    case loading(Color)

    var defaultSFSymbolName: String? {
        switch self {
        case .success:
            return "checkmark.circle.fill"
        case .warning:
            return "exclamationmark.triangle.fill"
        case .error:
            return "xmark.circle.fill"
        case .loading:
            return "progress.indicator"
        }
    }
}

extension ToastType {
    var isLoading: Bool {
        if case .loading = self {
            return true
        }

        return false
    }

    func isSameKind(as other: ToastType) -> Bool {
        switch (self, other) {
        case (.success, .success), (.warning, .warning), (.error, .error), (.loading, .loading):
            true
        default:
            false
        }
    }
}

func shouldAnimateNumericText(from previousToastInfo: ToastInfo, to toastInfo: ToastInfo) -> Bool {
    guard previousToastInfo.type.isSameKind(as: toastInfo.type),
          let previousValue = previousToastInfo.msg.flatMap({ toastNumericValue(in: $0) }),
          let value = toastInfo.msg.flatMap({ toastNumericValue(in: $0) })
    else {
        return false
    }

    return previousValue != value
}

func shouldAnnounceToastUpdate(from previousToastInfo: ToastInfo, to toastInfo: ToastInfo) -> Bool {
    guard previousToastInfo.msg != toastInfo.msg,
          toastInfo.accessibilityAnnouncement != nil
    else {
        return false
    }

    return !(previousToastInfo.type.isLoading && toastInfo.type.isLoading)
}

func toastNumericValue(in message: String) -> Double? {
    for token in message.split(whereSeparator: { !"0123456789.-".contains($0) }) {
        let candidate = String(token)

        guard candidate != "-", candidate != ".", candidate != "-." else {
            continue
        }

        if let value = Double(candidate) {
            return value
        }
    }

    return nil
}

@MainActor
final class ToastInfoStore: ObservableObject {
    @Published var toastInfo: ToastInfo
    @Published private(set) var outgoingToastInfo: ToastInfo?
    @Published private(set) var transitionID = 0
    @Published private(set) var animatesNumericText = false
    @Published private(set) var isIncomingToastTransitioning = false
    @Published private(set) var expansionState = ToastExpansionState()

    init(toastInfo: ToastInfo) {
        self.toastInfo = toastInfo
    }

    func update(to toastInfo: ToastInfo) {
        animatesNumericText = shouldAnimateNumericText(from: self.toastInfo, to: toastInfo)
        self.toastInfo = toastInfo
    }

    func transition(to toastInfo: ToastInfo) {
        animatesNumericText = false
        outgoingToastInfo = self.toastInfo
        isIncomingToastTransitioning = true
        self.toastInfo = toastInfo
        transitionID &+= 1
    }

    func finishIncomingToastTransition(for transitionID: Int) {
        guard self.transitionID == transitionID else {
            return
        }

        isIncomingToastTransitioning = false
    }

    func clearOutgoingToast(for transitionID: Int) {
        guard self.transitionID == transitionID else {
            return
        }

        outgoingToastInfo = nil
    }

    func expandAndPin() {
        expansionState.expandAndPin()
    }

    func resumeAutomaticDismissal() {
        expansionState.resumeAutomaticDismissal()
    }
}

enum ToastPresentation {
    case toastInfo(options: ToastPresentationOptions)
    case custom(options: ToastPresentationOptions)

    var options: ToastPresentationOptions {
        switch self {
        case let .toastInfo(options), let .custom(options):
            return options
        }
    }

    var isModal: Bool {
        options.isModal
    }

    var isToastInfo: Bool {
        if case .toastInfo = self {
            return true
        }

        return false
    }
}

public struct ToastStyle: Sendable {
    public var successBackgroundColor: Color
    public var warningBackgroundColor: Color
    public var errorBackgroundColor: Color
    public var loadingBackgroundColor: Color

    public var successBorderColor: Color
    public var warningBorderColor: Color
    public var errorBorderColor: Color
    public var loadingBorderColor: Color

    public var foregroundColor: Color
    public var font: Font
    public var symbolFont: Font
    public var monospacedDigits: Bool
    public var horizontalPadding: CGFloat
    public var verticalPadding: CGFloat
    public var contentHorizontalPadding: CGFloat
    public var maxWidth: CGFloat
    public var topPadding: CGFloat
    public var bottomPadding: CGFloat
    public var cornerRadius: CGFloat
    public var borderWidth: CGFloat
    public var shadowColor: Color
    public var shadowRadius: CGFloat
    public var shadowX: CGFloat
    public var shadowY: CGFloat
    public var modalOverlayColor: Color
    public var animationDuration: Double
    public var hapticFeedbackEnabled: Bool

    public init(
        successBackgroundColor: Color = .green.opacity(0.12),
        warningBackgroundColor: Color = .orange.opacity(0.12),
        errorBackgroundColor: Color = .red.opacity(0.12),
        loadingBackgroundColor: Color = .blue.opacity(0.12),
        successBorderColor: Color = .green.opacity(0.6),
        warningBorderColor: Color = .orange.opacity(0.6),
        errorBorderColor: Color = .red.opacity(0.6),
        loadingBorderColor: Color = .blue.opacity(0.6),
        foregroundColor: Color = .primary,
        font: Font = .system(size: 16, weight: .medium),
        symbolFont: Font = .system(size: 22, weight: .semibold),
        monospacedDigits: Bool = true,
        horizontalPadding: CGFloat = 10,
        verticalPadding: CGFloat = 10,
        contentHorizontalPadding: CGFloat = 30,
        maxWidth: CGFloat = 450,
        topPadding: CGFloat = 8,
        bottomPadding: CGFloat = 8,
        cornerRadius: CGFloat = 999,
        borderWidth: CGFloat = 0.5,
        shadowColor: Color = .black.opacity(0.1),
        shadowRadius: CGFloat = 30,
        shadowX: CGFloat = 0,
        shadowY: CGFloat = 5,
        modalOverlayColor: Color = .black.opacity(0.18),
        animationDuration: Double = 0.3,
        hapticFeedbackEnabled: Bool = true
    ) {
        self.successBackgroundColor = successBackgroundColor
        self.warningBackgroundColor = warningBackgroundColor
        self.errorBackgroundColor = errorBackgroundColor
        self.loadingBackgroundColor = loadingBackgroundColor
        self.successBorderColor = successBorderColor
        self.warningBorderColor = warningBorderColor
        self.errorBorderColor = errorBorderColor
        self.loadingBorderColor = loadingBorderColor
        self.foregroundColor = foregroundColor
        self.font = font
        self.symbolFont = symbolFont
        self.monospacedDigits = monospacedDigits
        self.horizontalPadding = horizontalPadding
        self.verticalPadding = verticalPadding
        self.contentHorizontalPadding = contentHorizontalPadding
        self.maxWidth = maxWidth
        self.topPadding = topPadding
        self.bottomPadding = bottomPadding
        self.cornerRadius = cornerRadius
        self.borderWidth = borderWidth
        self.shadowColor = shadowColor
        self.shadowRadius = shadowRadius
        self.shadowX = shadowX
        self.shadowY = shadowY
        self.modalOverlayColor = modalOverlayColor
        self.animationDuration = animationDuration
        self.hapticFeedbackEnabled = hapticFeedbackEnabled
    }

    public static let `default` = ToastStyle()

    func backgroundColor(for type: ToastType) -> Color {
        switch type {
        case .success:
            return successBackgroundColor
        case .warning:
            return warningBackgroundColor
        case .error:
            return errorBackgroundColor
        case .loading:
            return loadingBackgroundColor
        }
    }

    func borderColor(for type: ToastType) -> Color {
        switch type {
        case .success:
            return successBorderColor
        case .warning:
            return warningBorderColor
        case .error:
            return errorBorderColor
        case .loading:
            return loadingBorderColor
        }
    }

    func glassTintColor(for type: ToastType) -> Color {
        borderColor(for: type)
            .opacity(0.3)
    }
}
