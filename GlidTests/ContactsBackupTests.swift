//
//  ContactsBackupTests.swift
//  GlidTests
//

import Foundation
import Testing
@testable import Glid

/// The contacts in the iCloud backup: how two phones' copies are merged (the same on both, so they agree), and the manager keeping them through
/// the real encryption (with a cheap key) and a store that keeps everything in memory.
@MainActor
struct ContactsBackupTests {
    private static let addresses: [String] = DevSettings.dataSource == .live
        ? ["tb1qw508d6qejxtdg4y5r3zarvary0c5xw7kxpjzsx", "tb1qrp33g0q5c5txsp9arysrx4k6zdkfs4nce4xj0gdcccefvpysxf3q0sl5k7"]
        : ["bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4", "bc1qar0srrr7xfkvy5l643lydnw9re59gtzzwf5mdq"]
    private static let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func contact(_ id: String, _ name: String, address: Int, at seconds: Double) -> Contact {
        Contact(id: id, name: name, address: Self.addresses[address], updatedAt: Date(timeIntervalSince1970: 1_800_000_000 + seconds))
    }

    private func backup(_ contacts: [Contact], removed: [ContactRemoval] = []) -> ContactsBackup {
        ContactsBackup(contacts: contacts, removed: removed)
    }

    // MARK: - The merge

    @Test func contactsOnEitherPhoneAreKept() {
        let local = backup([contact("a", "Ann", address: 0, at: 1)])
        let remote = backup([contact("b", "Bob", address: 1, at: 2)])
        let merged = ContactsBackup.merged(local: local, remote: remote, now: Self.now)
        #expect(merged.contacts.map(\.name) == ["Ann", "Bob"])
    }

    @Test func theLaterChangeWins() {
        let local = backup([contact("a", "Ann", address: 0, at: 5)])
        let remote = backup([contact("a", "Anna", address: 0, at: 9)])
        #expect(ContactsBackup.merged(local: local, remote: remote, now: Self.now).contacts.map(\.name) == ["Anna"])
        #expect(ContactsBackup.merged(local: remote, remote: local, now: Self.now).contacts.map(\.name) == ["Anna"])
    }

    @Test func aContactWithNoDateLosesToAChange() {
        let old = Contact(id: "a", name: "Ann", address: Self.addresses[0])
        let changed = contact("a", "Anna", address: 0, at: 1)
        #expect(ContactsBackup.merged(local: backup([old]), remote: backup([changed]), now: Self.now).contacts.first?.name == "Anna")
    }

    @Test func aDeletedContactStaysDeletedOnTheOtherPhone() {
        let deleted = ContactRemoval(id: "a", removedAt: Date(timeIntervalSince1970: 1_800_000_010))
        let local = backup([], removed: [deleted])
        let remote = backup([contact("a", "Ann", address: 0, at: 1)])
        let merged = ContactsBackup.merged(local: local, remote: remote, now: Self.now)
        #expect(merged.contacts.isEmpty)
        #expect(merged.removed == [deleted])
        #expect(ContactsBackup.merged(local: remote, remote: local, now: Self.now) == merged)
    }

    @Test func aContactChangedAfterItWasDeletedIsKept() {
        let deleted = ContactRemoval(id: "a", removedAt: Date(timeIntervalSince1970: 1_800_000_005))
        let merged = ContactsBackup.merged(
            local: backup([], removed: [deleted]), remote: backup([contact("a", "Ann", address: 0, at: 9)]), now: Self.now
        )
        #expect(merged.contacts.map(\.name) == ["Ann"])
        #expect(merged.removed.isEmpty)
    }

    @Test func twoPhonesThatAddedTheSameAddressHaveOneContactOnBoth() {
        let local = backup([contact("b", "Ann (phone)", address: 0, at: 1)])
        let remote = backup([contact("a", "Ann (other)", address: 0, at: 2)])
        let one = ContactsBackup.merged(local: local, remote: remote, now: Self.now)
        let other = ContactsBackup.merged(local: remote, remote: local, now: Self.now)
        #expect(one.contacts.map(\.id) == ["a"])
        #expect(one == other)
    }

    @Test func aDeletedContactIsForgottenAfterItsLife() {
        let old = ContactRemoval(id: "a", removedAt: Self.now.addingTimeInterval(-ContactsBackup.removalLife - 1))
        let merged = ContactsBackup.merged(local: backup([], removed: [old]), remote: nil, now: Self.now)
        #expect(merged.removed.isEmpty)
    }

    @Test func mergingTwiceChangesNothing() {
        let local = backup([contact("a", "Ann", address: 0, at: 1)], removed: [ContactRemoval(id: "x", removedAt: Self.now)])
        let remote = backup([contact("b", "Bob", address: 1, at: 2)])
        let once = ContactsBackup.merged(local: local, remote: remote, now: Self.now)
        #expect(ContactsBackup.merged(local: once, remote: once, now: Self.now) == once)
        #expect(ContactsBackup.merged(local: once, remote: remote, now: Self.now) == once)
    }

    // MARK: - Two phones

    private func phone(store: ICloudBackupStore, keeper: BackupKeyKeeping) -> (manager: ICloudBackupManager, contacts: ContactStore) {
        let contacts = ContactStore(repository: MockContactRepository(contacts: []), walletOwning: { _ in nil })
        let source = BackupSource(
            wallets: { [] }, secret: { _ in nil }, currencyCode: { nil }, markBackedUp: { _, _ in }, isApproved: { true }, isOffline: { false }
        )
        let name = "test.contacts.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name) ?? .standard
        defaults.removePersistentDomain(forName: name)
        let manager = ICloudBackupManager(
            store: { store }, keeper: keeper, source: source, defaults: defaults, keySettings: .light, contacts: { contacts }
        )
        return (manager, contacts)
    }

    private func sync(_ manager: ICloudBackupManager) async {
        // One at a time: one that a change started is waited for first.
        while manager.isSyncingContacts { await Task.yield() }
        await manager.syncContacts()
        while manager.isSyncingContacts { await Task.yield() }
    }

    @Test func contactsAddedOnTwoPhonesEndUpOnBoth() async throws {
        let store = MockICloudBackupStore(hasSamples: false)
        let keeperA = MemoryBackupKeyKeeper()
        let a = phone(store: store, keeper: keeperA)
        try await a.manager.turnOn(password: "correct horse battery staple")
        try a.contacts.add(name: "Ann", address: Self.addresses[0])
        await sync(a.manager)

        let b = phone(store: store, keeper: MemoryBackupKeyKeeper(try #require(keeperA.key())))
        try b.manager.continueBackup(with: try #require(keeperA.key()))
        await sync(b.manager)
        #expect(b.contacts.contacts.map(\.name) == ["Ann"])

        try b.contacts.add(name: "Bob", address: Self.addresses[1])
        await sync(b.manager)
        await sync(a.manager)
        #expect(a.contacts.contacts.map(\.name) == ["Ann", "Bob"])
    }

    @Test func aContactDeletedOnOnePhoneIsDeletedOnTheOther() async throws {
        let store = MockICloudBackupStore(hasSamples: false)
        let keeperA = MemoryBackupKeyKeeper()
        let a = phone(store: store, keeper: keeperA)
        try await a.manager.turnOn(password: "correct horse battery staple")
        let ann = try a.contacts.add(name: "Ann", address: Self.addresses[0])
        try a.contacts.add(name: "Bob", address: Self.addresses[1])
        await sync(a.manager)
        let b = phone(store: store, keeper: MemoryBackupKeyKeeper(try #require(keeperA.key())))
        try b.manager.continueBackup(with: try #require(keeperA.key()))
        await sync(b.manager)
        #expect(b.contacts.contacts.count == 2)

        try a.contacts.remove(ann)
        await sync(a.manager)
        await sync(b.manager)
        #expect(b.contacts.contacts.map(\.name) == ["Bob"])
        // And the other phone's copy doesn't bring it back.
        await sync(a.manager)
        #expect(a.contacts.contacts.map(\.name) == ["Bob"])
    }

    @Test func nothingReadableIsInTheContactsRecord() async throws {
        let store = MockICloudBackupStore(hasSamples: false)
        let a = phone(store: store, keeper: MemoryBackupKeyKeeper())
        try await a.manager.turnOn(password: "correct horse battery staple")
        try a.contacts.add(name: "Ann Example", address: Self.addresses[0])
        await sync(a.manager)
        let payload = try #require(try await store.contactsBackup()?.payload)
        let text = String(decoding: payload, as: UTF8.self)
        #expect(!text.contains("Ann Example"))
        #expect(!text.contains(Self.addresses[0]))
    }

    @Test func turningTheBackupOffTakesTheContactsOutToo() async throws {
        let store = MockICloudBackupStore(hasSamples: false)
        let a = phone(store: store, keeper: MemoryBackupKeyKeeper())
        try await a.manager.turnOn(password: "correct horse battery staple")
        try a.contacts.add(name: "Ann", address: Self.addresses[0])
        await sync(a.manager)
        #expect(try await store.contactsBackup() != nil)
        try await a.manager.turnOff()
        #expect(try await store.contactsBackup() == nil)
        #expect(try await store.walletsBackup() == nil)
        #expect(a.contacts.contacts.map(\.name) == ["Ann"])
    }

    @Test func aNewPasswordKeepsTheContactsOpenable() async throws {
        let store = MockICloudBackupStore(hasSamples: false)
        let keeper = MemoryBackupKeyKeeper()
        let a = phone(store: store, keeper: keeper)
        try await a.manager.turnOn(password: "correct horse battery staple")
        try a.contacts.add(name: "Ann", address: Self.addresses[0])
        await sync(a.manager)
        try await a.manager.changePassword(to: "another long password here")
        let newKey = try #require(keeper.key())
        let payload = try #require(try await store.contactsBackup()?.payload)
        #expect(try await BackupService.openContacts(payload, key: newKey).contacts.map(\.name) == ["Ann"])
    }
}
