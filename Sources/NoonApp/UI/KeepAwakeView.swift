// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

struct KeepAwakeView: View {
    @Environment(\.noonLanguage) private var localized
    @ViewState private var editingEnd = false
    @ViewState private var endTime = Date()
    let tool: KeepAwakeTool
    let showShortcuts: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                status
                Spacer(minLength: 0)
                ShortcutHint(id: .keepAwake, labelKey: "Keep Awake Shortcut",
                             bindings: tool.shortcuts, compact: true, action: showShortcuts)
                Toggle(localized("Keep Awake"), isOn: Binding(
                    get: { tool.isEngaged },
                    set: { value in
                        editingEnd = false
                        if value != tool.isEngaged { tool.toggle() }
                    }
                ))
                .toggleStyle(.switch)
                .tint(NoonPalette.active)
                .labelsHidden()
                .accessibilityIdentifier("noon.keepAwake.toggle")
            }
            .frame(minHeight: 36)

            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                GridRow {
                    ForEach(AwakeDuration.allCases.prefix(4), id: \.self) { preset($0) }
                }
                GridRow {
                    ForEach(AwakeDuration.allCases.dropFirst(4), id: \.self) { preset($0) }
                    untilButton
                }
            }
            if editingEnd { endEditor }
            if tool.failed {
                Label(localized("Couldn’t apply Keep Awake. Try again."), systemImage: "exclamationmark.circle")
                    .font(.system(size: 12))
                    .foregroundStyle(NoonPalette.accentRed)
            }
            Toggle(isOn: Binding(get: { tool.keepDisplayOn }, set: tool.setKeepDisplayOn)) {
                Label(localized("Keep display on while awake"), systemImage: "display")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(NoonPalette.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            .tint(NoonPalette.active)
            .controlSize(.small)
            .accessibilityIdentifier("noon.keepAwake.display")
        }
        .onChange(of: tool.panelVisible) { _, visible in
            if !visible { editingEnd = false }
        }
    }

    @ViewBuilder private var status: some View {
        if tool.panelVisible, let end = tool.session?.end {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                indicator(at: context.date)
            }
            .id(end)
        } else {
            indicator(at: .now)
        }
    }

    private func indicator(at date: Date) -> some View {
        let active = tool.isEngaged
        return HStack(spacing: 10) {
            ZStack {
                Circle().stroke(active ? NoonPalette.sun.opacity(0.24) : NoonPalette.hairline, lineWidth: 2)
                if let session = tool.session {
                    Circle()
                        .trim(from: 0, to: session.remainingFraction(at: date))
                        .stroke(NoonPalette.sun, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                Image(systemName: "sun.max")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(active ? NoonPalette.sun : NoonPalette.mute)
            }
            .frame(width: 34, height: 34)
            .padding(1)
            .accessibilityHidden(true)
            if let session = tool.session, let end = session.end, let time = session.countdown(at: date) {
                ViewThatFits(in: .horizontal) {
                    statusText(localized("Keep Awake"), time + " · " + endLabel(end)).fixedSize()
                    statusText(time, endLabel(end))
                }
            } else {
                statusText(localized("Keep Awake"), active ? localized("Until stopped") :
                    String(format: localized("Default · %@"), localized(tool.defaultDuration.titleKey)))
            }
        }
    }

    private func statusText(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 14, weight: .semibold))
            Text(detail).font(.system(size: 11.5)).foregroundStyle(NoonPalette.mute)
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.85)
    }

    private func endLabel(_ date: Date) -> String {
        let time = date.formatted(Date.FormatStyle(date: .omitted, time: .shortened)
            .locale(Locale(identifier: localized.rawValue)))
        let key = Calendar.current.isDateInTomorrow(date) ? "Until %@ tomorrow" : "Until %@"
        return String(format: localized(key), time)
    }

    private func preset(_ duration: AwakeDuration) -> some View {
        let selected = tool.session?.duration == duration
        let name = localized(duration.titleKey)
        return Button {
            editingEnd = false
            tool.choose(duration)
        } label: {
            if duration == .indefinite {
                Image(systemName: "infinity").font(.system(size: 16, weight: .medium))
            } else {
                Text(name)
            }
        }
        .buttonStyle(DurationStyle(selected: selected))
        .help(selected ? localized("Stop Keeping Awake") : name)
        .accessibilityIdentifier("noon.keepAwake.duration.\(duration.rawValue)")
        .accessibilityLabel(name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var untilButton: some View {
        let selected = tool.isEngaged && tool.session?.duration == nil
        return Button {
            if !editingEnd { endTime = tool.session?.end ?? Date().addingTimeInterval(3600) }
            editingEnd.toggle()
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "clock")
                Text(localized("Until…"))
            }
        }
        .buttonStyle(DurationStyle(selected: selected))
        .overlay {
            if editingEnd && !selected {
                RoundedRectangle(cornerRadius: 8).strokeBorder(NoonPalette.accentBlue, lineWidth: 1.5)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityIdentifier("noon.keepAwake.until")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var endEditor: some View {
        HStack(spacing: 8) {
            TimelineView(.everyMinute) { _ in
                let date = AwakeSession.nextEnd(at: endTime)
                Text(localized(Calendar.current.isDateInTomorrow(date) ? "Tomorrow" : "Today"))
                    .foregroundStyle(NoonPalette.mute)
            }
            DatePicker(localized("End time"), selection: $endTime, displayedComponents: [.hourAndMinute])
                .datePickerStyle(.field)
                .labelsHidden()
                .fixedSize()
            Spacer(minLength: 0)
            Button(localized("Cancel")) { editingEnd = false }
            Button(localized(tool.isEngaged ? "Apply" : "Start")) {
                tool.activate(until: AwakeSession.nextEnd(at: endTime))
                if !tool.failed { editingEnd = false }
            }
            .buttonStyle(.borderedProminent)
            .tint(NoonPalette.active)
            .accessibilityIdentifier("noon.keepAwake.confirm")
        }
        .font(.system(size: 12))
        .controlSize(.small)
    }
}

private struct DurationStyle: ButtonStyle {
    let selected: Bool
    @HoverState private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .lineLimit(1)
            .minimumScaleFactor(0.88)
            .foregroundStyle(selected ? .white : NoonPalette.ink)
            .frame(maxWidth: .infinity, minHeight: 31)
            .background(selected ? NoonPalette.active : NoonPalette.ink.opacity(hovering ? 0.12 : 0.065),
                        in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.68 : 1)
            .onHover { hovering = $0 }
    }
}
