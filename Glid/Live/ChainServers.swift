//
//  ChainServers.swift
//  Glid
//

import BitcoinDevKit
import Foundation

/// Which of a network's servers to try first. They are tried in the order `BitcoinNetwork.esploraURLs` gives, except that one
/// that failed (an error, or too slow) in the last few minutes goes to the back, so a server that is down isn't waited on
/// before every request.
nonisolated enum ChainServers {
    private static let lock = NSLock()
    private static var failedAt: [String: Date] = [:]
    private static var busyAt: Date?
    private static let coolOff: TimeInterval = 300
    /// How long after a server said it was busy (too many requests) the app still calls the network busy.
    private static let busyWindow: TimeInterval = 120

    static func ordered(for network: BitcoinNetwork) -> [String] {
        lock.lock()
        defer { lock.unlock() }
        let urls = network.esploraURLs
        let healthy = urls.filter { url in failedAt[url].map { Date().timeIntervalSince($0) >= coolOff } ?? true }
        return healthy + urls.filter { !healthy.contains($0) }
    }

    /// Notes that `url` failed. `error` says how: a server that answers "too many requests" (the public ones allow only so many an hour
    /// from one address) is busy, which is told apart from one that is slow, as the person can do nothing but wait.
    static func reportFailure(_ url: String, error: Error? = nil) {
        lock.lock()
        failedAt[url] = Date()
        if let error, isBusy(error) { busyAt = Date() }
        lock.unlock()
    }

    /// Whether `error` is a server saying it has had too many requests, or is overloaded.
    static func isBusy(_ error: Error) -> Bool {
        if let error = error as? HTTPStatusError { return error.status == 429 || error.status == 503 }
        guard case EsploraError.HttpResponse(let status, _) = error else { return false }
        return status == 429 || status == 503
    }

    /// Whether a server has said, lately, that it is busy.
    static var isBusyNow: Bool {
        lock.lock()
        defer { lock.unlock() }
        return busyAt.map { Date().timeIntervalSince($0) < busyWindow } ?? false
    }

    static func reportSuccess(_ url: String) {
        lock.lock()
        failedAt[url] = nil
        lock.unlock()
    }
}

/// A server's answer that wasn't a success, from a request made without the chain library.
nonisolated struct HTTPStatusError: Error {
    let status: Int
}

/// The result of work started on another thread, which `timeLimited` may stop waiting for.
private nonisolated final class Outcome<T>: @unchecked Sendable {
    var result: Result<T, Error>?
}

/// Runs blocking `work` on another thread and waits at most `seconds` for it, then throws `URLError.timedOut`. The work isn't
/// stopped (the chain library's requests can't be cancelled): it is no longer waited for, and what it returns is dropped.
nonisolated func timeLimited<T>(seconds: Double, _ work: @escaping () throws -> T) throws -> T {
    let outcome = Outcome<T>()
    let done = DispatchSemaphore(value: 0)
    DispatchQueue.global().async {
        outcome.result = Result { try work() }
        done.signal()
    }
    guard done.wait(timeout: .now() + seconds) == .success, let result = outcome.result else {
        throw URLError(.timedOut)
    }
    return try result.get()
}

/// Lets only the first of several callers through: of the work finishing and the time limit running out, whichever comes first.
nonisolated final class FirstCaller: @unchecked Sendable {
    private let lock = NSLock()
    private var finished = false

    /// True for the first caller only.
    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if finished { return false }
        finished = true
        return true
    }
}
