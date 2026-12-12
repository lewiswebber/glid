//
//  ICloudBackupManager.swift
//  Glid
//

import Foundation
import Observation

extension Date {
    /// When a backup was made, with the time so two on the same day can be told apart: "6 Dec, 14:48", with the year when it isn't this year's
    /// ("6 Dec 2025, 14:48"). The day and month are in the order of the phone's region; the time is after a comma, not "at".
    var backupStamp: String {
        let sameYear = Calendar.current.isDate(self, equalTo: .now, toGranularity: .year)
        let day = sameYear
            ? formatted(.dateTime.day().month(.abbreviated))
            : formatted(.dateTime.day().month(.abbreviated).year())
        return "\(day), \(formatted(.dateTime.hour().minute()))"
    }
}

/// Where the backup key is kept: the Keychain with real wallets, memory with the mock.
protocol BackupKeyKeeping {
    func key() -> BackupCrypto.Key?
    func save(_ key: BackupCrypto.Key) throws
    func delete()
}

/// The Keychain's (`KeyStore.saveBackupKey`): this device only, never synced or backed up.
struct KeychainBackupKeyKeeper: BackupKeyKeeping {
    func key() -> BackupCrypto.Key? { (try? KeyStore.backupKey()) ?? nil }
    func save(_ key: BackupCrypto.Key) throws { try KeyStore.saveBackupKey(key) }
    func delete() { try? KeyStore.deleteBackupKey() }
}

/// For the mock and for tests: held for as long as the app runs.
final class MemoryBackupKeyKeeper: BackupKeyKeeping {
    private var stored: BackupCrypto.Key?
    init(_ key: BackupCrypto.Key? = nil) { stored = key }
    func key() -> BackupCrypto.Key? { stored }
    func save(_ key: BackupCrypto.Key) throws { stored = key }
    func delete() { stored = nil }
}

/// What the manager reads from the wallets, and tells them: given, so a test needn't have real ones.
struct BackupSource {
    var wallets: () -> [Wallet]
    /// A wallet's words, read from where they are kept: only ever asked once the person is approved (`isApproved`).
    var secret: (Wallet) -> RecoverySecret?
    var currencyCode: () -> String?
    /// Tells the wallets they are in the backup as of this date (nil: they no longer are).
    var markBackedUp: ([Wallet], Date?) -> Void
    /// Whether the person has been approved on this phone: the app isn't locked (Face ID, Touch ID or the PIN got them in). The mock has
    /// nothing to approve.
    var isApproved: () -> Bool
    /// Whether the phone has no connection (the mock has nothing to reach).
    var isOffline: () -> Bool

    static var live: BackupSource {
        BackupSource(
            wallets: { WalletStore.shared.wallets },
            secret: { WalletStore.shared.recoverySecret(of: $0) },
            currencyCode: { UserDefaults.standard.string(forKey: Currency.storageKey) },
            markBackedUp: { WalletStore.shared.noteBackedUp($0, at: $1) },
            isApproved: { !AppLock.isEnforced || !AppLock.shared.isLocked },
            isOffline: { DevSettings.dataSource == .live && NetworkMonitor.shared.isOffline }
        )
    }
}

/// The one iCloud backup: all the wallets, their looks and the display currency, encrypted with one password the person chose.
///
/// Once it is on, the backup keeps itself up to date: a new wallet, a rename, a new look or a removal is saved to iCloud by itself, as
/// soon as the app is unlocked (so the person has been approved with Face ID, Touch ID or the PIN). For that the phone keeps a key made
/// from the password (`BackupCrypto.Key`, in the Keychain, this device only), never the password itself, which nothing can show or get
/// back. A wallet removed from the phone stays in the backup, marked as removed, until the person deletes it from there.
///
/// Everything the backup holds, names included, is encrypted. The update is made from what is in iCloud (a wallet only another phone
/// knows is kept) and refused if iCloud changed meanwhile (`BackupStoreError.conflict`), so two phones don't overwrite each other.
@MainActor
@Observable
final class ICloudBackupManager {
    static let shared = ICloudBackupManager()

    /// Whether a backup is on: made on this phone, or continued from another. It is what the update runs for.
    private(set) var isOn: Bool
    /// When the backup was last saved, or nil if never.
    private(set) var lastBackup: Date?
    private(set) var isSaving = false
    /// Why the last update didn't go through, if it didn't. It tries again at the next chance.
    private(set) var problem: BackupStoreError?
    /// Whether something changed since the last save, which is saved when it can be. Kept, so a change made offline isn't forgotten.
    private(set) var hasUnsavedChanges: Bool

    @ObservationIgnored private let storeProvider: () -> ICloudBackupStore
    @ObservationIgnored private let keeper: BackupKeyKeeping
    @ObservationIgnored private let source: BackupSource
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let keySettings: BackupCrypto.KeySettings
    /// The contacts this phone keeps, merged with the ones in iCloud (the wallets' backup holds them too).
    @ObservationIgnored private let contacts: () -> ContactStore
    /// Counts changes, so one made while a save is under way is saved too.
    @ObservationIgnored private var changeCount = 0
    /// Whether a change to the contacts waits to be merged into iCloud (kept, like `hasUnsavedChanges`), and whether that is going on now.
    private(set) var hasUnsyncedContacts: Bool
    @ObservationIgnored private(set) var isSyncingContacts = false
    @ObservationIgnored private var contactChangeCount = 0
    /// When the contacts were last merged with iCloud's: they are looked at again at the next chance after `contactsRefreshInterval`.
    @ObservationIgnored private var lastContactsSync: Date?
    private let contactsRefreshInterval: TimeInterval = 30

    private var store: ICloudBackupStore { storeProvider() }

    init(
        store: (() -> ICloudBackupStore)? = nil,
        keeper: BackupKeyKeeping? = nil,
        source: BackupSource? = nil,
        defaults: UserDefaults? = nil,
        keySettings: BackupCrypto.KeySettings? = nil,
        contacts: (() -> ContactStore)? = nil
    ) {
        let isMock = DevSettings.dataSource == .mock
        // The shared one, with nothing given: the mock's phone keeps nothing between launches, and starts with a backup.
        let isMockPhone = isMock && keeper == nil && source == nil && defaults == nil
        let keeper = keeper ?? (isMock ? MemoryBackupKeyKeeper() : KeychainBackupKeyKeeper())
        let defaults = defaults ?? (isMock ? Self.freshMockDefaults() : .standard)
        self.storeProvider = store ?? { ICloudBackups.store }
        self.keeper = keeper
        self.source = source ?? .live
        self.defaults = defaults
        self.contacts = contacts ?? { ContactStore.shared }
        // The mock's key is cheap to make, so its screens don't wait; a real one is slow on purpose.
        self.keySettings = keySettings ?? (isMock ? .light : .moderate)

        // A key still in the Keychain from before the app was installed again means the backup is continued from here.
        isOn = defaults.object(forKey: Keys.isOn) as? Bool ?? (keeper.key() != nil)
        lastBackup = defaults.object(forKey: Keys.lastBackup) as? Date
        hasUnsavedChanges = defaults.bool(forKey: Keys.hasUnsavedChanges)
        hasUnsyncedContacts = defaults.bool(forKey: Keys.hasUnsyncedContacts)

        if isMockPhone { startMockBackedUp() }
    }

    private static func freshMockDefaults() -> UserDefaults {
        let name = "cash.glid.mock-backup"
        UserDefaults().removePersistentDomain(forName: name)
        return UserDefaults(suiteName: name) ?? .standard
    }

    private enum Keys {
        private static var suffix: String { "." + DevSettings.network.rawValue }
        static var isOn: String { "iCloudBackup.isOn" + suffix }
        static var lastBackup: String { "iCloudBackup.last" + suffix }
        static var hasUnsavedChanges: String { "iCloudBackup.unsaved" + suffix }
        static var removed: String { "iCloudBackup.removed" + suffix }
        static var hasUnsyncedContacts: String { "iCloudBackup.unsyncedContacts" + suffix }
    }

    /// The mock's phone starts with a backup on, made on the sample's date, so its screens show one.
    private func startMockBackedUp() {
        guard DevSettings.iCloudHasBackups, let key = try? BackupCrypto.makeKey(password: ICloudBackup.samplePassword, settings: keySettings) else {
            return
        }
        try? keeper.save(key)
        isOn = true
        lastBackup = ICloudBackup.sampleDate
    }

    // MARK: - What the person sees

    /// "Last backup: 6 Dec 2026", or "Not backed up".
    var statusText: String {
        guard isOn, let lastBackup else { return String(localized: "Not backed up") }
        return String(localized: "Last backup: \(lastBackup.backupStamp)")
    }

    /// What a toast says once the backup has been brought up to date by the person (Back up now, or the new password typed).
    static var upToDateMessage: String { String(localized: "Your iCloud backup is now up to date") }

    /// Whether iCloud can't be updated and the person should know: the last update failed and there is something to save.
    var needsAttention: BackupStoreError? {
        guard isOn, hasUnsavedChanges, let problem else { return nil }
        switch problem {
        case .noAccount, .restricted, .storageFull: return problem
        // The rest mend themselves (no connection, a busy service, a clash with another phone): the change waits on the phone and is saved later.
        // A changed password isn't said on the page: it asks for the new one instead (`needsNewPassword`).
        case .temporarilyUnavailable, .offline, .busy, .conflict, .otherPassword, .failed, .passwordChanged, .deletedElsewhere: return nil
        }
    }

    /// Whether the backup got another password on another phone, so this phone can't update it until it is given the new one
    /// (`resumeBackup(password:)`), whether or not it has changes waiting.
    var needsNewPassword: Bool { isOn && problem == .passwordChanged }

    /// Looks at the backup in iCloud, which a phone with nothing to save would never do: whether it is still there (if it isn't, it was turned
    /// off on another phone, and this phone stops keeping one: `forgetBackup`) and whether this phone's key still opens it, which it doesn't once
    /// another phone has chosen a new password (`problem` becomes `.passwordChanged`, and is cleared again if it opens). Says nothing and does
    /// nothing when it can't look (offline, locked, something else going on).
    func checkBackup() async {
        guard isOn, !isSaving, !source.isOffline(), source.isApproved(), let key = keeper.key() else { return }
        let existing: WalletsBackup?
        do { existing = try await store.walletsBackup() } catch { return }
        // Gone: it was turned off on another phone.
        guard let existing else {
            forgetBackup()
            return
        }
        do {
            _ = try await contents(of: existing, key: key)
            if problem == .passwordChanged { problem = nil }
        } catch BackupStoreError.passwordChanged {
            problem = .passwordChanged
        } catch {
            return
        }
    }

    // MARK: - Turning it on

    /// Makes the backup with `password`: every wallet on the phone, and `extra` (a wallet being made, which isn't on the phone yet). A
    /// backup already in iCloud is continued if the password opens it, and never written over if it doesn't (`BackupStoreError.otherPassword`).
    /// Throws a `BackupStoreError`.
    func turnOn(password: String, extra: [BackupContents.Entry] = []) async throws {
        do {
            let existing = try await store.walletsBackup()
            let key: BackupCrypto.Key
            var existingContents: BackupContents?
            if let existing, let payload = existing.payload {
                // Its own salt, so the same password goes on opening it.
                let derived = try await Task.detached {
                    try BackupCrypto.key(password: password, for: payload)
                }.value
                do {
                    existingContents = try await BackupService.open(payload, key: derived)
                } catch BackupCrypto.Failure.wrongPasswordOrDamaged {
                    throw BackupStoreError.otherPassword
                }
                key = derived
            } else {
                key = try await Task.detached { [keySettings] in try BackupCrypto.makeKey(password: password, settings: keySettings) }.value
            }
            let saved = try await save(key: key, existing: existing, existingContents: existingContents, extra: extra)
            try keep(key)
            finishTurningOn(saved)
        } catch {
            throw BackupStoreError(error)
        }
    }

    /// Takes a key made from a backup that was opened with its password (a restore), so it is continued from this phone. Saved once the
    /// restored wallets are here.
    func continueBackup(with key: BackupCrypto.Key) throws {
        try keep(key)
        isOn = true
        defaults.set(true, forKey: Keys.isOn)
        noteChange()
    }

    /// Goes on with a backup whose password was changed on another phone, once the person has typed the new one: the key it makes for the
    /// backup in iCloud (with the salt in the backup, so the other phone's key and this one are the same) opens it, and is kept in place of the
    /// old. What was waiting is saved. Throws `BackupCrypto.Failure.wrongPasswordOrDamaged` for another password, or a `BackupStoreError`.
    func resumeBackup(password: String) async throws {
        guard let opened = try await open(password: password) else { throw BackupStoreError.failed }
        try keep(opened.key)
        problem = nil
        noteChange()
    }

    private func keep(_ key: BackupCrypto.Key) throws {
        do {
            try keeper.save(key)
        } catch {
            throw BackupStoreError.failed
        }
    }

    private func finishTurningOn(_ saved: WalletsBackup) {
        isOn = true
        defaults.set(true, forKey: Keys.isOn)
        problem = nil
        record(saved)
        // The contacts on this phone and the ones in iCloud (from before, or another phone) are merged.
        noteContactsChanged()
    }

    // MARK: - Keeping it up to date

    /// Notes that something in the backup changed (a wallet made, renamed or given a new look, the currency) and saves it if it can be now.
    func noteChange() {
        guard isOn else { return }
        changeCount += 1
        setUnsaved(true)
        Task { await saveIfPossible() }
    }

    /// Notes that a wallet was removed from the phone: it stays in the backup, marked as removed.
    func noteRemoved(walletID: String) {
        guard isOn else { return }
        var removed = Set(defaults.stringArray(forKey: Keys.removed) ?? [])
        removed.insert(walletID)
        defaults.set(Array(removed), forKey: Keys.removed)
        noteChange()
    }

    /// Saves what is waiting, if the person is approved, the phone has a connection and nothing else is being saved. Called when something
    /// changes and when it could be done now: the app unlocked, a refresh, the phone online again. Says nothing: what couldn't be saved
    /// stays waiting (`hasUnsavedChanges`, `problem`).
    func saveIfPossible() async {
        guard isOn, !isSaving, source.isApproved(), !source.isOffline() else { return }
        if hasUnsavedChanges {
            do {
                try await update()
            } catch BackupStoreError.deletedElsewhere {
                // Already let go of: the backup is off, so there is nothing to say.
                return
            } catch {
                problem = BackupStoreError(error)
            }
        }
        // The contacts: when one changed, and otherwise now and then, so another phone's changes come in.
        if hasUnsyncedContacts || lastContactsSync.map({ Date.now.timeIntervalSince($0) > contactsRefreshInterval }) ?? true {
            await syncContacts()
        }
    }

    /// Saves now, whatever is waiting: for "Back up now". `extra` is a wallet that is being made and isn't on the phone yet, which is put in
    /// the backup too. Throws a `BackupStoreError`.
    func backUpNow(including extra: [BackupContents.Entry] = []) async throws {
        guard isOn else { return }
        if source.isOffline() { throw BackupStoreError.offline }
        // One save at a time: this waits for one that is under way, which may be the very change being asked about.
        while isSaving { try? await Task.sleep(for: .milliseconds(100)) }
        changeCount += 1
        setUnsaved(true)
        do {
            try await update(extra: extra)
        } catch {
            let failure = BackupStoreError(error)
            problem = failure
            throw failure
        }
    }

    /// One update: the backup as it is in iCloud, with the wallets as they are now. Tried again from what iCloud holds if it changed meanwhile.
    private func update(extra: [BackupContents.Entry] = []) async throws {
        guard let key = keeper.key() else { throw BackupStoreError.failed }
        isSaving = true
        defer { isSaving = false }
        var attempts = 0
        while true {
            let startedAt = changeCount
            let existing = try await store.walletsBackup()
            // The backup isn't in iCloud any more: it was turned off on another phone, which deletes it. That is respected, not undone by
            // making it again from here: this phone stops keeping one too.
            if existing == nil {
                forgetBackup()
                throw BackupStoreError.deletedElsewhere
            }
            let existingContents = try await contents(of: existing, key: key)
            do {
                let saved = try await save(key: key, existing: existing, existingContents: existingContents, extra: extra)
                problem = nil
                record(saved, clearsChangesMade: startedAt)
                return
            } catch BackupStoreError.conflict where attempts < 2 {
                attempts += 1
            }
        }
    }

    /// Seals the contents (what is in iCloud, with the wallets as they are) and saves them, replacing `existing`. Marks the wallets in it.
    private func save(
        key: BackupCrypto.Key,
        existing: WalletsBackup?,
        existingContents: BackupContents?,
        extra: [BackupContents.Entry]
    ) async throws -> WalletsBackup {
        let wallets = source.wallets()
        var entries: [BackupContents.Entry] = []
        var included: [Wallet] = []
        for wallet in wallets {
            // A wallet whose words can't be read now is left as the backup has it, and tried again at the next update.
            guard let secret = source.secret(wallet) else { continue }
            let look = WalletAppearance(of: wallet)
            entries.append(
                BackupContents.Entry(
                    id: wallet.id,
                    name: wallet.name,
                    phrase: secret.phrase.words.joined(separator: " "),
                    passphrase: secret.passphrase,
                    scheme: secret.scheme,
                    themeID: look.themeID,
                    variantID: look.variantID
                )
            )
            included.append(wallet)
        }
        let removed = Set(defaults.stringArray(forKey: Keys.removed) ?? [])
        let localIDs = Set(entries.map(\.id))
        entries += extra.filter { !localIDs.contains($0.id) }
        let contents = BackupContents.updated(
            existingContents, local: entries, removedIDs: removed, currencyCode: source.currencyCode()
        )
        let payload = try await BackupService.seal(contents, key: key)
        let saved = try await store.saveWalletsBackup(payload: payload, replacing: existing?.revision)
        source.markBackedUp(included, saved.date)
        // Told, so they aren't told again; the ones kept for other phones' wallets stay.
        defaults.set(Array(removed.subtracting(localIDs)), forKey: Keys.removed)
        return saved
    }

    /// What the backup in iCloud holds, opened with the key. The mock's sample holds nothing to open: its wallets are given as they are.
    private func contents(of backup: WalletsBackup?, key: BackupCrypto.Key) async throws -> BackupContents? {
        guard let backup else { return nil }
        guard let payload = backup.payload else { return DevSettings.dataSource == .mock ? BackupContents.samples : nil }
        do {
            return try await BackupService.open(payload, key: key)
        } catch BackupCrypto.Failure.wrongPasswordOrDamaged {
            throw BackupStoreError.passwordChanged
        }
    }

    private func record(_ saved: WalletsBackup, clearsChangesMade count: Int? = nil) {
        lastBackup = saved.date
        defaults.set(saved.date, forKey: Keys.lastBackup)
        // Something changed while it was being saved: that is saved next.
        if let count, count != changeCount {
            setUnsaved(true)
            Task { await saveIfPossible() }
        } else {
            setUnsaved(false)
        }
    }

    private func setUnsaved(_ value: Bool) {
        hasUnsavedChanges = value
        defaults.set(value, forKey: Keys.hasUnsavedChanges)
    }

    // MARK: - The contacts

    /// Notes that a contact was added, changed or deleted on this phone (`ContactStore` says so) and merges them into iCloud if it can be now.
    func noteContactsChanged() {
        guard isOn else { return }
        contactChangeCount += 1
        setUnsyncedContacts(true)
        Task { await saveIfPossible() }
    }

    /// Merges the contacts with iCloud's: what this phone has and what the backup has are put together (`ContactsBackup.merged`), so a contact added
    /// on another phone comes in and one added here goes up, and neither replaces the other. The record is the contacts sealed with the backup's key.
    /// Says nothing: what couldn't be done is tried again at the next chance. Also asked for when the contacts page opens (`force`).
    func syncContacts() async {
        guard isOn, !isSyncingContacts, source.isApproved(), !source.isOffline(), let key = keeper.key() else { return }
        isSyncingContacts = true
        defer { isSyncingContacts = false }
        var attempts = 0
        while true {
            let startedAt = contactChangeCount
            do {
                // The backup is gone: it was turned off on another phone, and this phone stops keeping one, without making the contacts again.
                guard let wallets = try await store.walletsBackup() else {
                    forgetBackup()
                    return
                }
                let existing = try await store.contactsBackup()
                var remote: ContactsBackup?
                if let payload = existing?.payload {
                    do {
                        remote = try await BackupService.openContacts(payload, key: key)
                    } catch BackupCrypto.Failure.wrongPasswordOrDamaged {
                        // Either the password was changed on another phone (the wallets don't open with this key either: this phone asks for the
                        // new one, as it does when it saves the wallets), or the record was left sealed with an old key by a password change that
                        // couldn't seal it again: it opens with nothing, and is replaced.
                        do {
                            _ = try await contents(of: wallets, key: key)
                        } catch BackupStoreError.passwordChanged {
                            problem = .passwordChanged
                            return
                        }
                        remote = nil
                    }
                }
                // Nothing is awaited from here to the merge: a change made meanwhile is in the copy that is merged, or waits for the next time.
                let store = contacts()
                let merged = ContactsBackup.merged(local: store.snapshot, remote: remote)
                store.applySynced(merged)
                if merged != remote, !(remote == nil && merged.isEmpty) {
                    let payload = try await BackupService.seal(merged, key: key)
                    _ = try await self.store.saveContactsBackup(payload: payload, replacing: existing?.revision)
                }
                lastContactsSync = .now
                if startedAt == contactChangeCount {
                    setUnsyncedContacts(false)
                } else {
                    // Changed while it was under way: merged again.
                    continue
                }
                return
            } catch BackupStoreError.conflict where attempts < 2 {
                attempts += 1
            } catch {
                // Not now (no connection, iCloud busy): what was merged here and isn't in iCloud yet is tried again at the next chance.
                setUnsyncedContacts(true)
                return
            }
        }
    }

    /// The contacts sealed with a new password's key, after the backup was made again with it: merged with what iCloud holds (read with the old key,
    /// if it still opens it). If that can't be done now, it is done at the next sync (a record left under the old key is replaced then).
    private func resealContacts(readingWith oldKey: BackupCrypto.Key?, sealingWith newKey: BackupCrypto.Key) async {
        let store = contacts()
        do {
            let existing = try await self.store.contactsBackup()
            var remote: ContactsBackup?
            if let payload = existing?.payload, let oldKey { remote = try? await BackupService.openContacts(payload, key: oldKey) }
            let merged = ContactsBackup.merged(local: store.snapshot, remote: remote)
            store.applySynced(merged)
            if existing != nil || !merged.isEmpty {
                let payload = try await BackupService.seal(merged, key: newKey)
                _ = try await self.store.saveContactsBackup(payload: payload, replacing: existing?.revision)
            }
            lastContactsSync = .now
        } catch {
            setUnsyncedContacts(true)
        }
    }

    private func setUnsyncedContacts(_ value: Bool) {
        hasUnsyncedContacts = value
        defaults.set(value, forKey: Keys.hasUnsyncedContacts)
    }

    // MARK: - Looking at it, changing it

    /// What the backup holds now, or nil if there is none. Throws a `BackupStoreError`.
    func currentContents() async throws -> BackupContents? {
        guard isOn, let key = keeper.key() else { return nil }
        do {
            return try await contents(of: try await store.walletsBackup(), key: key)
        } catch {
            throw BackupStoreError(error)
        }
    }

    /// When the backup in iCloud was made, if there is one, whether or not this phone keeps it up to date. Nil when there is none, or it can't be reached.
    func backupDateInICloud() async -> Date? {
        (try? await store.walletsBackup())?.date
    }

    /// Deletes wallets that were removed from the phone out of the backup, for good: they can't be brought back from it after this. Throws a
    /// `BackupStoreError`.
    func deleteFromBackup(_ ids: Set<String>) async throws {
        guard let key = keeper.key() else { throw BackupStoreError.failed }
        do {
            var attempts = 0
            while true {
                let existing = try await store.walletsBackup()
                guard let existingContents = try await contents(of: existing, key: key) else { return }
                let payload = try await BackupService.seal(existingContents.deleting(ids), key: key)
                do {
                    record(try await store.saveWalletsBackup(payload: payload, replacing: existing?.revision), clearsChangesMade: nil)
                    return
                } catch BackupStoreError.conflict where attempts < 2 {
                    attempts += 1
                }
            }
        } catch {
            throw BackupStoreError(error)
        }
    }

    /// Chooses a new password: the backup is made again with a key from it, so the old password no longer opens it. It needs no old password,
    /// as the approval is the person's. Throws a `BackupStoreError`.
    func changePassword(to password: String) async throws {
        guard isOn else { return }
        do {
            let key = try await Task.detached { [keySettings] in try BackupCrypto.makeKey(password: password, settings: keySettings) }.value
            let existing = try await store.walletsBackup()
            // What the old key opens is kept (wallets of other phones, removed ones); if it opens nothing (it was changed elsewhere), the
            // backup starts again from this phone's wallets.
            let oldContents: BackupContents?
            if let oldKey = keeper.key() {
                oldContents = try? await contents(of: existing, key: oldKey)
            } else {
                oldContents = nil
            }
            let saved = try await save(key: key, existing: existing, existingContents: oldContents, extra: [])
            let oldKey = keeper.key()
            try keep(key)
            problem = nil
            record(saved, clearsChangesMade: nil)
            await resealContacts(readingWith: oldKey, sealingWith: key)
        } catch {
            throw BackupStoreError(error)
        }
    }

    /// Turns the backup off and deletes it from iCloud, with every wallet and contact in it. The wallets on the phone stay. Throws a `BackupStoreError`.
    func turnOff() async throws {
        do {
            try await store.deleteContactsBackup()
            try await store.deleteWalletsBackup()
        } catch {
            throw BackupStoreError(error)
        }
        forgetBackup()
    }

    /// This phone stops keeping a backup: its key, its dates and what was waiting are let go of, and its wallets say they aren't backed up. What
    /// is in iCloud is not touched (it is deleted already, or by `turnOff`).
    private func forgetBackup() {
        keeper.delete()
        isOn = false
        lastBackup = nil
        hasUnsavedChanges = false
        problem = nil
        hasUnsyncedContacts = false
        lastContactsSync = nil
        for key in [Keys.isOn, Keys.lastBackup, Keys.hasUnsavedChanges, Keys.removed, Keys.hasUnsyncedContacts] { defaults.removeObject(forKey: key) }
        source.markBackedUp(source.wallets(), nil)
    }

    // MARK: - Restoring

    /// Puts the display currency a restored backup held on this phone, unless the person has chosen one here already or the code isn't a
    /// currency this version can show: a restore on a new phone then looks as the old one did.
    nonisolated static func applyDisplayCurrency(_ code: String?, to defaults: UserDefaults = .standard) {
        guard let code, Currency.supportedCodes.contains(code), defaults.string(forKey: Currency.storageKey) == nil else { return }
        defaults.set(code, forKey: Currency.storageKey)
    }

    /// What a backup held, and the key to go on updating it with.
    struct Opened {
        let contents: BackupContents
        let key: BackupCrypto.Key
    }

    /// The backup in iCloud, opened with `password`, or nil when there is no backup. Throws a `BackupCrypto.Failure` (`wrongPasswordOrDamaged`
    /// when the password is wrong or the backup damaged, which can't be told apart; `unsupported` when a newer Glid made it) or a
    /// `BackupStoreError`.
    func open(password: String) async throws -> Opened? {
        let backup: WalletsBackup?
        do {
            backup = try await store.walletsBackup()
        } catch {
            throw BackupStoreError(error)
        }
        guard let backup else { return nil }
        guard let payload = backup.payload else {
            // The mock's sample: any password opens it, as `DevSettings.acceptsAnyBackupPassword` says (or the sample's own).
            guard DevSettings.dataSource == .mock, DevSettings.acceptsAnyBackupPassword || password == ICloudBackup.samplePassword else {
                throw BackupCrypto.Failure.wrongPasswordOrDamaged
            }
            let key = try await Task.detached { [keySettings] in try BackupCrypto.makeKey(password: password, settings: keySettings) }.value
            return Opened(contents: .samples, key: key)
        }
        let key = try await Task.detached { try BackupCrypto.key(password: password, for: payload) }.value
        return Opened(contents: try await BackupService.open(payload, key: key), key: key)
    }
}
