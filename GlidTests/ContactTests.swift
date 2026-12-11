//
//  ContactTests.swift
//  GlidTests
//

import Foundation
import Testing
@testable import Glid

/// The contacts: how a name becomes initials and is searched, and the store's rules, in memory (nothing real is touched).
@MainActor
struct ContactTests {
    /// Two addresses that are valid in whichever environment the tests run in (a real build checks the network, the mock the shape).
    private static let addresses: [String] = DevSettings.dataSource == .live
        ? ["tb1qw508d6qejxtdg4y5r3zarvary0c5xw7kxpjzsx", "tb1qrp33g0q5c5txsp9arysrx4k6zdkfs4nce4xj0gdcccefvpysxf3q0sl5k7"]
        : ["bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4", "bc1qar0srrr7xfkvy5l643lydnw9re59gtzzwf5mdq"]

    private func store() -> ContactStore {
        // No wallets of its own: the mock's wallets have well-known addresses, which these tests also use.
        ContactStore(repository: MockContactRepository(contacts: []), walletOwning: { _ in nil })
    }

    // MARK: - Initials and search

    @Test func initialsAreTheFirstAndLastWordsLetters() {
        #expect(Contact(name: "Lewis Webber", address: "x").initials == "LW")
        #expect(Contact(name: "lewis  james   webber", address: "x").initials == "LW")
        #expect(Contact(name: "Madonna", address: "x").initials == "M")
    }

    @Test func withNoNameTheInitialsComeFromTheAddress() {
        #expect(Contact(name: "  ", address: "bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4").initials == "W5")
        #expect(Contact(name: "", address: "tb1qw508d6qejxtdg4y5r3zarvary0c5xw7kxpjzsx").initials == "W5")
        #expect(Contact(name: "", address: "1BvBMSEYstWetqTFn5Au4m4GFg7xJaNVN2").initials == "BV")
    }

    @Test func aNameIsCleanedOfExtraSpaces() {
        #expect(Contact(name: "  Lewis   Webber ", address: "x").name == "Lewis Webber")
    }

    @Test func aWordStartFindsTheContact() {
        let contact = Contact(name: "Lewis Webber", address: "bc1qabc")
        #expect(contact.matches("web"))
        #expect(contact.matches("le"))
        #expect(contact.matches("LEWIS WEB"))
        #expect(contact.matches("web le"))
        #expect(contact.matches(""))
        #expect(!contact.matches("ebb"))
        #expect(!contact.matches("lewisx"))
    }

    @Test func accentsAndCapitalsDontMatter() {
        #expect(Contact(name: "José Álvarez", address: "x").matches("jose alv"))
    }

    @Test func anAddressStartFindsTheContact() {
        #expect(Contact(name: "Lewis", address: "bc1qabcdef").matches("bc1qab"))
    }

    // MARK: - The store

    @Test func contactsAreKeptInAlphabeticalOrder() throws {
        let store = store()
        try store.add(name: "zoe", address: Self.addresses[0])
        try store.add(name: "Adam", address: Self.addresses[1])
        #expect(store.contacts.map(\.name) == ["Adam", "zoe"])
    }

    @Test func aContactIsFoundByItsAddress() throws {
        let store = store()
        let added = try store.add(name: "Ann", address: Self.addresses[0])
        #expect(store.contact(forAddress: Self.addresses[0])?.id == added.id)
        #expect(store.contact(forAddress: Self.addresses[1]) == nil)
    }

    @Test func aNativeSegwitAddressInCapitalsIsTheSameAddress() throws {
        let store = store()
        try store.add(name: "Ann", address: Self.addresses[0])
        #expect(store.contact(forAddress: Self.addresses[0].uppercased()) != nil)
    }

    @Test func aNameIsNeeded() {
        #expect(throws: ContactError.emptyName) { try store().add(name: "   ", address: Self.addresses[0]) }
    }

    @Test func anInvalidAddressIsRefused() {
        #expect(throws: ContactError.invalidAddress) { try store().add(name: "Ann", address: "not an address") }
    }

    @Test func theSameAddressTwiceIsRefusedNamingTheOwner() throws {
        let store = store()
        try store.add(name: "Ann", address: Self.addresses[0])
        #expect(throws: ContactError.addressTaken(by: "Ann")) { try store.add(name: "Bob", address: Self.addresses[0]) }
        #expect(store.contacts.count == 1)
    }

    @Test func twoContactsMayHaveTheSameName() throws {
        let store = store()
        try store.add(name: "Ann", address: Self.addresses[0])
        try store.add(name: "Ann", address: Self.addresses[1])
        #expect(store.contacts.count == 2)
    }

    @Test func renamingKeepsTheAddressAndReorders() throws {
        let store = store()
        let ann = try store.add(name: "Ann", address: Self.addresses[0])
        try store.add(name: "Bob", address: Self.addresses[1])
        try store.rename(ann, to: "  Zed  Last ")
        #expect(store.contacts.map(\.name) == ["Bob", "Zed Last"])
        #expect(store.contact(id: ann.id)?.address == Self.addresses[0])
    }

    @Test func aContactMayKeepItsOwnAddressWhenItIsSetAgain() throws {
        let store = store()
        let ann = try store.add(name: "Ann", address: Self.addresses[0])
        try store.setAddress(of: ann, to: Self.addresses[0])
        try store.setAddress(of: ann, to: Self.addresses[1])
        #expect(store.contact(id: ann.id)?.address == Self.addresses[1])
    }

    @Test func anAddressAnotherContactHasCantBeTaken() throws {
        let store = store()
        let ann = try store.add(name: "Ann", address: Self.addresses[0])
        try store.add(name: "Bob", address: Self.addresses[1])
        #expect(throws: ContactError.addressTaken(by: "Bob")) { try store.setAddress(of: ann, to: Self.addresses[1]) }
    }

    @Test func removingTakesTheContactOut() throws {
        let store = store()
        let ann = try store.add(name: "Ann", address: Self.addresses[0])
        try store.remove(ann)
        #expect(store.contacts.isEmpty)
    }

    @Test func aPaymentLinkIsReducedToItsAddress() throws {
        let store = store()
        let contact = try store.add(name: "Ann", address: "bitcoin:\(Self.addresses[0])?amount=0.1")
        #expect(contact.address == Self.addresses[0])
    }

    @Test func theMockStartsWithItsContactsFromTheJSONFile() {
        let store = ContactStore(repository: MockContactRepository())
        #expect(store.contacts.count == MockContacts.all.count)
        #expect(store.contacts.contains { $0.name == "Lena Fischer" })
    }

    @Test func theMocksHistoryWithAContactFollowsItsAddressAndSurvivesARename() throws {
        let contacts = ContactStore(repository: MockContactRepository())
        let wallets = WalletStore(repository: MockWalletRepository()).wallets
        let lena = try #require(contacts.contacts.first { $0.name == "Lena Fischer" })
        let before = ContactPayment.with(lena, in: wallets, contacts: contacts).count
        #expect(before > 0)
        #expect(contacts.displayName(of: try #require(ContactPayment.with(lena, in: wallets, contacts: contacts).first).transaction) == "Lena Fischer")

        try contacts.rename(lena, to: "Lena F")
        let renamed = try #require(contacts.contact(id: lena.id))
        #expect(ContactPayment.with(renamed, in: wallets, contacts: contacts).count == before)
    }

    @Test func aContactsPaymentsHaveUniqueIDsEvenWhenTwoWalletsShareATransaction() throws {
        let contacts = ContactStore(repository: MockContactRepository())
        let wallets = WalletStore(repository: MockWalletRepository()).wallets
        for contact in contacts.contacts {
            let payments = ContactPayment.with(contact, in: wallets, contacts: contacts)
            #expect(Set(payments.map(\.id)).count == payments.count)
        }
    }

    // MARK: - Names and the person's own wallets

    @Test func aNamesInitialsDontNeedAnAddress() {
        #expect(Contact.initials(ofName: "My Savings") == "MS")
        #expect(Contact.initials(ofName: "Personal") == "P")
        #expect(Contact.initials(ofName: "  ") == "")
    }

    @Test func aNameIsCutOffAtTheLimitWhenAddedOrRenamed() throws {
        let store = store()
        let long = String(repeating: "a", count: Contact.maxNameLength + 10)
        let added = try store.add(name: long, address: Self.addresses[0])
        #expect(added.name.count == Contact.maxNameLength)
        try store.rename(added, to: long + "b")
        #expect(try #require(store.contact(id: added.id)).name.count == Contact.maxNameLength)
    }

    @Test func anAddressOfTheWalletIsRecognisedAsTheWalletEvenWhenAContactHasIt() throws {
        let wallet = try #require(WalletStore(repository: MockWalletRepository()).wallets.first)
        let store = ContactStore(repository: MockContactRepository(contacts: []), walletOwning: { $0 == wallet.address ? wallet : nil })
        #expect(store.recipient(forAddress: wallet.address)?.ownWalletID == wallet.id)
        #expect(store.recipient(forAddress: Self.addresses[1]) == nil)

        // A contact with the wallet's address (saved on another phone, brought by iCloud) is hidden here, and is the contact again without the wallet.
        let other = ContactStore(repository: MockContactRepository(contacts: [Contact(name: "Elsewhere", address: wallet.address)]), walletOwning: { $0 == wallet.address ? wallet : nil })
        #expect(other.recipient(forAddress: wallet.address)?.ownWalletID == wallet.id)
        #expect(other.listed.isEmpty)
        #expect(other.contacts(matching: "else").isEmpty)
        let without = ContactStore(repository: MockContactRepository(contacts: [Contact(name: "Elsewhere", address: wallet.address)]), walletOwning: { _ in nil })
        #expect(without.recipient(forAddress: wallet.address)?.name == "Elsewhere")
        #expect(without.listed.count == 1)
    }

    @Test func anOwnWalletIsAContactThatFollowsTheWallet() throws {
        let wallet = try #require(WalletStore(repository: MockWalletRepository()).wallets.first)
        let contact = Contact(ownWallet: wallet)
        #expect(contact.isOwnWallet)
        #expect(contact.ownWalletID == wallet.id)
        #expect(contact.address == wallet.address)
        #expect(contact.name == "My wallet: \(wallet.name)")
        #expect(!Contact(name: "Ann", address: "x").isOwnWallet)
    }

    @Test func aMockNameThatIsNotAContactStaysAName() throws {
        let contacts = ContactStore(repository: MockContactRepository())
        let all = WalletStore(repository: MockWalletRepository()).wallets.flatMap(\.transactions)
        let northwind = try #require(all.first { $0.counterparty == "Northwind Ltd" })
        #expect(contacts.displayName(of: northwind) == "Northwind Ltd")
    }
}
