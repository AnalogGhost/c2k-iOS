import XCTest
@testable import CtoK

// Ported from the Android app's ProgramRecommenderTest.
final class ProgramRecommenderTests: XCTestCase {

    func testSomeoneWhoCantRunYetStartsBeforeCouchTo5K() {
        XCTAssertEqual(ProgramRecommender.recommend(.none), Programs.idPreC25K)
    }

    func testAFewMinutesIsCouchTo5K() {
        XCTAssertEqual(ProgramRecommender.recommend(.minutes), Programs.idC25K)
    }

    func testA5KRunnerGetsTheProgramForTheirGoal() {
        XCTAssertEqual(ProgramRecommender.recommend(.halfHour, goal: .further), Programs.idB210K)
        XCTAssertEqual(ProgramRecommender.recommend(.halfHour, goal: .longer), Programs.idOHR)
        XCTAssertEqual(ProgramRecommender.recommend(.halfHour, goal: .faster), Programs.idFiveKI)
        XCTAssertEqual(ProgramRecommender.recommend(.halfHour), Programs.idB210K)
    }

    func testAnHourIsTheBridgeToHalfMarathon() {
        XCTAssertEqual(ProgramRecommender.recommend(.hour), Programs.idBHM)
    }

    func testOnlyA5KRunnerIsAskedTheirGoal() {
        XCTAssertEqual(RunningLevel.allCases.filter(ProgramRecommender.needsGoal), [.halfHour])
    }

    func testEveryAnswerLeadsToARealProgram() {
        for level in RunningLevel.allCases {
            for goal in [nil] + RunningGoal.allCases.map(Optional.some) {
                XCTAssertTrue(Programs.isKnown(ProgramRecommender.recommend(level, goal: goal)))
            }
        }
    }

    func testOfferedOnlyToABrandNewRunner() {
        XCTAssertTrue(ProgramRecommender.shouldOffer(answered: false, hasSessions: false, hasProgram: false))
        XCTAssertFalse(ProgramRecommender.shouldOffer(answered: true, hasSessions: false, hasProgram: false))
        XCTAssertFalse(ProgramRecommender.shouldOffer(answered: false, hasSessions: true, hasProgram: false))
        XCTAssertFalse(ProgramRecommender.shouldOffer(answered: false, hasSessions: false, hasProgram: true))
    }

    func testThePickerDoneFlagPersists() {
        let saved = UserDefaults.standard.object(forKey: "program_picker_done")
        defer {
            if let saved { UserDefaults.standard.set(saved, forKey: "program_picker_done") }
            else { UserDefaults.standard.removeObject(forKey: "program_picker_done") }
        }
        UserDefaults.standard.removeObject(forKey: "program_picker_done")
        XCTAssertFalse(UserPreferences().programPickerDone)
        UserPreferences().programPickerDone = true
        XCTAssertTrue(UserPreferences().programPickerDone)
    }
}
