// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import SwiftUI

private struct LocalizedContent<Content: View>: View {
    let preferences: AppPreferences
    let content: Content

    var body: some View {
        let language = preferences.language
        content
            .environment(\.noonLanguage, language)
            .environment(\.locale, Locale(identifier: language.rawValue))
    }
}

@MainActor
final class HostingContainer<Content: View>: NSView {
    private let hostingView: NSHostingView<LocalizedContent<Content>>

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    init(rootView: Content, preferences: AppPreferences) {
        self.hostingView = NSHostingView(rootView: LocalizedContent(preferences: preferences, content: rootView))
        super.init(frame: .zero)

        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        hostingView.sizingOptions = []
        hostingView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(hostingView)

        NSLayoutConstraint.activate([
            hostingView.topAnchor.constraint(equalTo: topAnchor),
            hostingView.bottomAnchor.constraint(equalTo: bottomAnchor),
            hostingView.leadingAnchor.constraint(equalTo: leadingAnchor),
            hostingView.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
    }
}
