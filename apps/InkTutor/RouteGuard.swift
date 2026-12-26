internal enum RouteBinding: Equatable {
    case unavailable
    case idle
    case bound(String, String)
}

internal enum RouteTarget: Equatable, Hashable {
    case standard
    case workspace(String)
}

internal struct RouteGuard {
    private let knownKeys: Set<String>

    internal private(set) var binding: RouteBinding
    internal private(set) var target: RouteTarget?
    internal private(set) var epoch: UInt64

    internal init(keys: [String]) {
        self.knownKeys = Set(keys)
        self.binding = .unavailable
        self.target = nil
        self.epoch = 0
    }

    internal mutating func sync(_ incoming: RouteBinding) -> Bool {
        let resolved = resolve(incoming)
        guard resolved != binding else {
            return false
        }

        binding = resolved
        switch resolved {
        case .unavailable, .idle:
            target = nil
        case let .bound(key, _):
            target = .workspace(key)
        }
        epoch += 1
        return true
    }

    internal mutating func choose(_ value: RouteTarget?) -> Bool {
        guard binding == .idle else {
            return false
        }

        if let selected = value {
            if case let .workspace(key) = selected, !knownKeys.contains(key) {
                return false
            }
        }

        if target != value {
            target = value
            epoch += 1
        }
        return true
    }

    internal func permits(
        _ value: RouteTarget,
        at ticket: UInt64,
        observing live: RouteBinding
    ) -> Bool {
        guard binding != .unavailable else {
            return false
        }
        guard live == binding, ticket == epoch, let currentTarget = target else {
            return false
        }
        return currentTarget == value
    }

    private func resolve(_ candidate: RouteBinding) -> RouteBinding {
        switch candidate {
        case .unavailable:
            return .unavailable
        case .idle:
            return .idle
        case let .bound(key, generation):
            guard knownKeys.contains(key), !generation.isEmpty else {
                return .unavailable
            }
            return .bound(key, generation)
        }
    }
}
