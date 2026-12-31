import Testing
@testable import MurmurCore

struct SetupStepTests {
    @Test func resumesAtTheFirstThingMissing() {
        #expect(SetupStep.resuming(microphone: false, accessibility: false, fnIsFree: false) == .microphone)
        #expect(SetupStep.resuming(microphone: false, accessibility: true, fnIsFree: true) == .microphone)
        #expect(SetupStep.resuming(microphone: true, accessibility: false, fnIsFree: true) == .accessibility)
        #expect(SetupStep.resuming(microphone: true, accessibility: true, fnIsFree: false) == .fnKey)
        #expect(SetupStep.resuming(microphone: true, accessibility: true, fnIsFree: true) == .language)
    }

    @Test func dictationIsTriedBeforeTheOptionalKey() {
        #expect(SetupStep.microphone.previous == nil)
        #expect(SetupStep.tryIt.next == .polish)
        #expect(SetupStep.polish.next == .explore)
        #expect(SetupStep.explore.next == nil)
    }
}
