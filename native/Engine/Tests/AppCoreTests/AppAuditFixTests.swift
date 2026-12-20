import XCTest
import Foundation
@testable import AppCore
import Engine
import StoreCore

/* The pieces behind the app audit's fixes (2026-12-20) that can be checked off the phone. */
final class AppAuditFixTests: XCTestCase {
    func testCaloriesProblem() {
        XCTAssertEqual(MealSheet.caloriesProblem(""), "Add the calories.")
        XCTAssertEqual(MealSheet.caloriesProblem("abc"), "Add the calories.")
        XCTAssertEqual(MealSheet.caloriesProblem("0"), "Calories need to be 1 or more.")
        XCTAssertEqual(MealSheet.caloriesProblem("6000"), "Calories need to be 5,000 or less.")
        XCTAssertNil(MealSheet.caloriesProblem(" 600 "))
        XCTAssertNil(MealSheet.caloriesProblem("5000"))
    }
}
