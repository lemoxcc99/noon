// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

struct WorkbenchView: View {
    @Environment(\.noonLanguage) private var localized
    let session: PanelSession

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        VStack(spacing: 0) {
            if session.tools.enabled.count > 1 { toolPicker }
            Group {
                if let current = session.current, let tool = session.tools.tool(current.id) {
                    tool.quickActions { session.onSettings?(.shortcuts) }
                        .id(current.id)
                } else {
                    Label(localized("Enable tools in Settings."), systemImage: "square.grid.2x2")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(NoonPalette.body)
                        .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                        .padding(.trailing, 32)
                        .accessibilityIdentifier("noon.tools.empty")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .overlay(alignment: .topTrailing) { closeButton }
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

    private var closeButton: some View {
        Button { session.onClose?() } label: {
            Image(systemName: "xmark")
                .font(.system(size: 10.5, weight: .semibold))
                .frame(width: 26, height: 26)
        }
        .buttonStyle(QuietButtonStyle())
        .help(localized("Close") + " (Esc)")
        .accessibilityLabel(localized("Close"))
        .accessibilityIdentifier("noon.close")
        .padding(.trailing, 10)
        .padding(.top, 21)
    }

    private var toolPicker: some View {
        let entries = session.tools.enabled
        let current = session.current?.id
        return HStack(spacing: 4) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(entries) { entry in
                            let selected = entry.id == current
                            Button { session.select(entry.id) } label: {
                                Image(systemName: entry.symbol)
                                    .font(.system(size: 15, weight: .medium))
                                    .frame(width: 40, height: 30)
                            }
                            .buttonStyle(QuietButtonStyle(active: selected))
                            .help(localized(entry.titleKey))
                            .accessibilityLabel(localized(entry.titleKey))
                            .accessibilityAddTraits(selected ? .isSelected : [])
                            .id(entry.id)
                        }
                    }
                }
                .onChange(of: current, initial: true) { _, id in
                    if let id { proxy.scrollTo(id) }
                }
            }
            if entries.count > 7 {
                Menu {
                    ForEach(entries) { entry in
                        Button { session.select(entry.id) } label: {
                            Label(localized(entry.titleKey), systemImage: entry.id == current ? "checkmark" : entry.symbol)
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle").frame(width: 28, height: 28)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel(localized("All enabled tools"))
                .help(localized("All enabled tools"))
            }
        }
        .frame(height: 32)
        .padding(.horizontal, 12)
        .padding(.top, 10)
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
            Button {
                session.onSettings?(session.current.map { .tool($0.id) } ?? .catalog)
            } label: {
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
