import XCTest

@testable import WorkoutCore

final class ValidationTests: XCTestCase {
  func testValidPlanHasNoIssues() {
    // TestPlans.valid() references every lift it prescribes, has no negative
    // load and no empty day.
    XCTAssertEqual(PlanValidator.validate(TestPlans.valid()), [])
  }

  func testMissingReferenceRejected() {
    var plan = TestPlans.valid()
    plan.references = ["Bench Press": 100, "Deadlift": 180]  // Back Squat lost
    let issues = PlanValidator.validate(plan)
    XCTAssertEqual(
      issues,
      [
        .missingReference(
          lift: "Back Squat",
          location: SetLocation(weekIndex: 0, dayIndex: 0, exerciseIndex: 0, setIndex: 0)
        )
      ]
    )
  }

  func testNegativeLoadRejected() {
    var plan = TestPlans.valid()
    plan.weeks[0].days[0].exercises[0].sets[1].load = .absoluteKg(-5)
    let issues = PlanValidator.validate(plan)
    XCTAssertEqual(
      issues,
      [
        .negativeLoad(
          location: SetLocation(weekIndex: 0, dayIndex: 0, exerciseIndex: 0, setIndex: 1),
          basis: "absoluteKg(-5.0)"
        )
      ]
    )
  }

  func testNegativePercentRejected() {
    var plan = TestPlans.valid()
    plan.weeks[0].days[1].exercises[1].sets[0].load = .percentOfTotalLoad(percent: -10)
    let issues = PlanValidator.validate(plan)
    XCTAssertEqual(issues.count, 1)
    guard let issue = issues.first, case .negativeLoad(let location, let basis) = issue else {
      return XCTFail("expected negativeLoad, got \(issues)")
    }
    XCTAssertEqual(location, SetLocation(weekIndex: 0, dayIndex: 1, exerciseIndex: 1, setIndex: 0))
    XCTAssertEqual(basis, "percentOfTotalLoad(-10.0)")
  }

  func testEmptyDayRejected() {
    var plan = TestPlans.valid()
    plan.weeks[0].days[0].exercises = []
    let issues = PlanValidator.validate(plan)
    XCTAssertEqual(
      issues,
      [.emptyDay(dayName: "Lower A", location: DayLocation(weekIndex: 0, dayIndex: 0))]
    )
  }

  func testAllIssuesReportedAtOnce() {
    // One plan with all three invalid shapes: the validator reports all of them,
    // not just the first.
    var plan = TestPlans.valid()
    plan.references = ["Bench Press": 100, "Deadlift": 180]  // Back Squat lost
    plan.weeks[0].days[1].exercises[1].sets[0].load = .absoluteKg(-1)
    plan.weeks[0].days.append(TrainingDay(name: "Empty", exercises: []))
    let issues = PlanValidator.validate(plan)
    XCTAssertEqual(
      issues,
      [
        .missingReference(
          lift: "Back Squat",
          location: SetLocation(weekIndex: 0, dayIndex: 0, exerciseIndex: 0, setIndex: 0)
        ),
        .negativeLoad(
          location: SetLocation(weekIndex: 0, dayIndex: 1, exerciseIndex: 1, setIndex: 0),
          basis: "absoluteKg(-1.0)"
        ),
        .emptyDay(dayName: "Empty", location: DayLocation(weekIndex: 0, dayIndex: 2)),
      ]
    )
  }
}
