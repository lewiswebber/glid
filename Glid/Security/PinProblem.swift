//
//  PinProblem.swift
//  Glid
//

/// What is wrong with a PIN entry. A screen that shows it itself gets it in this form, and not as words, so it can animate the number
/// of a countdown without the rest of the text changing with it.
enum PinProblem: Equatable {
    /// The confirmation isn't the PIN that was chosen.
    case mismatch
    /// Not the app's PIN.
    case wrong
    /// Too many wrong ones: no tries until this many seconds have passed.
    case waiting(seconds: Int)

    /// What kind it is, whatever the number: a change of kind is a change of words, a change of number isn't.
    enum Kind { case mismatch, wrong, waiting }

    var kind: Kind {
        switch self {
        case .mismatch: .mismatch
        case .wrong: .wrong
        case .waiting: .waiting
        }
    }
}
