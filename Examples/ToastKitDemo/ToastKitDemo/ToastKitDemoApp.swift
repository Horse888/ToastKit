import SwiftUI
import ToastKitDemoPreview

@main
struct ToastKitDemoApp: App {
    var body: some Scene {
        WindowGroup {
            ToastKitDemoPreview()
                #if os(macOS)
                    .frame(minWidth: 480, minHeight: 680)
                #endif
        }
    }
}
