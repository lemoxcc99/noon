// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

struct ToolSettingsView: View {
    @Environment(\.noonLanguage) private var localized
    let session: SettingsSession
    private var tools: ToolRuntime { session.tools }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle().fill(NoonPalette.hairline).frame(width: 0.5)
            GeometryReader { geometry in
                let compact = session.selection == .general && geometry.size.height < 444
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            switch session.selection {
                            case .general:
                                GeneralSettingsView(preferences: session.preferences, compact: compact)
                            case .catalog:
                                catalog
                            case .shortcuts:
                                shortcuts
                            case .tool(let id):
                                if let entry = tools.catalog.first(where: { $0.id == id }) {
                                    toolDetail(entry)
                                }
                            }
                        }
                        .frame(maxWidth: 660, alignment: .topLeading)
                        .padding(.horizontal, 32)
                        .padding(.top, 45)
                        .padding(.bottom, compact ? 12 : 20)
                        .frame(maxWidth: .infinity, alignment: .top)
                    }
                    .id(session.selection)
                    .background(NoonPalette.canvas)
                    .onChange(of: session.selection, initial: true) { _, page in
                        if page == .shortcuts, let current = tools.current {
                            proxy.scrollTo(current.id)
                        }
                    }
                }
            }
        }
        .foregroundStyle(NoonPalette.ink)
        .ignoresSafeArea()
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                NoonMarkView(size: 24)
                Text("Noon").font(.system(size: 18, weight: .semibold))
            }
            .padding(.leading, 19)
            .padding(.top, 48)
            .padding(.bottom, 23)

            VStack(alignment: .leading, spacing: 3) {
                item(localized("General"), "gearshape", .general)
                item(localized("Manage Tools"), "square.grid.2x2", .catalog)
                item(localized("Shortcuts"), "keyboard", .shortcuts)
            }
            .padding(.horizontal, 10)

            Text(localized("Tools"))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(NoonPalette.mute)
                .padding(.horizontal, 22)
                .padding(.top, 23)
                .padding(.bottom, 7)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(tools.catalog) { entry in
                            item(localized(entry.titleKey), entry.symbol, .tool(entry.id))
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 12)
                }
                .onChange(of: session.selection, initial: true) { _, page in
                    if case .tool = page { proxy.scrollTo(page) }
                }
            }
        }
        .frame(width: 188)
        .background(NoonPalette.sidebar)
    }

    private func item(_ title: String, _ symbol: String, _ destination: SettingsDestination) -> some View {
        let selected = session.selection == destination
        return Button { session.select(destination) } label: {
            HStack(spacing: 9) {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: 20)
                Text(title)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? NoonPalette.ink : NoonPalette.body)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 11)
            .frame(height: 34)
            .contentShape(Rectangle())
        }
        .buttonStyle(QuietButtonStyle(active: selected))
        .help(title)
        .id(destination)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func heading(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.system(size: 24, weight: .semibold))
            Text(detail).font(.system(size: 13)).foregroundStyle(NoonPalette.mute)
        }
        .padding(.bottom, 26)
    }

    private var catalog: some View {
        let showFavorites = tools.enabled.count > 2
        let pinned = Set(tools.favorites.map(\.id))
        let detail = showFavorites
            ? String(format: localized("Pin up to %d tools. Find the rest under All."), ToolRuntime.favoriteLimit)
            : localized("Show the tools you use in the menu bar.")
        return VStack(alignment: .leading, spacing: 0) {
            heading(localized("Manage Tools"), detail)
            VStack(spacing: 0) {
                ForEach(tools.catalog) { entry in
                    HStack(spacing: 12) {
                        Button { session.select(.tool(entry.id)) } label: {
                            HStack(spacing: 13) {
                                Image(systemName: entry.symbol)
                                    .font(.system(size: 22, weight: .medium))
                                    .frame(width: 35)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(localized(entry.titleKey)).font(.system(size: 14, weight: .semibold))
                                    Text(localized(entry.summaryKey)).font(.system(size: 12)).foregroundStyle(NoonPalette.mute)
                                }
                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(localized("Open tool settings"))
                        if showFavorites && tools.isEnabled(entry.id) {
                            pinButton(entry, pinned: pinned)
                        }
                        enableSwitch(entry)
                        Button { session.select(.tool(entry.id)) } label: {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 10.5, weight: .semibold))
                                .frame(width: 24, height: 28)
                        }
                        .buttonStyle(QuietButtonStyle())
                        .accessibilityLabel(localized(entry.titleKey))
                    }
                    .padding(.leading, 15)
                    .padding(.trailing, 10)
                    .frame(minHeight: 74)
                    if entry.id != tools.catalog.last?.id { separator }
                }
            }
            .settingsGroup()
        }
    }

    private func pinButton(_ entry: ToolRegistration, pinned: Set<ToolID>) -> some View {
        let selected = pinned.contains(entry.id)
        let allowed = selected ? pinned.count > 1 : pinned.count < ToolRuntime.favoriteLimit
        let action = localized(selected ? "Unpin from the toolbar" : "Pin to the toolbar")
        let reason = localized(selected ? "Keep at least one favorite." : "Unpin a tool to add another.")
        return Button { tools.toggleFavorite(entry.id) } label: {
            Image(systemName: selected ? "pin.fill" : "pin")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(selected ? NoonPalette.accentBlue : NoonPalette.mute)
                .frame(width: 28, height: 28)
        }
        .buttonStyle(QuietButtonStyle())
        .disabled(!allowed)
        .opacity(allowed ? 1 : 0.5)
        .help(allowed ? action : reason)
        .accessibilityIdentifier("noon.favorite.\(entry.id.rawValue)")
        .accessibilityLabel(action + " " + localized(entry.titleKey))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var shortcuts: some View {
        let entries = tools.enabled.filter { $0.shortcutTitleKey != nil && tools.tool($0.id)?.shortcutBindings != nil }
        return VStack(alignment: .leading, spacing: 0) {
            heading(localized("Shortcuts"), localized("Global shortcuts work across apps."))
            if entries.isEmpty {
                Text(localized("Enable a tool to set its shortcut."))
                    .font(.system(size: 13))
                    .foregroundStyle(NoonPalette.mute)
                    .frame(maxWidth: .infinity, minHeight: 76)
                    .settingsGroup()
            } else {
                VStack(spacing: 0) {
                    ForEach(entries) { entry in
                        if let binding = tools.tool(entry.id)?.shortcutBindings {
                            ShortcutRow(session: session, entry: entry, bindings: binding, showTool: true)
                                .id(entry.id)
                        }
                        if entry.id != entries.last?.id { separator }
                    }
                }
                .settingsGroup()
            }
        }
    }

    private func toolDetail(_ entry: ToolRegistration) -> some View {
        let content = tools.tool(entry.id)?.settingsContent
        let compact = entry.artwork == .sunrise
        return VStack(alignment: .leading, spacing: 0) {
            ToolBanner(entry: entry, compact: compact)
                .padding(.bottom, compact ? 16 : 24)
            VStack(spacing: 0) {
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(localized("Enable this tool")).font(.system(size: 13.5, weight: .medium))
                        Text(entry.shortcutTitleKey == nil ? localized("Show in the menu bar.") : localized("Show in the menu bar and enable shortcuts."))
                            .font(.system(size: 12))
                            .foregroundStyle(NoonPalette.mute)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    enableSwitch(entry)
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 70)
                if let content {
                    separator
                    content
                }
            }
            .settingsGroup()

            if let action = entry.shortcutTitleKey {
                Text(localized("Global Shortcut"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(NoonPalette.mute)
                    .padding(.leading, 3)
                    .padding(.top, 18)
                    .padding(.bottom, 9)
                if let binding = tools.tool(entry.id)?.shortcutBindings {
                    ShortcutRow(session: session, entry: entry, bindings: binding, showTool: false)
                        .settingsGroup()
                } else {
                    HStack {
                        Text(localized(action)).font(.system(size: 13))
                        Spacer()
                        Image(systemName: "keyboard")
                    }
                    .foregroundStyle(NoonPalette.mute)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 60)
                    .settingsGroup()
                    Text(localized("Enable the tool to change its shortcut."))
                        .font(.system(size: 12))
                        .foregroundStyle(NoonPalette.mute)
                        .padding(.top, 9)
                }
            }
        }
    }

    private var separator: some View {
        Rectangle().fill(NoonPalette.hairline).frame(height: 0.5).padding(.horizontal, 14)
    }

    private func enableSwitch(_ entry: ToolRegistration) -> some View {
        Toggle(localized(entry.titleKey), isOn: Binding(
            get: { tools.isEnabled(entry.id) },
            set: { tools.setEnabled($0, for: entry.id) }
        ))
        .labelsHidden()
        .toggleStyle(.switch)
        .controlSize(.regular)
        .accessibilityIdentifier("noon.tools.\(entry.id.rawValue)")
        .accessibilityLabel(localized(entry.titleKey))
    }
}

extension View {
    func settingsGroup() -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return background(NoonPalette.surface, in: shape)
            .overlay(shape.strokeBorder(NoonPalette.hairline, lineWidth: 0.6))
    }
}
