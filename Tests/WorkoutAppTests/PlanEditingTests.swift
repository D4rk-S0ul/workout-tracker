import XCTest

@testable import WorkoutApp
@testable import WorkoutCore

final class PlanEditingTests: XCTestCase {
  func testLowClickCreationExpandsExercisesBlocksWeeksAndDays() {
    var plan = PlanEditing.makePlan(
      named: "Climbing Plan",
      exercises: ["Back Squat", "Bench Press"],
      blocks: 2,
      weeksPerBlock: 3,
      daysPerWeek: 2
    )
    XCTAssertEqual(plan.name, "Climbing Plan")
    XCTAssertEqual(PlanEditing.blocks(in: plan).count, 2)
    XCTAssertEqual(plan.weeks.count, 6)
    XCTAssertEqual(plan.weeks.first?.days.count, 2)
    XCTAssertEqual(plan.weeks.first?.days.first?.exercises.map(\.lift), [
      "Back Squat", "Bench Press",
    ])
    XCTAssertEqual(plan.references["Back Squat"], 100)
    let exercise = try! XCTUnwrap(plan.weeks.first?.days.first?.exercises.first)
    XCTAssertEqual(exercise.effectiveRestSeconds, .fixed(180))
    guard case .percentOfReference(let lift, let percent) = exercise.sets[0].load else {
      return XCTFail("expected percent-of-reference load")
    }
    XCTAssertEqual(lift, "Back Squat")
    XCTAssertEqual(percent, 70)
    XCTAssertEqual(PlanEditing.makePlan(
      named: "One", exercises: ["Squat"], blocks: 1, weeksPerBlock: 2, daysPerWeek: 1
    ).weeks.count, 2)
    plan.name = "Climbing Plan"
  }

  func testPerSetRepsAndExerciseRestAreIndependent() {
    var exercise = PlanEditing.starterExercise()
    PlanEditing.updateSet(
      in: &exercise, at: 1, load: .absoluteKg(25), reps: 12
    )
    XCTAssertEqual(exercise.sets.map(\.reps), [.fixed(8), .fixed(12), .fixed(8)])
    XCTAssertEqual(exercise.sets[1].load, .absoluteKg(25))

    PlanEditing.setRest(seconds: 120, in: &exercise)
    XCTAssertEqual(exercise.effectiveRestSeconds, .fixed(120))
    XCTAssertEqual(exercise.sets.map(\.restSeconds), [.fixed(120), .fixed(120), .fixed(120)])

    PlanEditing.setWeightStep(kg: 2.5, in: &exercise)
    XCTAssertEqual(exercise.weightStepKg, 2.5)
  }

  func testBlockWeekDayDeleteAndRename() {
    var plan = PlanEditing.makePlan(
      named: "Deletable",
      exercises: ["Back Squat"],
      blocks: 2,
      weeksPerBlock: 2,
      daysPerWeek: 2
    )
    PlanEditing.renamePlan(&plan, to: "Renamed")
    XCTAssertEqual(plan.name, "Renamed")
    PlanEditing.renameBlock(in: &plan, blockIndex: 1, to: "Strength")
    XCTAssertEqual(PlanEditing.blocks(in: plan)[1].name, "Strength")

    PlanEditing.deleteDay(in: &plan, weekNumber: 1, dayName: "Day 2")
    XCTAssertEqual(plan.weeks[0].days.map(\.name), ["Day 1"])

    PlanEditing.deleteWeek(in: &plan, weekNumber: 2)
    XCTAssertEqual(plan.weeks.map(\.number), [1, 2, 3])
    XCTAssertEqual(PlanEditing.blocks(in: plan).count, 2)

    PlanEditing.deleteBlock(in: &plan, blockIndex: 0)
    XCTAssertEqual(plan.weeks.map(\.number), [1, 2])
    XCTAssertEqual(PlanEditing.blocks(in: plan).map(\.name), ["Strength"])
  }

  func testRenameExerciseMovesReferenceAndPercentBasis() {
    var plan = PlanEditing.makePlan(
      named: "Rename",
      exercises: ["Back Squat"],
      blocks: 1,
      weeksPerBlock: 1,
      daysPerWeek: 1
    )
    PlanEditing.renameExercise(
      in: &plan, weekNumber: 1, dayName: "Day 1", exerciseIndex: 0, to: "Front Squat")
    XCTAssertEqual(plan.weeks[0].days[0].exercises[0].lift, "Front Squat")
    XCTAssertEqual(plan.references["Front Squat"], 100)
    XCTAssertNil(plan.references["Back Squat"])
    guard case .percentOfReference(let lift, _) =
      plan.weeks[0].days[0].exercises[0].sets[0].load
    else {
      return XCTFail("expected percent load after rename")
    }
    XCTAssertEqual(lift, "Front Squat")
    XCTAssertEqual(PlanValidator.validate(plan), [])
  }

  func testFormattingResolvesPercentOfOneRepMaxToActualKg() {
    let basis = LoadBasis.percentOfReference(lift: "Bench Press", percent: 72.5)
    XCTAssertEqual(
      ShellFormatting.resolvedLoadText(basis, references: ["Bench Press": 100]),
      "72.5 kg"
    )
    XCTAssertEqual(
      ShellFormatting.percentOfReference(
        for: .absoluteKg(80), lift: "Bench Press", references: ["Bench Press": 100]),
      80
    )
  }
}
