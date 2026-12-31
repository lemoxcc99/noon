// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

struct ToolPicker: View {
    @Environment(\.noonLanguage) private var localized
    let session: PanelSession

    var body: some View {
        let entries = session.tools.enabled
        let favorites = session.tools.favorites
        let pinned = Set(favorites.map(\.id))
        HStack(spacing: 5) {
            ForEach(favorites) { entry in
                let selected = entry.id == session.current?.id
                let running = session.tools.tool(entry.id)?.isEngaged == true
                let showTitle = entries.count == 2 || favorites.count == 1
                let name = localized(entry.titleKey)
                Button { session.select(entry.id) } label: {
                    HStack(spacing: 7) {
                        Image(systemName: entry.symbol).font(.system(size: showTitle ? 14 : 15, weight: .medium))
                        if showTitle {
                            Text(name).font(.system(size: 12.5, weight: .semibold))
                                .lineLimit(1).minimumScaleFactor(0.88)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 32)
                    .overlay(alignment: .topTrailing) { if running { RunningDot().padding(5) } }
                }
                .buttonStyle(ToolPickerStyle(selected: selected))
                .help(name)
                .accessibilityIdentifier("noon.tools.\(entry.id.rawValue)")
                .accessibilityLabel(name)
                .accessibilityValue(running ? localized("Running") : "")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            if entries.count > 2 {
                Rectangle().fill(NoonPalette.hairline).frame(width: 1, height: 16).padding(.horizontal, 3)
                let others = entries.filter { !pinned.contains($0.id) }
                let running = others.contains { session.tools.tool($0.id)?.isEngaged == true }
                let current = others.first { $0.id == session.current?.id }
                Button { session.openDirectory() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "square.grid.2x2")
                        Text(localized("All"))
                    }
                    .font(.system(size: 12.5, weight: .medium))
                    .frame(width: 67, height: 32)
                    .overlay(alignment: .topTrailing) { if running { RunningDot().padding(4) } }
                }
                .buttonStyle(ToolPickerStyle(selected: current != nil))
                .help(localized("All enabled tools") + " (⌘K)")
                .accessibilityIdentifier("noon.tools.all")
                .accessibilityLabel(localized("All enabled tools"))
                .accessibilityValue(current.map { localized($0.titleKey) } ?? "")
            }
        }
        .padding(.horizontal, 13)
        .padding(.top, 10)
    }
}

struct RunningDot: View {
    var body: some View {
        Circle().fill(NoonPalette.accentGreen).frame(width: 5.5, height: 5.5).accessibilityHidden(true)
    }
}

private struct ToolPickerStyle: ButtonStyle {
    let selected: Bool
    @HoverState private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(selected ? NoonPalette.accentBlue : (hovering ? NoonPalette.ink : NoonPalette.mute))
            .background(selected ? NoonPalette.accentBlue.opacity(0.16) : NoonPalette.ink.opacity(hovering ? 0.06 : 0),
                        in: RoundedRectangle(cornerRadius: 9))
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.7 : 1)
            .onHover { hovering = $0 }
    }
}
