import SwiftUI
import InvestiQCore
import InvestiQPresentation

/// Settings categories, listed on the left like System Settings.
enum SettingsCategory: String, CaseIterable, Identifiable {
    case general, security, providers, notifications, ai, data, legal

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .general: "settings.tab.general"
        case .security: "settings.tab.security"
        case .providers: "settings.tab.providers"
        case .notifications: "settings.tab.notifications"
        case .ai: "settings.tab.ai"
        case .data: "settings.tab.data"
        case .legal: "settings.tab.legal"
        }
    }

    /// Same fixed icon box as the main sidebar, so icons of different widths line up.
    @MainActor var icon: SidebarIcon {
        switch self {
        case .general: SidebarIcon(systemName: "gearshape")
        case .security: SidebarIcon(systemName: "lock.shield")
        case .providers: SidebarIcon(systemName: "network")
        case .notifications: SidebarIcon(systemName: "bell")
        case .ai: SidebarIcon(systemName: "sparkles")
        case .data: SidebarIcon(systemName: "externaldrive")
        case .legal: SidebarIcon(systemName: "doc.text")
        }
    }
}

/// A category list instead of `TabView`: with seven categories the macOS tab strip no longer fit the pane,
/// its labels ran into each other and a click near a label's edge often missed the tab (first manual test
/// on a Mac). The list has room for long labels in every language and full-row click targets.
struct SettingsView: View {
    /// Width of the category list; fits the longest label ("Резервные копии и данные") with its icon.
    private static let categoryListWidth: CGFloat = 230

    /// Kept per window, so returning to Settings shows the category the user left.
    @SceneStorage("settingsCategory") private var category: SettingsCategory = .general

    var body: some View {
        HStack(spacing: 0) {
            List(SettingsCategory.allCases, selection: Binding(
                get: { category },
                set: { if let selected = $0 { category = selected } })) { item in
                Label { Text(item.title) } icon: { item.icon }
                    .padding(.vertical, Spacing.xs)
                    .tag(item)
                    .accessibilityIdentifier("settings.category.\(item.rawValue)")
            }
            .listStyle(.sidebar)
            .frame(width: Self.categoryListWidth)
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                Text(category.title)
                    .font(.title2.bold())
                    .padding(.horizontal, Spacing.xl)
                    .padding(.top, Spacing.l)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("settings.title")
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch category {
        case .general: GeneralSettingsView()
        case .security: SecuritySettingsView()
        case .providers: DataProvidersSettingsView()
        case .notifications: NotificationSettingsView()
        case .ai: AISettingsView()
        case .data: DataManagementView()
        case .legal: LegalSettingsView()
        }
    }
}

private struct GeneralSettingsView: View {
    @Environment(AppModel.self) private var app
    @State private var saveFailed = false

    private func update(_ change: @escaping (inout UserPreferences) -> Void) {
        Task {
            do { try await app.updatePreferences(change) } catch { saveFailed = true }
        }
    }

    var body: some View {
        Form {
            if saveFailed { InlineMessage(message: Message("settings.error.saveFailed")) }
            Picker("settings.language", selection: Binding(
                get: { app.preferences.languageOverride ?? "" },
                set: { value in update { $0.languageOverride = value.isEmpty ? nil : value } })) {
                LanguagePickerOptions()
            }
            Picker("settings.baseCurrency", selection: Binding(
                get: { app.preferences.baseCurrency },
                set: { value in update { $0.baseCurrency = value } })) {
                ForEach(CurrencyCode.supportedBaseCurrencies, id: \.self) { Text($0.rawValue).tag($0) }
            }
            Toggle("settings.colorBlindPalette", isOn: Binding(
                get: { app.preferences.colorBlindSafePalette },
                set: { value in update { $0.colorBlindSafePalette = value } }))
            Text("settings.colorBlindPalette.help").font(.caption).foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
        .disabled(app.session == nil)
    }
}

private struct SecuritySettingsView: View {
    @Environment(AppModel.self) private var app
    @State private var model: SecuritySettingsViewModel?

    var body: some View {
        Group {
            if app.isDemo {
                EmptyStateView("settings.security.demoUnavailable", systemImage: "theatermasks", fillsHeight: true)
            } else if let model {
                SecurityForm(model: model)
            } else {
                ProgressView()
            }
        }
        .task {
            if model == nil { model = SecuritySettingsViewModel(app: app) }
            await model?.load()
        }
    }
}

private struct SecurityForm: View {
    @Bindable var model: SecuritySettingsViewModel
    @Environment(AppModel.self) private var app
    @State private var confirmDeletion = false

    var body: some View {
        Form {
            Section("settings.security.lock") {
                Picker("settings.security.autoLock", selection: Binding(
                    get: { model.autoLockMinutes },
                    set: { minutes in Task { await model.setAutoLock(minutes: minutes) } })) {
                    ForEach(UserPreferences.autoLockChoices, id: \.self) { minutes in
                        Text(L10n.string(.init("settings.security.minutes", [.integer(minutes)]))).tag(minutes)
                    }
                }
                Toggle("settings.security.touchID", isOn: Binding(
                    get: { model.biometricEnabled },
                    set: { enabled in Task { await model.setBiometricUnlock(enabled) } }))
                    .disabled(model.biometricAvailability != .available)
                if model.biometricAvailability != .available {
                    Text(L10n.key("auth.error.biometric", model.biometricAvailability.localizationSuffix))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Button("menu.lock") { Task { await app.lock(reason: .manual) } }
            }
            Section("settings.security.changePassword") {
                SecureField("settings.security.currentPassword", text: $model.currentPassword)
                SecureField("settings.security.newPassword", text: $model.newPassword)
                SecureField("profile.passwordConfirmation", text: $model.newPasswordConfirmation)
                ForEach(model.newPasswordIssues, id: \.self) { issue in
                    Text(L10n.key("password.issue", issue.rawValue)).font(.caption).foregroundStyle(.orange)
                }
                Button("settings.security.changePassword") { Task { await model.changePassword() } }
                    .disabled(model.isBusy || model.currentPassword.isEmpty || model.newPassword.isEmpty)
            }
            Section("settings.security.deleteProfile") {
                Text("settings.security.deleteProfile.warning").font(.callout).foregroundStyle(.secondary)
                SecureField("profile.password", text: $model.deletionPassword)
                Button("settings.security.deleteProfile", role: .destructive) { confirmDeletion = true }
                    .disabled(model.deletionPassword.isEmpty || model.isBusy)
            }
            if let message = model.message { InlineMessage(message: message, isError: false) }
        }
        .formStyle(.grouped)
        .confirmationDialog(Text("settings.security.deleteProfile.confirm"), isPresented: $confirmDeletion) {
            Button("settings.security.deleteProfile", role: .destructive) { Task { await model.deleteProfile() } }
            Button("common.cancel", role: .cancel) {}
        }
    }
}

private struct LegalSettingsView: View {
    var body: some View {
        ScrollView {
            // The pane title ("Legal") comes from SettingsView.
            VStack(alignment: .leading, spacing: Spacing.l) {
                Text("disclaimer.notAdvice").fixedSize(horizontal: false, vertical: true)
                Text("legal.riskDisclosure").fixedSize(horizontal: false, vertical: true)
                Text("legal.investorProtection").fixedSize(horizontal: false, vertical: true)
                Text("legal.noTelemetry").fixedSize(horizontal: false, vertical: true)
                Text(L10n.string(.init("legal.version", [.text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?")])))
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(Spacing.xl)
            .frame(maxWidth: 680, alignment: .leading)
        }
    }
}

