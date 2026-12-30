import Testing
@testable import Sudoku

struct AppOpenSessionTests {
    @Test func initialBackgroundDoesNotConsumeLaunch() {
        var session = AppOpenSession<Int>()
        session.background(blockedBy: nil, at: 0)
        #expect(session.activate(at: 10) == .cold)
        session.finishLoad(1, at: 11)
        #expect(session.endLaunch() == true)
    }

    @Test func coldLaunchOnlyOnce() {
        var session = AppOpenSession<Int>()
        #expect(session.activate(at: 10) == .cold)
        #expect(session.activate(at: 11) == nil)
        session.finishLoad(1, at: 12)
        #expect(session.endLaunch() == true)
        #expect(session.endLaunch() == false)
        #expect(session.activate(at: 14) == nil)
    }

    @Test func animationDeadlineUsesArrivalTime() {
        for elapsed in [2.99, 3, 3.01] {
            var session = AppOpenSession<Int>()
            #expect(session.activate(at: 0) == .cold)
            session.finishLoad(42, at: elapsed)
            #expect(session.readyForLaunch == (elapsed < 3))
            let present = session.endLaunch()
            #expect(!session.readyForLaunch)
            #expect(present == (elapsed < 3))
            #expect(session.hasCache)
        }
    }

    @Test func lateResponseIsOnlyForNextVisit() {
        var session = AppOpenSession<Int>()
        #expect(session.activate(at: 0) == .cold)
        #expect(session.beginLoad(at: 0) == true)
        #expect(session.endLaunch() == false)
        session.finishLoad(42, at: 4)
        #expect(session.endLaunch() == false)
        session.background(blockedBy: nil, at: 5)
        #expect(session.activate(at: 6) == .resume)
        #expect(session.take(at: 6) == 42)
        #expect(session.take(at: 6) == nil)
        #expect(session.activate(at: 7) == nil)
    }

    @Test func noLateColdAdAfterBackground() {
        var session = AppOpenSession<Int>()
        #expect(session.activate(at: 0) == .cold)
        session.finishLoad(1, at: 0.5)
        session.background(blockedBy: nil, at: 1)
        #expect(session.endLaunch() == false)
        #expect(session.activate(at: 2) == .resume)
        #expect(session.endLaunch() == false)
    }

    @Test func skipAdAndModalRoundTrips() {
        var session = AppOpenSession<Int>()
        #expect(session.activate(at: 0) == .cold)
        session.background(blockedBy: .occupied, at: 1)
        session.background(blockedBy: nil, at: 2)
        #expect(session.activate(at: 10) == .skip(.occupied))
        session.recordClick(at: 11)
        session.background(blockedBy: nil, at: 12)
        #expect(session.activate(at: 30) == .skip(.adReturn))
        session.background(blockedBy: nil, at: 31)
        session.recordClick(at: 32)
        #expect(session.activate(at: 33) == .skip(.adReturn))
        session.recordClick(at: 34)
        session.background(blockedBy: nil, at: 40)
        #expect(session.activate(at: 41) == .resume)
    }

    @Test func singleLoadAndRetryAfterFailure() {
        var session = AppOpenSession<Int>()
        #expect(session.beginLoad(at: 0) == true)
        #expect(session.beginLoad(at: 1) == false)
        session.finishLoad(nil, at: 2)
        #expect(session.beginLoad(at: 3) == true)
        session.finishLoad(1, at: 4)
        #expect(session.beginLoad(at: 5) == false)
        #expect(session.take(at: 5) == 1)
        #expect(session.beginLoad(at: 6) == true)
    }

    @Test func expiryAndClockChanges() {
        var session = AppOpenSession<Int>()
        session.finishLoad(1, at: 10)
        #expect(session.take(at: 10 + 14399) == 1)
        session.finishLoad(2, at: 10)
        #expect(session.take(at: 10 + 14400) == nil)
        session.finishLoad(3, at: 10)
        #expect(session.beginLoad(at: 10 + 14400) == true)
        session.finishLoad(4, at: 10)
        #expect(session.take(at: 9) == nil)
    }
}
