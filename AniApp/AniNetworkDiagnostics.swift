import Foundation
import CoreTelephony
import Network

/// A snapshot of the live network path, used both for the offline screen and for the
/// diagnostic detail it shows.
struct AniNetworkSnapshot: Equatable {
    var isSatisfied = true
    var usesWiFi = false
    var usesCellular = false
    var usesWired = false
    var availableInterfaces: [String] = []
    var isExpensive = false
    var isConstrained = false
    var cellularRestricted = false
    var cellularStateKnown = false

    var summary: String {
        guard isSatisfied else {
            let known = availableInterfaces.isEmpty
                ? "no interfaces reported"
                : "interfaces: \(availableInterfaces.joined(separator: ", "))"
            return "not satisfied · \(known)"
        }
        var parts: [String] = []
        if usesWiFi { parts.append("Wi-Fi") }
        if usesCellular { parts.append("Cellular") }
        if usesWired { parts.append("Wired") }
        if parts.isEmpty { parts.append("unknown interface") }
        if isExpensive { parts.append("expensive") }
        if isConstrained { parts.append("Low Data Mode") }
        return parts.joined(separator: " + ")
    }
}

/// Watches `NWPathMonitor` and keeps the last path in an observable snapshot.
@MainActor
final class AniNetworkMonitor: ObservableObject {
    @Published private(set) var snapshot: AniNetworkSnapshot

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "Ani.NetworkMonitor")
    private let simulated: AniNetworkSnapshot?

    init() {
        simulated = AniLaunchOptions.simulatedNetwork
        snapshot = simulated ?? AniNetworkSnapshot()
        guard simulated == nil else { return }
        monitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor [weak self] in self?.update(path) }
        }
        monitor.start(queue: queue)
    }

    deinit { monitor.cancel() }

    var isSatisfied: Bool { snapshot.isSatisfied }

    private func update(_ path: NWPath) {
        var next = AniNetworkSnapshot()
        next.isSatisfied = path.status == .satisfied
        next.usesWiFi = path.usesInterfaceType(.wifi)
        next.usesCellular = path.usesInterfaceType(.cellular)
        next.usesWired = path.usesInterfaceType(.wiredEthernet)
        next.availableInterfaces = path.availableInterfaces.map { interface in
            switch interface.type {
            case .wifi: return "wifi"
            case .cellular: return "cellular"
            case .wiredEthernet: return "wired"
            case .loopback: return "loopback"
            case .other: return "other"
            @unknown default: return "unknown"
            }
        }
        next.isExpensive = path.isExpensive
        next.isConstrained = path.isConstrained
        let cellular = Self.cellularState()
        next.cellularStateKnown = cellular.known
        next.cellularRestricted = cellular.restricted
        snapshot = next
    }

    /// A fresh snapshot for failure diagnosis. Reads CoreTelephony again because the
    /// cellular-data restriction can change without a path update.
    func currentSnapshot() -> AniNetworkSnapshot {
        if let simulated { return simulated }
        var next = snapshot
        let cellular = Self.cellularState()
        next.cellularStateKnown = cellular.known
        next.cellularRestricted = cellular.restricted
        return next
    }

    private static func cellularState() -> (known: Bool, restricted: Bool) {
        let state = CTCellularData().restrictedState
        switch state {
        case .restricted: return (true, true)
        case .notRestricted: return (true, false)
        case .restrictedStateUnknown: return (false, false)
        @unknown default: return (false, false)
        }
    }
}
