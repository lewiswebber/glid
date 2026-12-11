//
//  AppLock.swift
//  Glid
//

import LocalAuthentication
import Observation
import SwiftUI

/// How long the app can be away before it asks for the PIN again, which the person picks in Settings.
enum LockDelay: Int, CaseIterable, Identifiable {
    case immediately = 0
    case oneMinute = 60
    case fiveMinutes = 300
    case tenMinutes = 600
    case thirtyMinutes = 1800

    /// Five minutes: long enough that a glance at a message, or a trip to another app and back, doesn't cost a Face ID, short enough that
    /// a phone put down is shut (decided 2026-11-29; it was a minute before). Only until the person picks another.
    static let standard = LockDelay.fiveMinutes

    var id: Int { rawValue }
    var seconds: TimeInterval { TimeInterval(rawValue) }

    var title: LocalizedStringResource {
        switch self {
        case .immediately: "Immediately"
        case .oneMinute: "1 minute"
        case .fiveMinutes: "5 minutes"
        case .tenMinutes: "10 minutes"
        case .thirtyMinutes: "30 minutes"
        }
    }

    /// The same, shortened for the button on the settings row, where room is tight.
    var shortTitle: LocalizedStringResource {
        switch self {
        case .immediately: "Immediate"
        case .oneMinute: "1 min"
        case .fiveMinutes: "5 mins"
        case .tenMinutes: "10 mins"
        case .thirtyMinutes: "30 mins"
        }
    }
}

/// The app's own lock: a PIN, with Face ID or Touch ID as a quicker way in. It opens the app (at launch, and after the app has
/// been away for a while), and approves a payment before it is sent. It belongs to the app, not to a wallet, and is set up the
/// first time the app is used. It stands between a stranger who has the unlocked phone and the money; it is not what protects the
/// keys, which is the phone's own Keychain.
///
/// It is only enforced with real wallets (`isEnforced`): the mock never locks, so designing a screen isn't interrupted by it.
@Observable
final class AppLock {
    static let shared = AppLock()

    /// Whether the lock is in force: with real wallets only.
    static var isEnforced: Bool { DevSettings.dataSource == .live }

    /// What entering a PIN comes to.
    enum PINResult: Equatable {
        case accepted
        case wrong
        /// Too many wrong ones in a row: no more tries until then.
        case lockedOut(until: Date)
    }

    /// A payment, or something else, waiting to be approved with the PIN.
    struct Authorization {
        let reason: String
    }

    /// Whether the app is shut behind the PIN screen.
    private(set) var isLocked = false
    private(set) var hasPIN = false
    /// Whether the person turned on Face ID or Touch ID in the app.
    private(set) var biometricsEnabled = false
    /// How long the app can be away before it is locked again.
    private(set) var lockDelay = LockDelay.standard
    /// Until when the PIN can't be tried, after too many wrong ones.
    private(set) var lockedUntil: Date?
    /// Set while a payment (or anything else that needs it) is waiting to be approved.
    private(set) var authorization: Authorization?
    /// True while the phone is being asked for Face ID or Touch ID. The phone's own prompt makes the app inactive for a moment, which must
    /// not be taken for the app leaving the front: the content stays hidden steadily until the answer is in.
    private(set) var isAuthenticating = false

    /// The wrong PINs in a row, kept so that quitting the app doesn't give the tries back.
    private var failedAttempts = 0
    @ObservationIgnored private var authorizationContinuation: CheckedContinuation<Bool, Never>?
    @ObservationIgnored private var leftAt: Date?
    @ObservationIgnored private var knownBiometryType: LABiometryType?
    @ObservationIgnored private let defaults = UserDefaults.standard

    private enum Key {
        static let launched = "appLock.hasLaunched"
        static let biometricsEnabled = "appLock.biometricsEnabled"
        static let biometricsAsked = "appLock.biometricsAsked"
        static let lockDelay = "appLock.lockDelay"
        static let failedAttempts = "appLock.failedAttempts"
        static let lockedUntil = "appLock.lockedUntil"
    }

    private init() {
        if !defaults.bool(forKey: Key.launched) {
            // A fresh install. A PIN an earlier install left in the Keychain would lock this one behind a PIN its owner may
            // not remember, and nothing here knows what it protected.
            PINStore.delete()
            for key in [Key.biometricsEnabled, Key.biometricsAsked, Key.failedAttempts, Key.lockedUntil, Key.lockDelay] {
                defaults.removeObject(forKey: key)
            }
            defaults.set(true, forKey: Key.launched)
        }
        hasPIN = PINStore.exists
        biometricsEnabled = defaults.bool(forKey: Key.biometricsEnabled)
        // Not set yet reads as 0, which is "immediately": only a saved choice counts.
        lockDelay = (defaults.object(forKey: Key.lockDelay) as? Int).flatMap(LockDelay.init(rawValue:)) ?? .standard
        failedAttempts = defaults.integer(forKey: Key.failedAttempts)
        lockedUntil = defaults.object(forKey: Key.lockedUntil) as? Date
        isLocked = shouldLock
    }

    /// Whether there is anything to protect: the lock is in force, a PIN is set, and there is a wallet. With no wallet (the app was
    /// left half way through setting up) there is nothing to open behind a PIN.
    private var shouldLock: Bool {
        Self.isEnforced && hasPIN && !WalletStore.shared.wallets.isEmpty
    }

    // MARK: - The PIN

    /// Saves the PIN chosen in the first steps. With the mock nothing is saved.
    func setPIN(_ pin: String) {
        guard Self.isEnforced else { return }
        hasPIN = PINStore.save(pin)
        failedAttempts = 0
        lockedUntil = nil
        persistAttempts()
    }

    /// Opens the app if `pin` is the right one.
    func unlock(with pin: String) -> PINResult {
        let result = check(pin)
        if result == .accepted { opened() }
        return result
    }

    /// Approves what is waiting for approval if `pin` is the right one.
    func approve(with pin: String) -> PINResult {
        let result = check(pin)
        if result == .accepted { resolveAuthorization(true) }
        return result
    }

    private func check(_ pin: String) -> PINResult {
        if let lockedUntil, lockedUntil > .now { return .lockedOut(until: lockedUntil) }
        if PINStore.verify(pin) {
            failedAttempts = 0
            lockedUntil = nil
            persistAttempts()
            return .accepted
        }
        failedAttempts += 1
        let wait = Self.waitAfter(failedAttempts: failedAttempts)
        lockedUntil = wait > 0 ? Date.now.addingTimeInterval(wait) : nil
        persistAttempts()
        return lockedUntil.map { .lockedOut(until: $0) } ?? .wrong
    }

    /// How long to wait before the next try: nothing for the first wrong ones, then from the `DevSettings.wrongPINsBeforeWait`th, 30
    /// seconds, doubling with every wrong one after that, up to a quarter of an hour.
    static func waitAfter(failedAttempts: Int) -> TimeInterval {
        let limit = DevSettings.wrongPINsBeforeWait
        guard failedAttempts >= limit else { return 0 }
        return min(30 * pow(2, Double(failedAttempts - limit)), 15 * 60)
    }

    private func persistAttempts() {
        defaults.set(failedAttempts, forKey: Key.failedAttempts)
        defaults.set(lockedUntil, forKey: Key.lockedUntil)
    }

    // MARK: - Face ID and Touch ID

    /// Which of the two this phone has, or none (or it isn't set up in Settings). Asking the phone is a call out of the app that takes a
    /// moment, and a screen asks it for every line it draws (the settings page did, on every frame of a swipe down, which made it
    /// jitter), so the answer is kept until the app comes to the front again, when Settings may have changed it.
    var biometryType: LABiometryType {
        if let knownBiometryType { return knownBiometryType }
        let context = LAContext()
        let type: LABiometryType = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) ? context.biometryType : .none
        knownBiometryType = type
        return type
    }

    /// Whether the phone has Face ID or Touch ID ready to use.
    var canOfferBiometrics: Bool {
        biometryType != .none
    }

    /// Whether it is Touch ID, a touch, where Face ID is a glance.
    var usesTouchID: Bool {
        DevSettings.simulatesTouchID || biometryType == .touchID
    }

    /// "Face ID" or "Touch ID", as it is called on this phone.
    var biometricName: String {
        if usesTouchID { return "Touch ID" }
        return biometryType == .opticID ? "Optic ID" : "Face ID"
    }

    /// What approving something (showing the recovery phrase, a payment) asks of the person, in words: the phone's own way and the PIN,
    /// or the PIN alone when Face ID or Touch ID is off.
    var approvalRequirement: String {
        biometricsEnabled
            ? String(localized: "Needs \(biometricName) or your PIN")
            : String(localized: "Needs your PIN")
    }

    /// Whether the person has been asked about Face ID or Touch ID, and answered either way.
    var hasAskedAboutBiometrics: Bool {
        defaults.bool(forKey: Key.biometricsAsked)
    }

    /// Turns on Face ID or Touch ID, after the phone has asked for it once to show it works (which is also when the system asks
    /// the person's permission). False if it didn't. With the mock the question isn't asked.
    func enableBiometrics() async -> Bool {
        // The mock asks nothing and keeps nothing, but remembers for this launch, so the setting can be designed.
        guard Self.isEnforced else {
            biometricsEnabled = true
            return true
        }
        let worked = await evaluateBiometrics(reason: "Turn on \(biometricName) for Glid")
        if worked {
            biometricsEnabled = true
            defaults.set(true, forKey: Key.biometricsEnabled)
            defaults.set(true, forKey: Key.biometricsAsked)
        }
        return worked
    }

    /// Turns Face ID or Touch ID off: the PIN is the only way in. They aren't asked about it again.
    func disableBiometrics() {
        biometricsEnabled = false
        guard Self.isEnforced else { return }
        defaults.set(false, forKey: Key.biometricsEnabled)
        defaults.set(true, forKey: Key.biometricsAsked)
    }

    /// The person chose not to use Face ID or Touch ID: they aren't asked again.
    func skipBiometrics() {
        guard Self.isEnforced else { return }
        defaults.set(true, forKey: Key.biometricsAsked)
    }

    /// The person got in (the PIN, Face ID or Touch ID): the app is open, and what the iCloud backup was waiting to save is saved.
    private func opened() {
        isLocked = false
        Task { await ICloudBackupManager.shared.saveIfPossible() }
    }

    /// Opens the app with Face ID or Touch ID, if it is on and the phone recognises the person.
    func unlockWithBiometrics() async -> Bool {
        guard biometricsEnabled, await evaluateBiometrics(reason: "Open Glid") else { return false }
        opened()
        return true
    }

    private func evaluateBiometrics(reason: String) async -> Bool {
        let context = LAContext()
        // The PIN is the other way in, and it is the app's own: no "Enter Password" button for the phone's.
        context.localizedFallbackTitle = ""
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else { return false }

        isAuthenticating = true
        let worked = (try? await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason)) ?? false
        // No hold after the answer: the content comes back at once. If the app is still inactive for a moment, it stays hidden until it
        // is active, as `PrivacyCover` knows it is inactive itself.
        isAuthenticating = false
        return worked
    }

    // MARK: - Confirming the owner with the phone

    /// Asks iOS to confirm the owner (Face ID, Touch ID or the phone's passcode) for what the app's own PIN can't guard: bringing wallets
    /// back after a reinstall, when the PIN went with the app (see `docs/SECURITY.md`). False if it wasn't confirmed. True with the mock, and
    /// when the phone has no passcode to ask for, as there is nothing then to confirm with.
    func verifyOwner(reason: String) async -> Bool {
        guard Self.isEnforced else { return true }
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            return error?.code == LAError.passcodeNotSet.rawValue
        }
        isAuthenticating = true
        let worked = (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) ?? false
        isAuthenticating = false
        return worked
    }

    // MARK: - Approving a payment

    /// Asks for what is needed to go ahead with something that moves money: Face ID or Touch ID if it is on, else (or if it
    /// doesn't recognise the person) the PIN, on a screen of its own. False if it wasn't approved. Nothing is asked when the lock
    /// isn't in force.
    func authorize(reason: String) async -> Bool {
        guard Self.isEnforced, hasPIN else { return true }
        if biometricsEnabled, await evaluateBiometrics(reason: reason) { return true }
        // One at a time: a second request replaces the first, which is turned down.
        resolveAuthorization(false)
        return await withCheckedContinuation { continuation in
            authorizationContinuation = continuation
            authorization = Authorization(reason: reason)
        }
    }

    /// Approves what is waiting for approval with Face ID or Touch ID, if it recognises the person: the PIN screen's way to try it
    /// again.
    func approveWithBiometrics() async {
        guard let reason = authorization?.reason, biometricsEnabled, await evaluateBiometrics(reason: reason) else { return }
        resolveAuthorization(true)
    }

    /// The PIN screen was closed without approving.
    func cancelAuthorization() {
        resolveAuthorization(false)
    }

    private func resolveAuthorization(_ approved: Bool) {
        authorization = nil
        authorizationContinuation?.resume(returning: approved)
        authorizationContinuation = nil
    }

    /// Changes how long the app can be away before it asks for the PIN again. Kept with the mock too, so the setting can be designed.
    func setLockDelay(_ delay: LockDelay) {
        lockDelay = delay
        defaults.set(delay.rawValue, forKey: Key.lockDelay)
    }

    // MARK: - Leaving and coming back

    /// Called by `PrivacyCover` as the app goes to the background, and as it comes back. It is locked again when it was away for longer
    /// than `lockDelay`. Decided as the app comes back, before anything is shown: the content must not
    /// start to appear before the lock is there.
    func appEnteredBackground() {
        guard shouldLock else { return }
        leftAt = .now
    }

    func appBecameActive() {
        // Settings may have turned Face ID or Touch ID on or off meanwhile.
        knownBiometryType = nil
        defer { leftAt = nil }
        guard shouldLock, let leftAt else { return }
        if Date.now.timeIntervalSince(leftAt) >= lockDelay.seconds { isLocked = true }
    }
}
