//
//  NetworkMonitor.swift
//  Glid
//

import Network
import Observation

/// Whether the phone has a connection at all (Wi-Fi, mobile data or other), which the offline indicator shows. It says nothing about
/// whether a particular server answers: that is what each request finds out for itself.
@MainActor
@Observable
final class NetworkMonitor {
    static let shared = NetworkMonitor()

    /// True once the connection has been gone for `offlineDelay`.
    private(set) var isOffline = false
    /// True for `onlineShownFor` after the connection comes back, so the indicator can say so before it goes.
    private(set) var showsBackOnline = false

    /// How long the connection has to be gone before it is called offline, so a switch from Wi-Fi to mobile data, which drops it for a
    /// moment, doesn't flash the indicator.
    private let offlineDelay = Duration.seconds(1)
    private let onlineShownFor = Duration.seconds(2)
    @ObservationIgnored private var onlineTask: Task<Void, Never>?
    @ObservationIgnored private let monitor = NWPathMonitor()
    @ObservationIgnored private var pendingOffline: Task<Void, Never>?
    @ObservationIgnored private var isStarted = false

    private init() {}

    /// Starts watching, once.
    func start() {
        guard !isStarted else { return }
        isStarted = true
        guard !DevSettings.simulatesOffline else {
            isOffline = true
            return
        }
        monitor.pathUpdateHandler = { [weak self] path in
            let hasConnection = path.status == .satisfied
            Task { @MainActor [weak self] in self?.update(hasConnection: hasConnection) }
        }
        monitor.start(queue: DispatchQueue(label: "NetworkMonitor"))
    }

    private func update(hasConnection: Bool) {
        if hasConnection {
            pendingOffline?.cancel()
            pendingOffline = nil
            guard isOffline else { return }
            isOffline = false
            // Online again: save what the iCloud backup was waiting for (a change made while offline).
            Task { await ICloudBackupManager.shared.saveIfPossible() }
            showsBackOnline = true
            onlineTask = Task {
                try? await Task.sleep(for: onlineShownFor)
                guard !Task.isCancelled else { return }
                showsBackOnline = false
            }
            return
        }
        guard !isOffline, pendingOffline == nil else { return }
        pendingOffline = Task {
            try? await Task.sleep(for: offlineDelay)
            guard !Task.isCancelled else { return }
            onlineTask?.cancel()
            showsBackOnline = false
            isOffline = true
            pendingOffline = nil
        }
    }

    /// Whether there is a connection. If not, says `message` on a toast, for what needs one.
    func requireConnection(_ message: String, position: ToastPosition = .top) -> Bool {
        guard isOffline else { return true }
        ToastCenter.shared.show(message, kind: .warning, position: position)
        return false
    }
}
