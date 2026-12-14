import Testing
@testable import KeylyLogic

/// The switch must not say "on" while nothing will start at login: `register()` succeeds and still
/// leaves the login item waiting for the person's approval in System Settings.
struct LaunchAtLoginStateTests {

    @Test("Ждёт подтверждения — переключатель НЕ «вкл», и это отдельное состояние со строкой под ним")
    func approvalIsNotOn() {
        let state = LaunchAtLoginState.resolve(.requiresApproval)
        #expect(state == .needsApproval)
        #expect(!state.switchIsOn)
    }

    @Test("Включён в системе — «вкл»; не зарегистрирован или не найден — «выкл»")
    func otherStatuses() {
        #expect(LaunchAtLoginState.resolve(.enabled).switchIsOn)
        #expect(LaunchAtLoginState.resolve(.notRegistered) == .off)
        #expect(LaunchAtLoginState.resolve(.notFound) == .off)
    }
}
