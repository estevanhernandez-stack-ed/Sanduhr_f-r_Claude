import SwiftUI

/// Settings, Accounts (item 36), which replaced Settings, Credentials: the accounts with the
/// active one marked, and for the selected one its key fields, Rename, Sign Out, Remove Account
/// and Make Active; Add Account takes a label and a key. With no accounts yet it is the old
/// first-run form, whose first key creates Personal.
///
/// Secrets are write-only here, as before: a key is never read back onto the screen.
struct AccountsSettings: View {
    @Bindable var vm: UsageViewModel
    /// Carries an account to select on arrival (from the Claude Usage page).
    var navigation: SettingsNavigation?
    @State private var selection: String?
    /// Scroll to the Data section once, after arriving for an account.
    @State private var scrollToData = false

    /// The Data section's scroll anchor.
    static let dataAnchor = SettingsAnchor.data
    @State private var adding = false

    var body: some View {
        Group {
            if vm.demo {
                // Demo mode (slice 4): the sample accounts, read-only, so nothing real can change.
                DemoAccounts(vm: vm)
                    .settingsAnchor(SettingsAnchor.accounts)
            } else if vm.accountLabels.isEmpty {
                FirstAccountForm(vm: vm, navigation: navigation)
                    .settingsAnchor(SettingsAnchor.accounts)
            } else {
                accounts
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var accounts: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Each account has its own session key and usage history. The widget, the menu bar, Desk and the notch show the active one.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .settingsAnchor(SettingsAnchor.accounts)
            HStack(alignment: .top, spacing: 16) {
                AccountList(vm: vm, selection: $selection, adding: $adding)
                    .frame(width: 190)
                // The Data section makes the account taller than the window.
                ScrollViewReader { proxy in
                    ScrollView {
                        detail
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                            .padding(.trailing, 12)
                    }
                    .onChange(of: scrollToData) { _, go in
                        guard go else { return }
                        scrollToData = false
                        DispatchQueue.main.async {
                            withAnimation { proxy.scrollTo(Self.dataAnchor, anchor: .top) }
                        }
                    }
                }
            }
            if vm.showsAccounts {
                Divider()
                FollowSetting(vm: vm)
            }
            Spacer(minLength: 0)
        }
        .onAppear {
            if let wanted = navigation?.accountToShow, vm.accountLabels.contains(wanted) {
                selection = wanted
                adding = false
                scrollToData = true
            } else if navigation?.anchor == SettingsAnchor.data {
                // sanduhr://settings/credentials#data: the active account's Data.
                selection = selection ?? vm.activeAccount
                adding = false
                scrollToData = true
            } else if selection == nil {
                selection = vm.activeAccount
            }
            navigation?.accountToShow = nil
        }
        // A removed or renamed account leaves the selection pointing at nothing.
        .onChange(of: vm.accountLabels) { _, labels in
            if let s = selection, !labels.contains(s) { selection = vm.activeAccount }
        }
    }

    @ViewBuilder
    private var detail: some View {
        if adding {
            AddAccountForm(vm: vm) { added in
                adding = false
                if let added { selection = added }
            }
        } else if let label = selection, vm.accountLabels.contains(label) {
            // A fresh view per account, so typed fields and notes never carry over.
            AccountDetail(vm: vm, label: label) { selection = $0 }
                .id(label)
        } else {
            Text("Select an account.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

/// Follow the account I'm using (AccountFollow), shown with two or more accounts.
private struct FollowSetting: View {
    @Bindable var vm: UsageViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle("Follow the account I'm using", isOn: $vm.followEnabled)
            Text("Every 15 minutes Sanduhr checks your other signed-in accounts and switches to the one whose session meter is climbing, when the active one is idle. Switching by hand pauses it for up to 3 hours.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The list of accounts: the active one marked, a signed-out one says so; Add Account below.
private struct AccountList: View {
    var vm: UsageViewModel
    @Binding var selection: String?
    @Binding var adding: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            List(vm.accountLabels, id: \.self, selection: Binding(
                get: { adding ? nil : selection },
                set: { if let s = $0 { selection = s; adding = false } })) { label in
                AccountRow(label: label, active: label == vm.activeAccount,
                           signedIn: vm.signedInAccounts.contains(label),
                           expired: vm.signedInAccounts.contains(label) && vm.keyRefused(label),
                           plan: vm.accountPlans[label])
                    .tag(label)
            }
            .frame(height: 180)
            Button("Add Account…") { adding = true }
                .disabled(adding)
        }
    }
}

private struct AccountRow: View {
    let label: String
    let active: Bool
    let signedIn: Bool
    /// Its saved key was refused at its last fetch (2.42.5): the row says so in orange, so an
    /// account that needs a sign-in shows in the list, not only on its own page.
    var expired: Bool = false
    /// The account's kept plan name; nothing is drawn when unknown.
    var plan: String?
    @ObservedObject private var streamer = StreamerMode.shared

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: active ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(active ? Color.accentColor : Color.secondary)
                .font(.caption)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    AccountName(label) // streamer: masked — account row in the Accounts list
                    if let plan = AccountPlans.caption(plan) {
                        Text(plan).font(.caption).foregroundStyle(.secondary)
                    }
                }
                if !signedIn {
                    Text("Signed out").font(.caption2).foregroundStyle(.secondary)
                } else if expired {
                    Text("Session expired").font(.caption2).foregroundStyle(Color.hex("fb923c"))
                }
            }
            Spacer(minLength: 0)
            if active { AccountPill.active }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(rowSpeech)
    }
}

extension AccountRow {
    /// "Work, Max ×20, Active, Signed out" (or "Session expired"): the plan reads as part of the account.
    fileprivate var rowSpeech: String {
        var parts = [AccountPlans.spokenLabel(AccountDisplay.label(label, mask: streamer.mask), plan: plan)] // streamer: masked — spoken account row
        if active { parts.append("Active") }
        if !signedIn { parts.append("Signed out") } else if expired { parts.append("Session expired") }
        return parts.joined(separator: ", ")
    }
}

/// A small coloured capsule beside an account's name: Active in green, and whether it's signed in
/// (green), its session expired (orange) or it's signed out (grey).
enum AccountPill {
    static var active: some View { pill("Active", "4ade80") }

    static func status(hasKey: Bool, expired: Bool) -> some View {
        !hasKey ? pill("Signed out", "9ca3af") : expired ? pill("Session expired", "fb923c") : pill("Signed in", "4ade80")
    }

    private static func pill(_ text: String, _ hex: String) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(Color.hex(hex))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(Color.hex(hex).opacity(0.16)))
            .overlay(Capsule().strokeBorder(Color.hex(hex).opacity(0.45), lineWidth: 1))
    }
}

/// A coloured one-line result under a form: green for done, red for a refusal.
private struct FormNote: View {
    let text: String
    let isError: Bool

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(Color.hex(isError ? "f87171" : "4ade80"))
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Sign in to Claude (item 62), then the session key and cf_clearance fields, write-only, as the
/// way to paste instead. Blank keeps what is saved.
private struct KeyFields: View {
    @Binding var sessionKey: String
    @Binding var cfClearance: String
    let hasKey: Bool
    /// The saved key was refused (session expired, Cloudflare): only then does the button read
    /// "Sign In Again". A working account offers "Replace Sign-In", so the page never looks
    /// signed out when it isn't.
    var expired: Bool = false
    /// Opens the sign-in window; the form saves what it captures.
    var onSignIn: () -> Void

    private var signInTitle: String {
        if !hasKey { return "Sign In to Claude…" }
        return expired ? "Sign In Again…" : "Replace Sign-In…"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button(signInTitle, action: onSignIn)
                .help(hasKey && !expired
                      ? "Signs in once more and replaces this account's saved key, for example to use a different claude.ai account. You're signed in now."
                      : "Opens claude.ai's own sign-in.")
            Text("Opens claude.ai's own sign-in, Continue with Google included. If Google's page stays blank, sign in in your browser and paste the key instead.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        VStack(alignment: .leading, spacing: 6) {
            Text(hasKey ? "Or paste a sessionKey (replace)" : "Or paste a sessionKey")
                .font(.caption)
                .foregroundStyle(.secondary)
            SecureField(hasKey ? "Leave blank to keep existing key" : "sessionKey", text: $sessionKey)
                .textFieldStyle(.roundedBorder)
            StoreCaption()
            KeyHelp()
        }
        VStack(alignment: .leading, spacing: 6) {
            Text("cf_clearance (optional)")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("Only needed if you see a Cloudflare challenge error.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
            SecureField(hasKey ? "Leave blank to keep existing" : "cf_clearance", text: $cfClearance)
                .textFieldStyle(.roundedBorder)
        }
    }
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// Why an account change was refused, as the page shows it.
private func refusal(_ error: Error) -> String {
    guard let e = error as? AccountError else { return "That didn't work. See Console." }
    let text = e.description
    return text.prefix(1).uppercased() + text.dropFirst() + "."
}

// MARK: - The selected account

private struct AccountDetail: View {
    var vm: UsageViewModel
    let label: String
    /// The account's label changed (Rename): the page follows it.
    var onRenamed: (String) -> Void

    @State private var sessionKey = ""
    @State private var cfClearance = ""
    @State private var newLabel = ""
    @State private var note: String?
    @State private var noteIsError = false
    @State private var confirmingSignOut = false
    @State private var confirmingRemove = false
    @ObservedObject private var streamer = StreamerMode.shared

    private var isActive: Bool { label == vm.activeAccount }
    private var hasKey: Bool { vm.signedInAccounts.contains(label) }
    /// This account's key was refused at its last fetch: the active one's status, or for another
    /// account what its own last fetch got (2.42.5; before, only the active account could show it).
    private var expired: Bool { hasKey && vm.keyRefused(label) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            if hasKey && !expired {
                // A working account keeps its sign-in tools folded (2026-10-08: a sign-in button
                // on top read as signed out).
                DisclosureGroup("Change Sign-In") {
                    VStack(alignment: .leading, spacing: 14) { signInForm }
                        .padding(.top, 6)
                }
            } else {
                signInForm
            }
            Divider()
            renameRow
            Divider()
            AccountDataSection(vm: vm, label: label)
                .settingsAnchor(AccountsSettings.dataAnchor)
            Divider()
            endRow
            if let note { FormNote(text: note, isError: noteIsError) }
        }
        .onAppear { newLabel = streamer.isOn ? "" : label } // streamer: notname — the Rename field starts blank on stream so the label is not on screen
        .onChange(of: streamer.isOn) { _, on in if on, newLabel == label { newLabel = "" } }
        // Typing hides the last note; the fields emptying after Save must not.
        .onChange(of: sessionKey) { _, new in if !new.isEmpty { note = nil } }
        .confirmationDialog("Sign out of this account?", isPresented: $confirmingSignOut,
                            titleVisibility: .visible) {
            Button("Sign Out", role: .destructive) { signOut() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Its session key is removed from this Mac. The account stays in the list with its usage history and settings; sign in to it again any time.")
        }
        .confirmationDialog("Remove this account?", isPresented: $confirmingRemove,
                            titleVisibility: .visible) {
            Button("Remove Account", role: .destructive) { remove() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Its session key, usage history and data choices are deleted from this Mac, its Claude Code folder is unlinked, and it leaves the list. This can't be undone.")
        }
    }

    @ViewBuilder private var signInForm: some View {
        KeyFields(sessionKey: $sessionKey, cfClearance: $cfClearance, hasKey: hasKey, expired: expired,
                  onSignIn: signIn)
        saveRow
    }

    private var header: some View {
        HStack(spacing: 8) {
            AccountName(label).font(.title3.weight(.semibold)) // streamer: masked — the selected account's name
            if let plan = AccountPlans.caption(vm.accountPlans[label]) {
                Text(plan).font(.caption).foregroundStyle(.secondary)
            }
            if isActive { AccountPill.active }
            AccountPill.status(hasKey: hasKey, expired: expired)
            Spacer()
            if !isActive {
                Button("Make Active") { vm.switchAccount(to: label) }
            }
        }
    }

    private var saveRow: some View {
        HStack {
            Button("Save") { save() }
                .keyboardShortcut(.defaultAction)
                // A signed-out account needs a key; otherwise blank keeps the current values.
                .disabled(sessionKey.trimmed.isEmpty && (!hasKey || cfClearance.trimmed.isEmpty))
            Text(!hasKey ? "Signed out. Sign in again, or paste a sessionKey."
                 : expired ? "Session expired. Sign in again, or paste a new sessionKey." : "Blank keeps the saved key.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
        }
    }

    /// The label rule or a clash with another account (case-insensitive), as you type.
    private var renameProblem: String? {
        AccountRegistry.labelProblem(newLabel.trimmed, existing: vm.accountLabels, except: label).map(refusal)
    }

    private var renameRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                TextField("Label", text: $newLabel) // streamer: notname — the label the user is typing
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 220)
                Button("Rename") { rename() }
                    .disabled(newLabel.trimmed == label || newLabel.trimmed.isEmpty || renameProblem != nil)
                Spacer()
            }
            if let renameProblem { FormNote(text: renameProblem, isError: true) }
        }
    }

    private var endRow: some View {
        HStack {
            Button(hasKey || KeychainStore.accounts.anythingToSignOut(label) ? "Sign Out" : "Signed Out",
                   role: .destructive) { confirmingSignOut = true }
                .disabled(!(hasKey || KeychainStore.accounts.anythingToSignOut(label)))
            Spacer()
            Button("Remove Account…", role: .destructive) { confirmingRemove = true }
        }
    }

    private func show(_ text: String, error: Bool) {
        note = text
        noteIsError = error
    }

    /// Sign In Again / Replace Sign-In: what the window captures is saved to this account at once.
    private func signIn() {
        Task {
            guard case .signedIn(let c) = await SignInWindowController.shared.run(account: label) else { return }
            sessionKey = c.sessionKey
            cfClearance = c.cfClearance ?? ""
            save()
        }
    }

    private func save() {
        let key = sessionKey.trimmed
        let cf = cfClearance.trimmed
        do {
            try vm.saveCredentials(label, sessionKey: key.isEmpty ? nil : key, cfClearance: cf.isEmpty ? nil : cf)
            sessionKey = ""
            cfClearance = ""
            show(isActive ? "Saved. Sanduhr is fetching with the new values." : "Saved.", error: false)
        } catch {
            show(refusal(error), error: true)
        }
    }

    private func rename() {
        let new = newLabel.trimmed
        do {
            try vm.renameAccount(label, to: new)
            onRenamed(new)
        } catch {
            show(refusal(error), error: true)
        }
    }

    private func signOut() {
        let result = vm.signOut(account: label)
        sessionKey = ""
        cfClearance = ""
        show(result.succeeded
             ? "Signed out. Sign in again, or paste a sessionKey."
             : "Signed out, but \(result.failures.count) item(s) could not be removed. See Console.",
             error: !result.succeeded)
    }

    private func remove() {
        _ = vm.removeAccount(label)
    }
}

// MARK: - Add Account

private struct AddAccountForm: View {
    var vm: UsageViewModel
    /// Done: the new label, or nil for Cancel.
    var onDone: (String?) -> Void

    @State private var label = ""
    @State private var sessionKey = ""
    @State private var cfClearance = ""
    @State private var makeActive = true
    @State private var error: String?

    /// The label rule or a duplicate (case-insensitive, as the registry checks), as you type.
    private var labelProblem: String? {
        AccountRegistry.labelProblem(label.trimmed, existing: vm.accountLabels).map(refusal)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Add Account").font(.title3.weight(.semibold))
            VStack(alignment: .leading, spacing: 6) {
                Text("Label").font(.caption).foregroundStyle(.secondary)
                TextField("Work", text: $label) // streamer: notname — the label the user is typing
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 220)
                if let labelProblem { FormNote(text: labelProblem, isError: true) }
            }
            KeyFields(sessionKey: $sessionKey, cfClearance: $cfClearance, hasKey: false,
                      onSignIn: signIn)
            Toggle("Make it the active account", isOn: $makeActive)
            HStack {
                Button("Add Account") { add() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(label.trimmed.isEmpty || labelProblem != nil || sessionKey.trimmed.isEmpty)
                Button("Cancel") { onDone(nil) }
                Spacer()
            }
            if let error { FormNote(text: error, isError: true) }
        }
    }

    /// Sign In: with a usable label the account is added at once; otherwise the captured key waits
    /// in the (hidden) field for a name.
    private func signIn() {
        Task {
            let l = label.trimmed
            guard case .signedIn(let c) = await SignInWindowController.shared.run(account: l.isEmpty ? nil : l)
            else { return }
            sessionKey = c.sessionKey
            cfClearance = c.cfClearance ?? ""
            if l.isEmpty || labelProblem != nil {
                error = "Signed in. Give the account a label, then Add Account."
            } else {
                add()
            }
        }
    }

    private func add() {
        let l = label.trimmed
        let cf = cfClearance.trimmed
        do {
            try vm.addAccount(l, sessionKey: sessionKey.trimmed, cfClearance: cf.isEmpty ? nil : cf,
                              makeActive: makeActive)
            onDone(l)
        } catch {
            self.error = refusal(error)
        }
    }
}

// MARK: - No accounts yet

/// The signed-out form (item 72, slice 4): a Label first, so the first account can be named Work
/// (F17); Sign In to Claude… and Paste a Key Instead as on the welcome sheet; the key field with
/// plain Chrome and Safari help (F19) and cf_clearance behind "Seeing a Cloudflare error?"; then
/// the Data defaults the account will start with, read-only. Saving adds the account under the
/// label, as Add Account does, and the page turns into the list.
private struct FirstAccountForm: View {
    var vm: UsageViewModel
    var navigation: SettingsNavigation?
    @State private var label = SignedOut.defaultLabel
    @State private var sessionKey = ""
    @State private var cfClearance = ""
    @State private var pasting = false
    @State private var error: String?

    /// The label rule, as you type (no other account exists to clash with).
    private var labelProblem: String? {
        AccountRegistry.labelProblem(label.trimmed, existing: vm.accountLabels).map(refusal)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(SignedOut.intro)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                labelField
                HStack {
                    Button(SignedOut.pasteTitle) { pasting = true }
                        .disabled(pasting)
                    Button("Sign In to Claude…") { signIn() }
                        .keyboardShortcut(pasting ? nil : .defaultAction)
                        .disabled(labelProblem != nil)
                    Spacer()
                }
                if pasting { FirstKeyFields(sessionKey: $sessionKey, cfClearance: $cfClearance) }
                if pasting { saveRow }
                if let error { FormNote(text: error, isError: true) }
                Divider()
                DataDefaultsPreview(label: label)
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(.trailing, 12)
        }
        .onAppear { takePasteRequest() }
        // Paste a Key Instead again while the page already shows.
        .onChange(of: navigation?.pasteKey ?? false) { _, asked in if asked { takePasteRequest() } }
    }

    /// The welcome sheet's or the sign-in window's Paste a Key Instead: the key field shows.
    private func takePasteRequest() {
        guard navigation?.pasteKey == true else { return }
        navigation?.pasteKey = false
        pasting = true
    }

    private var labelField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Label").font(.caption).foregroundStyle(.secondary)
            TextField(SignedOut.defaultLabel, text: $label) // streamer: notname — the label the user is typing
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 220)
            if let labelProblem { FormNote(text: labelProblem, isError: true) }
        }
    }

    private var saveRow: some View {
        HStack {
            Button("Save") { save() }
                .keyboardShortcut(.defaultAction)
                .disabled(sessionKey.trimmed.isEmpty || labelProblem != nil)
            Spacer()
        }
    }

    private func signIn() {
        Task {
            let l = label.trimmed
            switch await SignInWindowController.shared.run(account: l.isEmpty ? nil : l) {
            case .signedIn(let c):
                sessionKey = c.sessionKey
                cfClearance = c.cfClearance ?? ""
                save()
            case .pasteInstead:
                pasting = true
            case .cancelled:
                break
            }
        }
    }

    private func save() {
        let cf = cfClearance.trimmed
        do {
            try vm.addAccount(label.trimmed, sessionKey: sessionKey.trimmed, cfClearance: cf.isEmpty ? nil : cf,
                              makeActive: true)
            sessionKey = ""
            cfClearance = ""
        } catch {
            self.error = refusal(error)
            // A key captured by Sign In stays in the field beside the refusal, to fix and Save.
            pasting = true
        }
    }
}

/// The first account's key field: the plain help, the dev-build caption and cf_clearance folded
/// behind "Seeing a Cloudflare error?".
private struct FirstKeyFields: View {
    @Binding var sessionKey: String
    @Binding var cfClearance: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("sessionKey").font(.caption).foregroundStyle(.secondary)
            SecureField("Paste the sessionKey cookie's value", text: $sessionKey)
                .textFieldStyle(.roundedBorder)
            StoreCaption()
            KeyHelp()
            DisclosureGroup(SignedOut.cloudflareTitle) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(SignedOut.cloudflareCaption)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    SecureField("cf_clearance", text: $cfClearance)
                        .textFieldStyle(.roundedBorder)
                }
                .padding(.top, 4)
            }
            .font(.caption)
        }
    }
}

/// "How do I find this?": the guide's plain steps for Chrome and Safari (F19), folded.
private struct KeyHelp: View {
    var body: some View {
        DisclosureGroup(SignedOut.keyHelpTitle) {
            VStack(alignment: .leading, spacing: 8) {
                KeySteps(browser: "Chrome", steps: SignedOut.chromeSteps)
                KeySteps(browser: "Safari", steps: SignedOut.safariSteps)
            }
            .padding(.top, 4)
        }
        .font(.caption)
    }
}

private struct KeySteps: View {
    let browser: String
    let steps: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(browser).font(.caption.weight(.semibold))
            ForEach(Array(steps.enumerated()), id: \.offset) { item in
                Text("\(item.offset + 1). \(item.element)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Under a key field on a dev build only (F29): dev builds keep keys in a file on purpose.
private struct StoreCaption: View {
    var body: some View {
        if let text = SignedOut.storeCaption(KeychainStore.kind) {
            Text(text)
                .font(.caption2)
                .foregroundStyle(Color.hex("fb923c"))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The Data section before sign-in (F17), read-only: what the account will start with.
private struct DataDefaultsPreview: View {
    // streamer: notname — the label only keys the defaults lookup; no row shows it
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Data").font(.headline)
            ForEach(SignedOut.dataPreview(label: label, in: KeychainStore.accounts.defaults), id: \.name) { row in
                LabeledContent(row.name, value: row.value)
            }
            Text(SignedOut.dataCaption)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Demo mode

/// What the demo Accounts page draws: the sample accounts and the Follow switch the real page
/// shows from two accounts on. Pure, so a test pins it.
enum DemoAccountsLayout {
    static var labels: [String] { DemoMode.accounts }
    static var showsFollow: Bool { labels.count > 1 }
}

/// Demo mode (slice 4): the real Accounts layout over the sample accounts. Every account action
/// is inert: the detail pane and the buttons ignore clicks, the Follow switch is a local state
/// that never reaches the view model, and the Data section (which reads real folders) is left out.
private struct DemoAccounts: View {
    var vm: UsageViewModel
    @State private var selection: String?
    @State private var follow = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Demo mode: sample accounts with made-up numbers. Your own accounts are back when demo mode is off; nothing here changes them.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: 16) {
                list.frame(width: 190)
                detail
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .allowsHitTesting(false)
            }
            if DemoAccountsLayout.showsFollow {
                Divider()
                VStack(alignment: .leading, spacing: 4) {
                    Toggle("Follow the account I'm using", isOn: $follow)
                        .allowsHitTesting(false)
                    Text("Every 15 minutes Sanduhr checks your other signed-in accounts and switches to the one whose session meter is climbing, when the active one is idle. Switching by hand pauses it for up to 3 hours.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .onAppear { selection = selection ?? vm.activeAccount }
    }

    /// Picking a row only changes which account the pane shows; the active account stays.
    private var list: some View {
        VStack(alignment: .leading, spacing: 8) {
            List(DemoAccountsLayout.labels, id: \.self, selection: $selection) { label in
                AccountRow(label: label, active: label == vm.activeAccount, signedIn: true,
                           plan: DemoMode.plan(for: label)).tag(label)
            }
            .frame(height: 180)
            Button("Add Account…") {}.allowsHitTesting(false)
        }
    }

    @ViewBuilder private var detail: some View {
        let label = selection ?? vm.activeAccount ?? DemoMode.active
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                AccountName(label).font(.title3.weight(.semibold)) // streamer: masked — demo account name, masked like the real page
                if let plan = AccountPlans.caption(DemoMode.plan(for: label)) {
                    Text(plan).font(.caption).foregroundStyle(.secondary)
                }
                if label == vm.activeAccount { AccountPill.active }
                AccountPill.status(hasKey: true, expired: false)
                Spacer()
                if label != vm.activeAccount { Button("Make Active") {} }
            }
            DisclosureGroup("Change Sign-In") { EmptyView() }
            Divider()
            HStack {
                TextField("Label", text: .constant(label)).textFieldStyle(.roundedBorder).frame(maxWidth: 220) // streamer: demo — a made-up demo label, read-only
                Button("Rename") {}.disabled(true)
                Spacer()
            }
            Divider()
            HStack {
                Button("Sign Out", role: .destructive) {}
                Spacer()
                Button("Remove Account…", role: .destructive) {}
            }
        }
    }
}
