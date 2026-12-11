//
//  ContactsBackup.swift
//  Glid
//

import Foundation

/// What the iCloud backup holds of the contacts, written before `BackupCrypto` encrypts it with the backup's key: every contact, and the ones that
/// were deleted (kept for a while). It is a record of its own, apart from the wallets', so it can change as often as contacts do. Two phones
/// that both change it are merged (`merged`), not one replaced by the other.
struct ContactsBackup: Codable, Equatable {
    static let currentVersion = 1
    /// How long a deleted contact is remembered. A phone that was off for longer than this could bring one back.
    static let removalLife: TimeInterval = 90 * 24 * 60 * 60

    var version = ContactsBackup.currentVersion
    var contacts: [Contact]
    var removed: [ContactRemoval]

    var isEmpty: Bool { contacts.isEmpty && removed.isEmpty }

    /// The two copies as one, which is the same whichever phone does it, so the phones come to agree:
    /// - A contact on either side is kept, and where both have it the later change (`Contact.updatedAt`) wins.
    /// - A contact that was deleted on either side stays deleted, unless it was changed after.
    /// - Two contacts with the same address (made on two phones) are one: the one with the lower id is kept, the other counts as deleted.
    /// - A deleted contact is forgotten once it is older than `removalLife`.
    static func merged(local: ContactsBackup, remote: ContactsBackup?, now: Date = .now) -> ContactsBackup {
        var removals: [String: Date] = [:]
        for removal in local.removed + (remote?.removed ?? []) {
            removals[removal.id] = max(removals[removal.id] ?? .distantPast, removal.removedAt)
        }

        // The local copy last: when both were changed at the same moment, it stays as it is.
        var latest: [String: Contact] = [:]
        for contact in (remote?.contacts ?? []) + local.contacts {
            if let known = latest[contact.id], (known.updatedAt ?? .distantPast) > (contact.updatedAt ?? .distantPast) { continue }
            latest[contact.id] = contact
        }

        var kept: [Contact] = []
        var byAddress: Set<String> = []
        for contact in latest.values.sorted(by: { $0.id < $1.id }) {
            let changed = contact.updatedAt ?? .distantPast
            if let removedAt = removals[contact.id], changed <= removedAt { continue }
            if !byAddress.insert(ContactStore.normalized(contact.address)).inserted {
                // The same address as one already kept: deleted, as of its own last change, so every phone does the same.
                removals[contact.id] = changed
                continue
            }
            kept.append(contact)
        }

        let keptIDs = Set(kept.map(\.id))
        let removed = removals
            .filter { !keptIDs.contains($0.key) && now.timeIntervalSince($0.value) < removalLife }
            .map { ContactRemoval(id: $0.key, removedAt: $0.value) }
            .sorted { $0.id < $1.id }
        return ContactsBackup(contacts: kept, removed: removed)
    }
}

extension BackupService {
    /// `contacts` sealed with `key`, off the main thread.
    static func seal(_ contacts: ContactsBackup, key: BackupCrypto.Key) async throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(contacts)
        return try await Task.detached { try BackupCrypto.seal(data, key: key) }.value
    }

    /// The contacts `payload` holds, if `key` opens it. Throws a `BackupCrypto.Failure` as `open(_:key:)` does for the wallets.
    static func openContacts(_ payload: Data, key: BackupCrypto.Key) async throws -> ContactsBackup {
        let data = try await Task.detached { try BackupCrypto.open(payload, key: key) }.value
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let contacts = try? decoder.decode(ContactsBackup.self, from: data) else { throw BackupCrypto.Failure.notABackup }
        guard contacts.version <= ContactsBackup.currentVersion else { throw BackupCrypto.Failure.unsupported }
        return contacts
    }
}
