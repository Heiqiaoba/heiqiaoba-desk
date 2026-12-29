import SwiftUI
import DeskCore
import DeskLocalization

/// Presentation-only view: renders the snapshot from `PanelModel` and forwards user intent back to it.
struct PanelView: View {
    @ObservedObject var model: PanelModel

    private var snapshot: DeskSnapshot { model.snapshot }
    private var language: AppLanguage { snapshot.language }

    var body: some View {
        Group {
            switch model.route {
            case .home:
                homeView
            case .manage:
                ReminderManagementView(model: model, language: language)
            case .editor(let editingID):
                ReminderEditorView(model: model, language: language, editingID: editingID)
            }
        }
        .padding(16)
        .frame(width: 340, alignment: .leading)
    }

    private var homeView: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(DeskLocalization.string(.panelTitle, language: language))
                    .font(.headline)
                Spacer()
                Button(DeskLocalization.string(.manageButton, language: language)) {
                    model.openManage()
                }
                .buttonStyle(.link)
                .accessibilityIdentifier("manage-reminders")
            }

            if model.permission == .denied {
                permissionGuidance
            }

            Text(DeskLocalization.string(.remindersSectionTitle, language: language))
                .font(.subheadline)
                .foregroundStyle(.secondary)

            VStack(spacing: 8) {
                ForEach(snapshot.reminders) { reminder in
                    ReminderRow(reminder: reminder, language: language, model: model)
                }
            }
        }
    }

    private var permissionGuidance: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "bell.slash.fill")
                .foregroundStyle(.orange)
            Text(DeskLocalization.string(.permissionGuidance, language: language))
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.12)))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("notification-permission-guidance")
    }
}

/// One reminder in the list plus, when it is due and pending or selected, its action area.
private struct ReminderRow: View {
    let reminder: ReminderSnapshot
    let language: AppLanguage
    @ObservedObject var model: PanelModel

    private var isSelected: Bool { model.selectedReminderID == reminder.id }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(reminder.name)
                    .font(.body.weight(.medium))
                    .foregroundStyle(reminder.isPaused ? .secondary : .primary)
                Spacer()
                Text(PanelView.statusText(for: reminder, language: language))
                    .font(.system(.body, design: .monospaced))
                    .foregroundStyle(reminder.isPaused ? Color.secondary : (reminder.isDue ? Color.orange : Color.secondary))
            }

            if shouldShowActions {
                actionArea
            }

            HStack {
                Spacer()
                Button(reminder.isPaused
                    ? DeskLocalization.string(.actionResume, language: language)
                    : DeskLocalization.string(.actionPause, language: language)) {
                    model.togglePaused(reminder)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .accessibilityIdentifier(reminder.isPaused ? "resume-reminder" : "pause-reminder")
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(isSelected ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.08)))
        .contentShape(RoundedRectangle(cornerRadius: 8))
        .onTapGesture { model.select(reminder.id) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("reminder-row-\(reminder.name)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Due items always show their actions; clicking a notification also highlights and reveals the actions for its reminder.
    private var shouldShowActions: Bool {
        !reminder.isPaused && (reminder.isDue || isSelected)
    }

    @ViewBuilder private var actionArea: some View {
        HStack(spacing: 8) {
            if reminder.recordsWater {
                Button(DeskLocalization.string(.actionDrinkCup, language: language)) {
                    model.drinkCup(reminder)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("drink-cup")
            } else {
                Button(DeskLocalization.string(.actionComplete, language: language)) {
                    model.completeOnce(reminder)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("complete-once")
            }

            Button(DeskLocalization.string(.actionSnooze, language: language)) {
                model.snooze(reminder)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("snooze")
        }

        if reminder.recordsWater {
            HStack(spacing: 8) {
                TextField(
                    DeskLocalization.string(.customAmountPlaceholder, language: language),
                    text: Binding(
                        get: { model.customAmounts[reminder.id] ?? "" },
                        set: { model.customAmounts[reminder.id] = $0 }
                    )
                )
                .textFieldStyle(.roundedBorder)
                .frame(width: 140)
                .onSubmit { model.logCustomAmount(reminder) }
                .accessibilityIdentifier("custom-amount")
                .accessibilityLabel(DeskLocalization.string(.customAmountPlaceholder, language: language))

                Button(DeskLocalization.string(.actionLogCustom, language: language)) {
                    model.logCustomAmount(reminder)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("log-custom-amount")

                Spacer()
            }
            if let errorKey = model.amountErrors[reminder.id] {
                Text(DeskLocalization.string(errorKey, language: language))
                    .font(.caption)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("water-amount-error")
            }
        }
    }
}

extension PanelView {
    static func statusText(for reminder: ReminderSnapshot, language: AppLanguage) -> String {
        if reminder.isPaused {
            return DeskLocalization.string(.pausedStatus, language: language)
        }
        if reminder.isDue {
            return DeskLocalization.string(.dueNow, language: language)
        }
        return DeskLocalization.formatted(
            .remainingLabelFormat,
            language: language,
            arguments: ["time": DeskLocalization.remainingTime(seconds: reminder.remainingSeconds)]
        )
    }
}

// MARK: - Manage reminders sub-view

private struct ReminderManagementView: View {
    @ObservedObject var model: PanelModel
    let language: AppLanguage

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button(DeskLocalization.string(.backButton, language: language)) {
                    model.closeManage()
                }
                .buttonStyle(.link)
                .accessibilityIdentifier("manage-back")
                Spacer()
                Button(DeskLocalization.string(.addReminderButton, language: language)) {
                    model.beginAdd()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .accessibilityIdentifier("add-reminder")
            }

            Text(DeskLocalization.string(.manageTitle, language: language))
                .font(.headline)

            VStack(spacing: 8) {
                ForEach(model.snapshot.reminders) { reminder in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(reminder.name)
                            .font(.body.weight(.medium))
                        Text(reminder.message)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        HStack(spacing: 12) {
                            Text(DeskLocalization.formatted(.intervalMinutesFormat, language: language, arguments: ["minutes": String(reminder.intervalMinutes)]))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if reminder.recordsWater {
                                Image(systemName: "drop.fill")
                                    .font(.caption)
                                    .foregroundStyle(.blue)
                                    .accessibilityLabel(DeskLocalization.string(.fieldRecordsWater, language: language))
                            }
                            Spacer()
                            Button(DeskLocalization.string(.actionEdit, language: language)) {
                                model.beginEdit(reminder.id)
                            }
                            .controlSize(.small)
                            .accessibilityIdentifier("edit-reminder")
                            Button(DeskLocalization.string(.actionDelete, language: language), role: .destructive) {
                                model.requestDelete(reminder.id)
                            }
                            .controlSize(.small)
                            .accessibilityIdentifier("delete-reminder")
                        }
                        if model.pendingDeleteID == reminder.id {
                            HStack(spacing: 8) {
                                Text(DeskLocalization.formatted(.deleteConfirmFormat, language: language, arguments: ["name": reminder.name]))
                                    .font(.caption)
                                Spacer()
                                Button(DeskLocalization.string(.actionCancel, language: language)) {
                                    model.cancelDelete()
                                }
                                .controlSize(.small)
                                Button(DeskLocalization.string(.actionDelete, language: language), role: .destructive) {
                                    model.confirmDelete(reminder.id)
                                }
                                .controlSize(.small)
                                .accessibilityIdentifier("confirm-delete")
                            }
                        }
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.08)))
                }
            }
        }
    }
}

// MARK: - Add / edit reminder sub-view

private struct ReminderEditorView: View {
    @ObservedObject var model: PanelModel
    let language: AppLanguage
    let editingID: UUID?

    private var titleKey: LocalizationKey { editingID == nil ? .editorAddTitle : .editorEditTitle }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(DeskLocalization.string(titleKey, language: language))
                .font(.headline)

            TextField(DeskLocalization.string(.fieldNamePlaceholder, language: language), text: $model.draft.name)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel(DeskLocalization.string(.fieldName, language: language))
                .accessibilityIdentifier("reminder-name")

            TextField(DeskLocalization.string(.fieldMessagePlaceholder, language: language), text: $model.draft.message)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel(DeskLocalization.string(.fieldMessage, language: language))
                .accessibilityIdentifier("reminder-message")

            Text(DeskLocalization.string(.fieldInterval, language: language))
                .font(.subheadline)
            HStack(spacing: 6) {
                ForEach(ReminderDraft.presetMinutes, id: \.self) { minutes in
                    Button(DeskLocalization.formatted(.intervalMinutesFormat, language: language, arguments: ["minutes": String(minutes)])) {
                        model.draft.intervalChoice = .preset(minutes)
                    }
                    .buttonStyle(.bordered)
                    .tint(isPresetSelected(minutes) ? Color.accentColor : nil)
                    .controlSize(.small)
                    .accessibilityIdentifier("interval-\(minutes)")
                }
            }
            HStack(spacing: 6) {
                Button(DeskLocalization.string(.intervalCustomOption, language: language)) {
                    model.draft.intervalChoice = .custom
                }
                .buttonStyle(.bordered)
                .tint(isCustomSelected ? Color.accentColor : nil)
                .controlSize(.small)
                .accessibilityIdentifier("interval-custom")

                if isCustomSelected {
                    TextField("5", text: $model.draft.customIntervalText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 70)
                        .accessibilityLabel(DeskLocalization.string(.intervalCustomOption, language: language))
                        .accessibilityIdentifier("custom-interval")
                }
            }

            Toggle(DeskLocalization.string(.fieldRecordsWater, language: language), isOn: $model.draft.recordsWater)
                .toggleStyle(.switch)
                .controlSize(.small)
                .accessibilityIdentifier("records-water")

            if let errorKey = model.editorError {
                Text(DeskLocalization.string(errorKey, language: language))
                    .font(.caption)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("editor-error")
            }

            HStack {
                Button(DeskLocalization.string(.actionCancel, language: language)) {
                    model.cancelEditor()
                }
                .accessibilityIdentifier("editor-cancel")
                Spacer()
                Button(DeskLocalization.string(.actionSave, language: language)) {
                    model.saveDraft()
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("editor-save")
            }
        }
    }

    private func isPresetSelected(_ minutes: Int) -> Bool {
        if case .preset(let selected) = model.draft.intervalChoice { return selected == minutes }
        return false
    }

    private var isCustomSelected: Bool {
        model.draft.intervalChoice == .custom
    }
}
