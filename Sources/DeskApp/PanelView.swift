import SwiftUI
import DeskCore
import DeskLocalization

/// Presentation-only view: renders the snapshot from `PanelModel` and forwards user intent back to it.
struct PanelView: View {
    @ObservedObject var model: PanelModel

    private var snapshot: DeskSnapshot { model.snapshot }
    private var language: AppLanguage { snapshot.language }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(DeskLocalization.string(.panelTitle, language: language))
                .font(.headline)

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
        .padding(16)
        .frame(width: 340, alignment: .leading)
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
                Spacer()
                Text(PanelView.statusText(for: reminder, language: language))
                    .font(.system(.body, design: .monospaced))
                    .foregroundStyle(reminder.isDue ? .orange : .secondary)
            }

            if shouldShowActions {
                actionArea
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
