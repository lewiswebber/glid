//
//  BackupStoreError.swift
//  Glid
//

import CloudKit
import Foundation

/// Why something couldn't be done with the iCloud backups, in words for the person. CloudKit's own errors (and an account that can't be
/// used) are turned into these, so a screen only has to show `message`.
nonisolated enum BackupStoreError: Error, Equatable {
    /// Not signed in to iCloud, or iCloud turned off for Glid.
    case noAccount
    /// A restriction (Screen Time, or a managed iPhone) keeps iCloud from Glid.
    case restricted
    /// The account is there but not ready: it is being set up, or iCloud is having a moment.
    case temporarilyUnavailable
    case offline
    /// The person's iCloud storage is full.
    case storageFull
    /// The service asked to be tried again in a while.
    case busy
    /// The backup was changed from another phone while this one was updating it.
    case conflict
    /// A backup is in the person's iCloud already, made with another password: it is never written over.
    case otherPassword
    /// The backup in iCloud was made with another password since (on another phone): this phone can't update it any more.
    case passwordChanged
    /// The backup is gone from iCloud: it was turned off on another phone, which deletes it. This phone stops keeping one.
    case deletedElsewhere
    case failed

    var toastKind: ToastKind {
        switch self {
        case .offline, .busy, .temporarilyUnavailable, .conflict, .deletedElsewhere: .warning
        case .noAccount, .restricted, .storageFull, .otherPassword, .passwordChanged, .failed: .error
        }
    }

    var message: String {
        switch self {
        case .noAccount: "iCloud isn't available. Sign in to iCloud in Settings, and make sure it is on for Glid."
        case .restricted: "A restriction on this iPhone keeps Glid from using iCloud."
        case .temporarilyUnavailable: "iCloud isn't ready right now. Try again in a moment."
        case .offline: "You're offline. Connect to use iCloud backup."
        case .storageFull: "Your iCloud storage is full. Free up some space and try again."
        case .busy: "iCloud is busy right now. Try again in a moment."
        case .conflict: "Your backup was changed on another phone. Try again."
        case .otherPassword: "A backup with another password is already in your iCloud. Use its password, or delete it first."
        case .passwordChanged: "Your backup now has another password. Set a new one to keep it up to date."
        case .deletedElsewhere: "Your iCloud backup was turned off on another phone."
        case .failed: "Something went wrong with iCloud. Try again."
        }
    }

    // MARK: - From what CloudKit says

    /// What an account that can't be used means, or nil when it can be.
    init?(accountStatus: CKAccountStatus) {
        switch accountStatus {
        case .available: return nil
        case .noAccount: self = .noAccount
        case .restricted: self = .restricted
        case .couldNotDetermine, .temporarilyUnavailable: self = .temporarilyUnavailable
        @unknown default: self = .failed
        }
    }

    /// What an error from CloudKit, or from the network under it, means. One that is already one of these stays as it is.
    init(_ error: Error) {
        if let error = error as? BackupStoreError {
            self = error
        } else if let error = error as? CKError {
            self.init(cloudKitError: error)
        } else if let error = error as? URLError, error.code == .notConnectedToInternet || error.code == .networkConnectionLost {
            self = .offline
        } else {
            self = .failed
        }
    }

    private init(cloudKitError error: CKError) {
        switch error.code {
        case .networkUnavailable, .networkFailure: self = .offline
        case .notAuthenticated: self = .noAccount
        case .managedAccountRestricted: self = .restricted
        case .accountTemporarilyUnavailable: self = .temporarilyUnavailable
        case .quotaExceeded: self = .storageFull
        case .serviceUnavailable, .requestRateLimited, .zoneBusy: self = .busy
        case .serverRecordChanged: self = .conflict
        case .partialFailure:
            // One thing in a batch went wrong: what it was is what to say.
            let underlying = (error.partialErrorsByItemID ?? [:]).values.first
            self = underlying.map { BackupStoreError($0) } ?? .failed
        default: self = .failed
        }
    }

    /// Whether the error says the record zone isn't there (yet): nothing has been backed up, which is no failure.
    static func isMissingZone(_ error: Error) -> Bool {
        guard let error = error as? CKError else { return false }
        if error.code == .zoneNotFound { return true }
        return error.code == .partialFailure
            && (error.partialErrorsByItemID ?? [:]).values.contains { ($0 as? CKError)?.code == .zoneNotFound }
    }

    /// Whether the error says the record isn't there (any more), which, for one being deleted, is what was wanted.
    static func isMissingRecord(_ error: Error) -> Bool {
        (error as? CKError)?.code == .unknownItem
    }
}
