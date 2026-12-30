#if DEBUG
import Testing
@testable import Sudoku

struct AdLogTests {
    @Test func requestAndShowSources() {
        let cold = AdLog.open.line("waiting", source: "cold_start", reason: "launch_animation")
        #expect(cold == "[ad] Open: waiting, source=cold_start, reason=launch_animation")
        let resumed = AdLog.open.line("impression", source: "foreground_resume", request: "background_preload")
        #expect(resumed == "[ad] Open: impression, source=foreground_resume, request=background_preload")
        #expect(AdLog.hint.line("earned") == "[ad] Reward[hint]: earned")
    }

    @Test func distinguishGoogleLoadErrorsFromConsentAndPresentation() {
        let failed = AdLog.open.line("load_failed", source: "cold_start", ms: 178, code: 1, googleError: true)
        #expect(failed == "[ad] Open: load_failed, source=cold_start, no_fill, code=1, 178ms")
        #expect(AdLog.ump.line("update_failed", code: 1) == "[ad] UMP: update_failed, code=1")
        let show = AdLog.interstitial.line("present_failed", code: 15, googleError: true)
        #expect(show == "[ad] Interstitial: present_failed, not_ready, code=15")
    }
}
#endif
