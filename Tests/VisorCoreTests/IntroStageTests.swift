import Testing
@testable import VisorCore

@Suite("IntroStage")
struct IntroStageTests {
    /// The intro's arrival opens the full welcome or the short hello, and counts.
    @Test func arrivalShowsWelcomeOrHello() {
        var stage = IntroStage()
        #expect(stage.showing == .none)
        let first = stage.arrive(brief: false)
        #expect(first == 1)
        #expect(stage.showing == .welcome)
        let second = stage.arrive(brief: true)
        #expect(second == 2)
        #expect(stage.showing == .hello)
    }

    /// An approval taking the panel ends the welcome for good.
    @Test func approvalEndsTheWelcome() {
        var stage = IntroStage()
        stage.arrive(brief: false)
        let ended = stage.end()
        #expect(ended)
        #expect(stage.showing == .none)
        let again = stage.end()
        #expect(!again, "nothing left to end")
    }

    /// Ending with nothing showing says so, so a pin that isn't the intro's is kept.
    @Test func endReportsWhetherSomethingShowed() {
        var stage = IntroStage()
        let ended = stage.end()
        #expect(!ended)
    }

    /// The notch closing ends either intro; nothing comes back without a new arrival.
    @Test func closingEndsTheIntro() {
        for brief in [false, true] {
            var stage = IntroStage()
            stage.arrive(brief: brief)
            stage.settle(arrival: 1)
            let ended = stage.end()
            #expect(ended)
            #expect(stage.showing == .none)
            #expect(!stage.isShowing)
        }
    }

    /// A tab click ends the full welcome the same way it ends the short hello.
    @Test func tabEndsEitherIntro() {
        var welcome = IntroStage()
        welcome.arrive(brief: false)
        var hello = IntroStage()
        hello.arrive(brief: true)
        let endedWelcome = welcome.end(), endedHello = hello.end()
        #expect(endedWelcome && endedHello)
        #expect(welcome.showing == .none && hello.showing == .none)
    }

    /// Every arrival waits for its own view before its words come in.
    @Test func eachArrivalStartsUnsettled() {
        var stage = IntroStage()
        let first = stage.arrive(brief: false)
        #expect(!stage.isSettled)
        stage.settle(arrival: first)
        #expect(stage.isSettled)
        let second = stage.arrive(brief: false)
        #expect(second == 2)
        #expect(!stage.isSettled, "a replay starts dim again, then its own view settles it")
    }

    /// The old view settling late doesn't settle the new arrival.
    @Test func staleSettleIsIgnored() {
        var stage = IntroStage()
        stage.arrive(brief: false)
        stage.arrive(brief: false)
        stage.settle(arrival: 1)
        #expect(!stage.isSettled)
        stage.settle(arrival: 2)
        #expect(stage.isSettled)
    }

    /// The welcome then a hello replay: the hello, as a new, unsettled arrival.
    @Test func welcomeThenHelloReplay() {
        var stage = IntroStage()
        stage.settle(arrival: stage.arrive(brief: false))
        let hello = stage.arrive(brief: true)
        #expect(stage.showing == .hello)
        #expect(hello == 2)
        #expect(!stage.isSettled)
    }

    /// The hello's timer closes only the hello it was set for.
    @Test func helloTimerOnlyForItsArrival() {
        var stage = IntroStage()
        let first = stage.arrive(brief: true)
        let second = stage.arrive(brief: true)
        let early = stage.timeUp(arrival: first)
        #expect(!early)
        #expect(stage.showing == .hello)
        let own = stage.timeUp(arrival: second)
        #expect(own)
        #expect(stage.showing == .none)
    }

    /// A hello's timer never closes a full welcome replayed after it.
    @Test func timerLeavesTheFullWelcome() {
        var stage = IntroStage()
        let hello = stage.arrive(brief: true)
        stage.arrive(brief: false)
        let stale = stage.timeUp(arrival: hello)
        #expect(!stale)
        #expect(stage.showing == .welcome)
        var only = IntroStage()
        let welcome = only.arrive(brief: false)
        let closed = only.timeUp(arrival: welcome)
        #expect(!closed, "the full welcome waits for Get started")
        #expect(only.showing == .welcome)
    }

    /// The closing view keeps its arrival's kind: a hello fading out never
    /// redraws as the full welcome (QA: welcome copy flashed as the hello closed).
    @Test func closingHelloKeepsItsKind() {
        var stage = IntroStage()
        let hello = stage.arrive(brief: true)
        #expect(stage.arrived == .hello)
        let closed = stage.timeUp(arrival: hello)
        #expect(closed)
        #expect(stage.showing == .none)
        #expect(stage.arrived == .hello, "still the hello while it fades out")
        stage.arrive(brief: false)
        stage.end()
        #expect(stage.arrived == .welcome)
    }
}
