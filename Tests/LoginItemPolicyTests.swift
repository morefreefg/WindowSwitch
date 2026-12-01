import Testing
import WindowSwitchCore

@Suite struct LoginItemPolicyTests {
    @Test func neverRegisteredAppStillRegisters() {
        #expect(LoginItemPolicy.action(wanted: true, state: .notFound) == .register)
        #expect(LoginItemPolicy.action(wanted: true, state: .notRegistered) == .register)
    }
    @Test func registeredAppIsLeftAlone() {
        #expect(LoginItemPolicy.action(wanted: true, state: .enabled) == .none)
        #expect(LoginItemPolicy.action(wanted: true, state: .requiresApproval) == .none)
    }
    @Test func turningOffOnlyUnregistersAnExistingItem() {
        #expect(LoginItemPolicy.action(wanted: false, state: .enabled) == .unregister)
        #expect(LoginItemPolicy.action(wanted: false, state: .requiresApproval) == .unregister)
        #expect(LoginItemPolicy.action(wanted: false, state: .notFound) == .none)
        #expect(LoginItemPolicy.action(wanted: false, state: .notRegistered) == .none)
    }
}
