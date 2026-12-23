import Foundation
import Testing
@testable import Core

@Suite struct CaffeineTests {
    let now = Date(timeIntervalSince1970: 1_000_000)

    private func awake(_ mode: Caffeine.Mode = .smart, working: Bool, output: TimeInterval = 0, stopped: TimeInterval? = nil) -> Bool {
        Caffeine.isAwake(mode, agents: [.init(isWorking: working, lastOutput: now - output, stoppedAt: stopped.map { now - $0 })], now: now)
    }

    @Test func followsAgents() {
        #expect(awake(working: true))
        #expect(!awake(working: true, output: 601))
        #expect(awake(working: false, stopped: 299))
        #expect(!awake(working: false, stopped: 301))
        #expect(!awake(working: false))
    }

    @Test func fixedModesIgnoreAgents() {
        #expect(!awake(.off, working: true))
        #expect(Caffeine.isAwake(.on, agents: [], now: now))
        #expect(!Caffeine.isAwake(.smart, agents: [], now: now))
    }
}
