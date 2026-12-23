import Testing
import DeskCore
@testable import DeskLocalization

@Suite("DeskLocalization")
struct LocalizationTests {
    @Test("Every fixed string has both Simplified Chinese and English, with no missing or stray keys")
    func keyParity() {
        let zh = DeskLocalization.keys(for: .zhHans)
        let en = DeskLocalization.keys(for: .en)
        #expect(zh == en)
        #expect(zh == Set(LocalizationKey.allCases.map(\.rawValue)))
        for key in LocalizationKey.allCases {
            #expect(!DeskLocalization.string(key, language: .zhHans).isEmpty)
            #expect(!DeskLocalization.string(key, language: .en).isEmpty)
        }
        #expect(DeskLocalization.string(.dueNow, language: .zhHans) == "到点了")
        #expect(DeskLocalization.string(.dueNow, language: .en) == "Due now")
    }

    @Test("Remaining time formatting is stable and clamped")
    func remainingTimeFormat() {
        #expect(DeskLocalization.remainingTime(seconds: 1800) == "30:00")
        #expect(DeskLocalization.remainingTime(seconds: 2700) == "45:00")
        #expect(DeskLocalization.remainingTime(seconds: 61) == "01:01")
        #expect(DeskLocalization.remainingTime(seconds: 3725) == "1:02:05")
        #expect(DeskLocalization.remainingTime(seconds: -5) == "00:00")
    }

    @Test("Format placeholders are substituted")
    func formatted() {
        #expect(DeskLocalization.formatted(.remainingLabelFormat, language: .zhHans, arguments: ["time": "29:59"]) == "还有 29:59")
        #expect(DeskLocalization.formatted(.remainingLabelFormat, language: .en, arguments: ["time": "29:59"]) == "29:59 left")
    }
}
