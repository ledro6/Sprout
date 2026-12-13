// Only compiled in the disposable simulator checkout of apple-screens.yml.
import SwiftUI
import UIKit

struct ScreenFixture: View {
    private let award = ProcessInfo.processInfo.arguments.contains("-sproutLandscapeAward")
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        Group {
            if award {
                Celebration(rank: Rank(.drops, 3), done: {})
                    .dynamicTypeSize(.accessibility3)
            } else {
                RootView()
            }
        }
        .background {
            GeometryReader { proxy in
                Color.clear
                    .onAppear { record(proxy.size) }
                    .onChange(of: proxy.size) { _, value in record(value) }
            }
        }
        .task {
            guard award else { return }
            try? await Task.sleep(for: .milliseconds(500))
            let scene = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }.first
            scene?.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeLeft))
        }
    }

    private func record(_ size: CGSize) {
        let locale = Bundle.main.preferredLocalizations.first ?? "?"
        let category = award ? DynamicTypeSize.accessibility3 : textSize
        let line = "\(Int(size.width))x\(Int(size.height)) \(locale) \(category)"
        try? line.write(to: URL.documentsDirectory.appendingPathComponent("size.txt"),
                        atomically: true, encoding: .utf8)
    }
}
