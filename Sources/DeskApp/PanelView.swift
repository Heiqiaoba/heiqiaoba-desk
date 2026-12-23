import SwiftUI
import DeskCore
import DeskLocalization

/// Presentation-only view. Everything it renders comes from `DeskSnapshot`; it makes no timing decisions.
struct PanelView: View {
    let snapshot: DeskSnapshot

    private var language: AppLanguage { snapshot.language }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(DeskLocalization.string(.panelTitle, language: language))
                .font(.headline)

            Text(DeskLocalization.string(.remindersSectionTitle, language: language))
                .font(.subheadline)
                .foregroundStyle(.secondary)

            VStack(spacing: 8) {
                ForEach(snapshot.reminders) { reminder in
                    HStack(alignment: .firstTextBaseline) {
                        Text(reminder.name)
                            .font(.body)
                        Spacer()
                        Text(Self.statusText(for: reminder, language: language))
                            .font(.system(.body, design: .monospaced))
                            .foregroundStyle(reminder.isDue ? .orange : .secondary)
                    }
                    .padding(.vertical, 6)
                    .padding(.horizontal, 10)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.08)))
                    .accessibilityIdentifier("reminder-row-\(reminder.name)")
                }
            }
        }
        .padding(16)
        .frame(width: 320, alignment: .leading)
    }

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
