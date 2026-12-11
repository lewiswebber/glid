//
//  OnboardingStep.swift
//  Glid
//

import Foundation

/// How the wallet is backed up, chosen on the backup step. It decides which screen follows it.
enum BackupMethod {
    /// Encrypted with a password and kept in iCloud: the first backup, whose password is chosen next.
    case iCloud
    /// The iCloud backup is on already: the wallet goes into it, and there is no password to choose.
    case alreadyOn
    /// The recovery phrase, written down by hand.
    case manual
}

/// Which of the app's own security steps the flow asks for. A PIN and Face ID (or Touch ID) belong to the app, not to a wallet,
/// so they are only asked for the first time, and they come first: before anything is made or typed in. The flow leaves the steps
/// out, and numbers the ones that are left.
struct SecuritySetup: Equatable {
    var needsPIN: Bool
    /// Face ID or Touch ID, whichever the phone has.
    var needsFaceID: Bool

    /// The first time the app is used: both are set up.
    static let firstUse = SecuritySetup(needsPIN: true, needsFaceID: true)
    /// A person who has used the app: neither is asked for again.
    static let alreadySetUp = SecuritySetup(needsPIN: false, needsFaceID: false)

    /// What the app still needs: a PIN if none is kept yet, and Face ID or Touch ID if the phone has it and the person hasn't been
    /// asked. With the sample wallets the lock isn't in force, so the whole flow is always shown, to design with.
    static func detect() -> SecuritySetup {
        guard AppLock.isEnforced else { return .firstUse }
        let lock = AppLock.shared
        return SecuritySetup(
            needsPIN: !lock.hasPIN,
            needsFaceID: lock.canOfferBiometrics && !lock.hasAskedAboutBiometrics
        )
    }
}

/// The screens of the wallet creation and import flow. Both paths begin with the security steps that are asked for (`pin`,
/// `pinConfirm`, `faceID`). After `backup` the creation path splits: `recoveryPhraseIntro` then `recoveryPhrase` for a manual
/// backup, `backupPassword` then `backupPasswordConfirm` (the same typed again) for iCloud. The import path (from a recovery
/// phrase or from an iCloud backup) has no numbered steps of its own. Which screens follow which is `OnboardingPlan`'s to say.
enum OnboardingStep: Int {
    case getStarted
    case name
    case backup
    case recoveryPhraseIntro
    case recoveryPhrase
    case backupPassword
    case backupPasswordConfirm
    case pin
    case pinConfirm
    case faceID
    /// Importing a wallet, from Get Started: from a recovery phrase, or from an iCloud backup.
    case importChoice
    case importPhrase
    case importName
    case importBackups
    case importBackupPassword
    /// Which wallets of the iCloud backup to bring back.
    case importChooseWallets

    /// Whether this is one of the import screens, which have a back arrow at the top instead of the progress header.
    var isImport: Bool {
        self == .importChoice || self == .importPhrase || self == .importName || self == .importBackups
            || self == .importBackupPassword || self == .importChooseWallets
    }
}

/// Which path the person is on, which decides the screens after Get Started.
enum OnboardingBranch {
    case create
    case importPhrase
    case importBackups
    /// Bringing back wallets found on the phone from before (`FoundWalletsSheet`): only the security steps, then the wallets.
    case restoreFound
}

/// The screens of the path the person is on, in order, and where each stands: the next one, the one back to, and the
/// step number the header shows. It follows the choices made so far, so a path without the PIN steps has none of them
/// in its order or its count. Security comes first, then the path's own screens.
struct OnboardingPlan {
    let branch: OnboardingBranch
    let backupMethod: BackupMethod
    let security: SecuritySetup
    /// Whether the backup picked on the import path is the one that holds all the wallets, which has its wallets to choose from after its
    /// password (an older one holds a single wallet, which is brought back at once).
    var restoresAllWallets = false
    /// Whether the list of backups was skipped (there was one to open), so the screens after it go back past it.
    var skipsBackupList = false

    /// The screens in order, from Get Started to the last one. Finishing comes after it.
    var path: [OnboardingStep] {
        var steps: [OnboardingStep] = [.getStarted] + securitySteps
        switch branch {
        case .create:
            steps += [.name, .backup]
            switch backupMethod {
            case .iCloud: steps += [.backupPassword, .backupPasswordConfirm]
            case .manual: steps += [.recoveryPhraseIntro, .recoveryPhrase]
            case .alreadyOn: break
            }
        case .importPhrase:
            steps += [.importChoice, .importPhrase, .importName]
        case .importBackups:
            steps += [.importChoice, .importBackups, .importBackupPassword] + (restoresAllWallets ? [.importChooseWallets] : [])
        case .restoreFound:
            break
        }
        return steps
    }

    /// The security steps that are asked for: the PIN and its confirmation, then Face ID.
    private var securitySteps: [OnboardingStep] {
        (security.needsPIN ? [.pin, .pinConfirm] : []) + (security.needsFaceID ? [.faceID] : [])
    }

    /// The screens that are counted, each as the group of screens that share its number: the security steps, then on the creation
    /// path the name and the backup (the backup choice and all the backup screens being one). The import screens aren't counted.
    private var numberedSteps: [[OnboardingStep]] {
        var groups: [[OnboardingStep]] = securitySteps.map { [$0] }
        if branch == .create {
            groups += [[.name], [.backup, .recoveryPhraseIntro, .recoveryPhrase, .backupPassword, .backupPasswordConfirm]]
        }
        return groups
    }

    /// How many numbered steps there are on this path.
    var count: Int { numberedSteps.count }

    /// The step's place on this path, as the header shows it, or 0 for a screen that isn't counted.
    func number(of step: OnboardingStep) -> Int {
        (numberedSteps.firstIndex { $0.contains(step) } ?? -1) + 1
    }

    /// The screen after `step`, or nil when it is the last and the flow is finished.
    func next(after step: OnboardingStep) -> OnboardingStep? {
        guard let index = path.firstIndex(of: step), path.indices.contains(index + 1) else { return nil }
        return path[index + 1]
    }

    /// The screen back to from `step`. The security steps are done once they are, and the PIN is saved: from the screen after
    /// them it goes back to Get Started, not into the PIN again. From Face ID it goes back to choosing the PIN, not to confirming it:
    /// the PIN that was chosen is forgotten once it has been confirmed, so a confirmation would have nothing to match.
    func previous(of step: OnboardingStep) -> OnboardingStep? {
        if step == .faceID, security.needsPIN { return .pin }
        // The wallets of a backup are chosen from what was opened with the password: back from them is the list, not the password again.
        if skipsBackupList, step == .importBackupPassword || step == .importChooseWallets { return .importChoice }
        if step == .importChooseWallets { return .importBackups }
        if !securitySteps.isEmpty, step == (branch == .create ? .name : .importChoice) { return .getStarted }
        guard let index = path.firstIndex(of: step), index > 0 else { return nil }
        return path[index - 1]
    }

    /// Whether going from one screen to another is going on, which decides which side the new one comes in from.
    func isForward(from step: OnboardingStep, to newStep: OnboardingStep) -> Bool {
        if let from = path.firstIndex(of: step), let to = path.firstIndex(of: newStep) { return to > from }
        // A screen that isn't on this path: the order they are listed in.
        return newStep.rawValue > step.rawValue
    }
}
