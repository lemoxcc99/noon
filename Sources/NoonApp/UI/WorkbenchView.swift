// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

struct WorkbenchView: View {
    @Environment(\.noonLanguage) private var localized
    let session: PanelSession

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        VStack(spacing: 0) {
            if let directory = session.directory {
                ToolDirectoryView(directory: directory, session: session)
            } else {
                if session.tools.enabled.count > 1 {
                    ToolPicker(session: session)
                }
                Group {
                    if let current = session.current, let tool = session.tools.tool(current.id) {
                        tool.quickActions { session.onSettings?(.shortcuts) }
                            .id(current.id)
                    } else {
                        Label(localized("Enable tools in Settings."), systemImage: "square.grid.2x2")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(NoonPalette.body)
                            .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                            .accessibilityIdentifier("noon.tools.empty")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
            }
            Rectangle().fill(NoonPalette.hairline.opacity(0.82)).frame(height: 1)
            footer
        }
        .frame(width: WorkbenchPanelController.panelWidth)
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(NoonPalette.ink)
        .background(NoonPalette.panel.opacity(0.88))
        .background(.regularMaterial)
        .clipShape(shape)
        .overlay(shape.strokeBorder(NoonPalette.ink.opacity(0.12), lineWidth: 0.65))
        .onGeometryChange(for: CGFloat.self) { geometry in
            ceil(geometry.size.height)
        } action: { height in
            session.onResize?(height)
        }
        .frame(minHeight: 0, maxHeight: .infinity, alignment: .top)
    }

    private var footer: some View {
        HStack(spacing: 3) {
            HStack(spacing: 5) {
                NoonMarkView(size: 16)
                Text("Noon").font(.system(size: 12.5, weight: .semibold))
            }
            .foregroundStyle(NoonPalette.mute)
            .padding(.leading, 6)
            Spacer()
            Button { session.onSettings?(nil) } label: {
                footerLabel(localized("Settings"), symbol: "gearshape")
            }
            .help(localized("Settings") + " (⌘,)")
            .accessibilityIdentifier("noon.settings")
            Button { session.onQuit?() } label: {
                footerLabel(localized("Quit"), symbol: "power")
            }
            .help(localized("Quit Noon") + " (⌘Q)")
            .accessibilityLabel(localized("Quit Noon"))
            .accessibilityIdentifier("noon.quit")
        }
        .buttonStyle(QuietButtonStyle())
        .padding(.horizontal, 10)
        .frame(height: 42)
    }

    private func footerLabel(_ title: String, symbol: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
            Text(title)
        }
        .font(.system(size: 12, weight: .medium))
        .padding(.horizontal, 8)
        .frame(height: 30)
    }
}
