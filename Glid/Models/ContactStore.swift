//
//  ContactStore.swift
//  Glid
//

import Foundation
import Observation

/// Where the contacts are kept: the real ones in a file of their own, the mock's in memory.
protocol ContactRepository {
    func load() -> [Contact]
    func save(_ contacts: [Contact]) throws
    /// The contacts that were deleted, which are remembered for a while (see `ContactsBackup`).
    func loadRemoved() -> [ContactRemoval]
    func saveRemoved(_ removed: [ContactRemoval]) throws
}

/// The mock's contacts, from `MockData/contacts.json`: the people in the sample history, under made-up addresses. The sample transactions
/// that are with one of them carry its address (see `WalletTransaction`), so the history follows the contact as it does with real wallets.
enum MockContacts {
    private struct Entry: Decodable {
        let id: String
        let name: String
        let address: String
    }

    static let all: [Contact] = {
        guard let url = Bundle.main.url(forResource: "contacts", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let entries = try? JSONDecoder().decode([Entry].self, from: data) else {
            assertionFailure("Missing or unreadable contacts.json in the bundle")
            return []
        }
        return entries.map { Contact(id: $0.id, name: $0.name, address: $0.address) }
    }()

    /// The address of the mock contact called `name`, for the sample transactions that name one.
    static func address(ofName name: String) -> String? {
        all.first { $0.name == name }?.address
    }
}

/// The mock's contacts, kept in memory only: edits last until the app is closed.
final class MockContactRepository: ContactRepository {
    private var contacts: [Contact]
    private var removed: [ContactRemoval] = []

    init(contacts: [Contact] = MockContacts.all) {
        self.contacts = contacts
    }

    func load() -> [Contact] { contacts }

    func save(_ contacts: [Contact]) throws {
        self.contacts = contacts
    }

    func loadRemoved() -> [ContactRemoval] { removed }

    func saveRemoved(_ removed: [ContactRemoval]) throws {
        self.removed = removed
    }
}

/// The real contacts, in a file in the network's folder (`LiveStorage`), protected like the wallet records: it links people to their payments.
struct LiveContactRepository: ContactRepository {
    func load() -> [Contact] {
        (try? LiveStorage.readContacts()) ?? []
    }

    func save(_ contacts: [Contact]) throws {
        try LiveStorage.writeContacts(contacts)
    }

    func loadRemoved() -> [ContactRemoval] {
        (try? LiveStorage.readRemovedContacts()) ?? []
    }

    func saveRemoved(_ removed: [ContactRemoval]) throws {
        try LiveStorage.writeRemovedContacts(removed)
    }
}

/// Why a contact couldn't be saved, in words for the person.
enum ContactError: LocalizedError, Equatable {
    case emptyName
    case invalidAddress
    /// The address belongs to a contact already: its name.
    case addressTaken(by: String)
    case couldNotSave

    var errorDescription: String? {
        switch self {
        case .emptyName: "Enter a name."
        case .invalidAddress: "That isn't a valid Bitcoin address."
        case .addressTaken(let name): "\(name) already has this address."
        case .couldNotSave: "Couldn't save the contact. Try again."
        }
    }
}

/// The person's contacts, in alphabetical order. Global: the same people are paid from any wallet.
///
/// They come from the repository `DevSettings.dataSource` chooses, like `WalletStore`'s wallets. With the iCloud backup on, a change is told to
/// `ICloudBackupManager`, which merges the contacts with the other phones' (`applySynced`).
@Observable
final class ContactStore {
    static let shared = ContactStore(
        repository: DevSettings.dataSource == .live ? LiveContactRepository() : MockContactRepository(),
        onChange: { ICloudBackupManager.shared.noteContactsChanged() }
    )

    private(set) var contacts: [Contact]
    /// The contacts deleted lately, by id, so the merge with another phone's copy doesn't bring them back.
    private(set) var removed: [ContactRemoval]

    @ObservationIgnored private let repository: ContactRepository
    /// Finds the person's wallet that has an address (see `recipient(forAddress:)`). The wallets', unless a test gives it its own.
    @ObservationIgnored private let walletOwning: (String) -> Wallet?
    /// Finds the person's wallet that sent a payment received (see `WalletStore.wallet(sending:)`).
    @ObservationIgnored private let walletSending: (WalletTransaction) -> Wallet?
    /// Called when the person changes the contacts (not when they are merged from another phone's).
    @ObservationIgnored private let onChange: () -> Void

    init(
        repository: ContactRepository,
        walletOwning: @escaping (String) -> Wallet? = { WalletStore.shared.wallet(owning: $0) },
        walletSending: @escaping (WalletTransaction) -> Wallet? = { WalletStore.shared.wallet(sending: $0) },
        onChange: @escaping () -> Void = {}
    ) {
        self.repository = repository
        self.walletOwning = walletOwning
        self.walletSending = walletSending
        self.onChange = onChange
        contacts = ContactStore.sorted(repository.load())
        removed = repository.loadRemoved().sorted { $0.id < $1.id }
    }

    /// The saved contact with `id`, or the person's own wallet it stands for (see `Contact(ownWallet:)`).
    func contact(id: String) -> Contact? {
        contacts.first { $0.id == id } ?? ownWalletContacts.first { $0.id == id }
    }

    /// Every wallet of the person as a contact, in the wallets' order: they come before the saved ones wherever the two are listed.
    var ownWalletContacts: [Contact] {
        WalletStore.shared.wallets.map { Contact(ownWallet: $0) }
    }

    /// The contact that has `address`, if any. Capitals don't matter in a native SegWit address (a QR code may carry it in capitals), and
    /// do in an older one.
    func contact(forAddress address: String) -> Contact? {
        let wanted = ContactStore.normalized(address)
        return contacts.first { ContactStore.normalized($0.address) == wanted }
    }

    /// Who an address is, to send to: one of the person's own wallets (`Contact(ownWallet:)`), by any address of it, not only the one it shows now, else a
    /// contact that has it. A wallet wins: a contact for the same address (saved on another phone, which has no such wallet, and brought here by the
    /// iCloud backup) stays in the data, hidden here (`listed`), and is a contact again if the wallet goes.
    func recipient(forAddress address: String) -> Contact? {
        if let wallet = walletOwning(address) { return Contact(ownWallet: wallet) }
        return contact(forAddress: address)
    }

    /// The saved contacts to list: not the ones whose address is one of the person's wallets, which are listed as that wallet.
    var listed: [Contact] {
        contacts.filter { walletOwning($0.address) == nil }
    }

    /// The contact a transaction was with: the one that has its address, or the wallet of the person's it went to; for a payment received, the wallet
    /// of the person's that sent it, if it was one.
    func contact(for transaction: WalletTransaction) -> Contact? {
        if let address = transaction.address { return recipient(forAddress: address) }
        return walletSending(transaction).map { Contact(ownWallet: $0) }
    }

    /// Who a transaction was with, for the history: the contact's name once the address is saved, else as the transaction says.
    func displayName(of transaction: WalletTransaction) -> String {
        contact(for: transaction)?.displayName ?? transaction.displayName
    }

    /// The listed contacts `query` finds (all of them for an empty one).
    func contacts(matching query: String) -> [Contact] {
        listed.filter { $0.matches(query) }
    }

    /// Saves a new contact. The address is checked (`BitcoinAddress.isValid`) and may not be one a contact has already.
    @discardableResult
    func add(name: String, address: String) throws -> Contact {
        let name = String(Contact.cleaned(name).prefix(Contact.maxNameLength))
        guard !name.isEmpty else { throw ContactError.emptyName }
        let address = try checkedAddress(address, for: nil)
        let contact = Contact(name: name, address: address, updatedAt: Contact.stamp())
        try commit(contacts + [contact])
        return contact
    }

    func rename(_ contact: Contact, to name: String) throws {
        let name = String(Contact.cleaned(name).prefix(Contact.maxNameLength))
        guard !name.isEmpty else { throw ContactError.emptyName }
        try update(contact) {
            $0.name = name
            $0.updatedAt = Contact.stamp()
        }
    }

    func setAddress(of contact: Contact, to address: String) throws {
        let address = try checkedAddress(address, for: contact)
        try update(contact) {
            $0.address = address
            $0.updatedAt = Contact.stamp()
        }
    }

    func remove(_ contact: Contact) throws {
        let removal = ContactRemoval(id: contact.id, removedAt: Contact.stamp())
        try commit(contacts.filter { $0.id != contact.id }, removed: removed.filter { $0.id != contact.id } + [removal])
    }

    // MARK: - Merging with the iCloud backup

    /// The contacts as the backup keeps them, to be merged with another phone's copy.
    var snapshot: ContactsBackup { ContactsBackup(contacts: contacts, removed: removed) }

    /// Takes the result of a merge in place of what is here. Not told as a change: it is what the backup already holds.
    func applySynced(_ merged: ContactsBackup) {
        let sortedContacts = ContactStore.sorted(merged.contacts)
        let sortedRemoved = merged.removed.sorted { $0.id < $1.id }
        guard sortedContacts != contacts || sortedRemoved != removed else { return }
        // A file that can't be written is only noticed at the next launch, which merges again.
        try? repository.save(sortedContacts)
        try? repository.saveRemoved(sortedRemoved)
        contacts = sortedContacts
        removed = sortedRemoved
    }

    // MARK: - Private

    private func update(_ contact: Contact, _ change: (inout Contact) -> Void) throws {
        guard let index = contacts.firstIndex(where: { $0.id == contact.id }) else { return }
        var all = contacts
        change(&all[index])
        try commit(all)
    }

    /// Keeps `all` (sorted), and the deleted ones when they changed, once they are saved, and tells the backup. A failure leaves the contacts as
    /// they were.
    private func commit(_ all: [Contact], removed newRemoved: [ContactRemoval]? = nil) throws {
        do {
            try repository.save(all)
            if let newRemoved { try repository.saveRemoved(newRemoved.sorted { $0.id < $1.id }) }
        } catch {
            throw ContactError.couldNotSave
        }
        contacts = ContactStore.sorted(all)
        if let newRemoved { removed = newRemoved.sorted { $0.id < $1.id } }
        onChange()
    }

    private func checkedAddress(_ text: String, for contact: Contact?) throws -> String {
        guard BitcoinAddress.isValid(text) else { throw ContactError.invalidAddress }
        let address = BitcoinAddress.extract(from: text)
        if let owner = recipient(forAddress: address), owner.id != contact?.id {
            throw ContactError.addressTaken(by: owner.displayName)
        }
        return address
    }

    private static func sorted(_ contacts: [Contact]) -> [Contact] {
        contacts.sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }

    /// An address as it is compared: a native SegWit one in lower case, the rest as they are.
    static func normalized(_ address: String) -> String {
        let extracted = BitcoinAddress.extract(from: address)
        return extracted.lowercased().hasPrefix("bc1") || extracted.lowercased().hasPrefix("tb1") ? extracted.lowercased() : extracted
    }
}
