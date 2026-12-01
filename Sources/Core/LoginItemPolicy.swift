/// Mirrors `SMAppService.Status` so the registration decision stays testable.
public nonisolated enum LoginItemState: Sendable {
    case notRegistered, enabled, requiresApproval, notFound
}

public nonisolated enum LoginItemPolicy {
    public enum Action: Sendable { case register, unregister, none }
    /// macOS reports an app that has never registered as `.notFound`, not `.notRegistered`.
    public static func action(wanted: Bool, state: LoginItemState) -> Action {
        switch state {
        case .notRegistered, .notFound: wanted ? .register : .none
        case .enabled, .requiresApproval: wanted ? .none : .unregister
        }
    }
}
