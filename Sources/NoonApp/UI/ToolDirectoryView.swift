// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

struct ToolDirectoryView: View {
    @Environment(\.noonLanguage) private var localized
    @FocusState private var searching: Bool
    @Bindable var directory: ToolDirectory
    let session: PanelSession

    var body: some View {
        let entries = directory.entries
        let running = entries.prefix(while: directory.isRunning)
        let grouped = directory.query.isEmpty && !running.isEmpty
        let groupCount = grouped ? (running.count < entries.count ? 2 : 1) : 0
        let listHeight = CGFloat(min(7, max(2, entries.count)) * 36 + groupCount * 26)
        let selection = directory.highlighted
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button { session.closeDirectory() } label: {
                    Image(systemName: "chevron.left").font(.system(size: 12, weight: .semibold))
                        .frame(width: 26, height: 30)
                }
                .buttonStyle(QuietButtonStyle())
                .accessibilityLabel(localized("Back"))
                .help(localized("Back"))
                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass").foregroundStyle(NoonPalette.mute)
                    TextField(localized("Search tools"), text: $directory.query)
                        .textFieldStyle(.plain)
                        .focused($searching)
                        .accessibilityIdentifier("noon.tools.search")
                    if !directory.query.isEmpty {
                        Button {
                            directory.query = ""
                            searching = true
                        } label: {
                            Image(systemName: "delete.left").frame(width: 21, height: 24)
                        }
                        .buttonStyle(QuietButtonStyle())
                        .accessibilityLabel(localized("Clear search"))
                    }
                }
                .font(.system(size: 13))
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(NoonPalette.track, in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9)
                    .strokeBorder(searching ? NoonPalette.accentBlue.opacity(0.65) : NoonPalette.hairline, lineWidth: 1))
            }
            .padding(.horizontal, 12)
            .padding(.top, 11)
            .padding(.bottom, 8)

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        if entries.isEmpty {
                            Text(localized("No matching tools"))
                                .foregroundStyle(NoonPalette.mute)
                                .frame(maxWidth: .infinity, minHeight: 94)
                        }
                        ForEach(entries) { entry in
                            if grouped && entry.id == running.first?.id { heading("Running") }
                            if grouped && entry.id == entries.dropFirst(running.count).first?.id {
                                heading("Other tools")
                            }
                            row(entry, highlighted: entry.id == selection)
                                .id(entry.id)
                        }
                    }
                    .padding(.horizontal, 10)
                }
                .frame(height: max(94, listHeight))
                .onChange(of: selection) { _, id in
                    if let id { proxy.scrollTo(id) }
                }
            }
            .padding(.bottom, 10)
        }
        .task {
            // Wait for the text field to enter the panel's key view loop.
            await Task.yield()
            searching = true
        }
        .onChange(of: session.tools.enabled.count) { _, count in
            if count < 2 { session.closeDirectory() }
        }
    }

    private func heading(_ key: String) -> some View {
        Text(localized(key))
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(NoonPalette.mute)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 26, alignment: .leading)
    }

    private func row(_ entry: ToolRegistration, highlighted: Bool) -> some View {
        let current = session.current?.id == entry.id
        let running = directory.isRunning(entry)
        return Button { session.select(entry.id) } label: {
            HStack(spacing: 10) {
                Image(systemName: entry.symbol)
                    .frame(width: 18)
                    .foregroundStyle(current ? NoonPalette.accentBlue : NoonPalette.mute)
                Text(localized(entry.titleKey)).lineLimit(1)
                Spacer(minLength: 4)
                if running {
                    RunningDot()
                    if let end = directory.tools.tool(entry.id)?.activityEnd {
                        let now = Date.now
                        if end > now {
                            Text(timerInterval: now...end)
                                .font(.system(size: 12).monospacedDigit())
                                .foregroundStyle(NoonPalette.body)
                                .fixedSize()
                        }
                    }
                }
                Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(NoonPalette.accentBlue).opacity(current ? 1 : 0)
            }
            .font(.system(size: 13, weight: .medium))
            .padding(.horizontal, 10)
            .frame(height: 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(QuietButtonStyle(active: highlighted))
        .accessibilityIdentifier("noon.directory.\(entry.id.rawValue)")
        .accessibilityLabel(localized(entry.titleKey))
        .accessibilityValue(running ? localized("Running") : "")
        .accessibilityAddTraits(current ? .isSelected : [])
    }
}
