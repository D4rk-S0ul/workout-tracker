import Foundation
import WorkoutCore
import XCTest

@testable import WorkoutStore

/// Step 3.3: importing a ranged plan requires an explicit in-range pick for
/// every range and stores changeable picks (spec §5.4, §6.2).
final class PlanImportPickingTests: XCTestCase {
  private let setCountKey = "weeks[0].days[0].exercises[0].setCount"
  private let repsKey = "weeks[0].days[0].exercises[0].sets[0].reps"
  private let restKey = "weeks[0].days[0].exercises[0].sets[0].restSeconds"

  private var setCountLocation: PrescriptionLocation {
    PrescriptionLocation(
      weekIndex: 0, dayIndex: 0, exerciseIndex: 0, setIndex: nil, field: .setCount
    )
  }

  private var repsLocation: PrescriptionLocation {
    PrescriptionLocation(
      weekIndex: 0, dayIndex: 0, exerciseIndex: 0, setIndex: 0, field: .reps
    )
  }

  private var restLocation: PrescriptionLocation {
    PrescriptionLocation(
      weekIndex: 0, dayIndex: 0, exerciseIndex: 0, setIndex: 0, field: .restSeconds
    )
  }

  private func rangedPlan() -> Plan {
    Plan(
      name: "Ranged Shared Plan",
      references: ["Back Squat": 140],
      weeks: [
        PlanWeek(
          number: 1,
          block: "hypertrophy",
          days: [
            TrainingDay(
              name: "Day A",
              exercises: [
                Exercise(
                  lift: "Back Squat",
                  setCount: .range(PrescriptionRange(lower: 4, upper: 5)),
                  sets: [
                    SetPrescription(
                      load: .percentOfReference(lift: "Back Squat", percent: 75),
                      reps: .range(PrescriptionRange(lower: 3, upper: 5)),
                      restSeconds: .range(PrescriptionRange(lower: 120, upper: 180))
                    )
                  ]
                ),
                Exercise(
                  lift: "Pull-ups",
                  sets: [
                    SetPrescription(load: .bodyweight, reps: 8, restSeconds: 60)
                  ]
                ),
              ]
            )
          ]
        )
      ]
    )
  }

  // MARK: - missing picks: typed error names every unpicked range

  func testImportingRangesWithoutEveryPickThrowsMissingPicksListingAll() throws {
    let data = try SharedPlanCodec.encode(rangedPlan())
    XCTAssertThrowsError(
      try PlanImporter.importPlan(from: data, picks: [:])
    ) { error in
      XCTAssertEqual(
        error as? PlanImportError,
        .missingPicks([setCountLocation, repsLocation, restLocation])
      )
    }
    XCTAssertThrowsError(
      try PlanImporter.importPlan(from: data, picks: [setCountKey: 4])
    ) { error in
      XCTAssertEqual(
        error as? PlanImportError,
        .missingPicks([repsLocation, restLocation])
      )
    }
  }

  // MARK: - invalid picks are refused

  func testOutOfBoundsPicksAreRefused() throws {
    let data = try SharedPlanCodec.encode(rangedPlan())
    let good = [setCountKey: 4, repsKey: 3, restKey: 120]
    let cases: [(key: String, value: Int, location: PrescriptionLocation, lower: Int, upper: Int)] =
      [
        (setCountKey, 3, setCountLocation, 4, 5),
        (setCountKey, 6, setCountLocation, 4, 5),
        (repsKey, 2, repsLocation, 3, 5),
        (repsKey, 6, repsLocation, 3, 5),
        (restKey, 119, restLocation, 120, 180),
        (restKey, 181, restLocation, 120, 180),
      ]
    for item in cases {
      var picks = good
      picks[item.key] = item.value
      XCTAssertThrowsError(
        try PlanImporter.importPlan(from: data, picks: picks)
      ) { error in
        XCTAssertEqual(
          error as? PlanImportError,
          .pickOutOfRange(
            location: item.location, value: item.value,
            lower: item.lower, upper: item.upper
          )
        )
      }
    }
  }

  func testNonIntegerPicksAreRefused() throws {
    let data = try SharedPlanCodec.encode(rangedPlan())
    let decimalJSON = Data(
      """
      {
        "\(setCountKey)": 4.5,
        "\(repsKey)": 3,
        "\(restKey)": 120
      }
      """.utf8
    )
    XCTAssertThrowsError(
      try PlanImporter.importPlan(from: data, picksJSON: decimalJSON)
    ) { error in
      XCTAssertEqual(error as? PlanImportError, .nonIntegerPick(key: setCountKey))
    }

    let stringJSON = Data(
      """
      {
        "\(setCountKey)": 4,
        "\(repsKey)": "3",
        "\(restKey)": 120
      }
      """.utf8
    )
    XCTAssertThrowsError(
      try PlanImporter.importPlan(from: data, picksJSON: stringJSON)
    ) { error in
      XCTAssertEqual(error as? PlanImportError, .nonIntegerPick(key: repsKey))
    }
  }

  func testPicksNotMatchingPlanRangesAreRefused() throws {
    let data = try SharedPlanCodec.encode(rangedPlan())
    let unknownKey = "weeks[0].days[0].exercises[1].sets[0].reps"
    var picks = [setCountKey: 4, repsKey: 3, restKey: 120]
    picks[unknownKey] = 4
    XCTAssertThrowsError(
      try PlanImporter.importPlan(from: data, picks: picks)
    ) { error in
      XCTAssertEqual(error as? PlanImportError, .unknownPick(key: unknownKey))
    }
  }

  // MARK: - complete picks are stored, round-trip and reload

  func testCompleteInRangePicksImportStoredRoundTripAndReloadEqual() throws {
    let data = try SharedPlanCodec.encode(rangedPlan())
    let picks = [setCountKey: 5, repsKey: 3, restKey: 180]
    let imported = try PlanImporter.importPlan(from: data, picks: picks)

    XCTAssertEqual(PlanImporter.picks(in: imported), picks)
    let ranges = PlanImporter.ranges(in: imported)
    XCTAssertEqual(ranges.map(\.location), [setCountLocation, repsLocation, restLocation])
    XCTAssertEqual(ranges.map(\.range.selected), [5, 3, 180])

    let exercise = imported.weeks[0].days[0].exercises[0]
    XCTAssertEqual(exercise.setCount.rangeValue?.selected, 5)
    XCTAssertEqual(exercise.sets[0].reps.rangeValue?.selected, 3)
    XCTAssertEqual(exercise.sets[0].restSeconds.rangeValue?.selected, 180)
    XCTAssertEqual(
      imported.weeks[0].days[0].exercises[1],
      rangedPlan().weeks[0].days[0].exercises[1]
    )

    let encoded = try PlanCodec.encode(imported)
    let decoded = try PlanCodec.decode(encoded)
    XCTAssertEqual(decoded, imported)
    XCTAssertEqual(PlanImporter.picks(in: decoded), picks)

    let database = try TemporaryStoreDatabase()
    try WorkoutStore(writer: database.writer).runMigrations()
    let repository = GRDBPlanRepository(writer: database.writer)
    let id = UUID(uuidString: "66666666-6666-6666-6666-666666666666")!
    try repository.save(imported, id: id)
    XCTAssertEqual(try repository.plan(id: id), StoredPlan(id: id, plan: imported))

    let log = try SessionLog.start(
      plan: imported,
      weekNumber: 1,
      dayName: "Day A",
      context: LoadContext(references: imported.references, bodyweightKg: 82.5),
      id: UUID(uuidString: "77777777-7777-7777-7777-777777777777")!,
      startedAt: Date(timeIntervalSince1970: 1_700_000_000)
    )
    let squat = try XCTUnwrap(log.exercises.first)
    XCTAssertEqual(squat.sets.count, 5)
    XCTAssertEqual(squat.sets[0].targetKg, 105.0)
    XCTAssertEqual(squat.sets[0].targetReps, 3)
    XCTAssertEqual(squat.sets[0].targetRestSeconds, 180)
  }

  // MARK: - stored picks can be changed later within the same range

  func testEachStoredPickCanBeChangedAndPersists() throws {
    let data = try SharedPlanCodec.encode(rangedPlan())
    let imported = try PlanImporter.importPlan(
      from: data,
      picks: [setCountKey: 4, repsKey: 3, restKey: 120]
    )
    let database = try TemporaryStoreDatabase()
    try WorkoutStore(writer: database.writer).runMigrations()
    let repository = GRDBPlanRepository(writer: database.writer)
    let id = UUID(uuidString: "88888888-8888-8888-8888-888888888888")!
    try repository.save(imported, id: id)

    let changes: [(PrescriptionLocation, String, Int)] = [
      (setCountLocation, setCountKey, 5),
      (repsLocation, repsKey, 4),
      (restLocation, restKey, 150),
    ]
    var current = imported
    for (location, key, value) in changes {
      current = try PlanImporter.setPick(in: current, at: location, to: value)
      try repository.save(current, id: id)
      let reloaded = try XCTUnwrap(try repository.plan(id: id))
      XCTAssertEqual(reloaded.plan, current)
      XCTAssertEqual(PlanImporter.picks(in: reloaded.plan)[key], value)
      XCTAssertEqual(try PlanCodec.decode(try PlanCodec.encode(reloaded.plan)), current)
    }

    XCTAssertThrowsError(
      try PlanImporter.setPick(in: current, at: repsLocation, to: 6)
    ) { error in
      XCTAssertEqual(
        error as? PlanImportError,
        .pickOutOfRange(location: repsLocation, value: 6, lower: 3, upper: 5)
      )
    }
    let fixedLocation = PrescriptionLocation(
      weekIndex: 0, dayIndex: 0, exerciseIndex: 1, setIndex: 0, field: .reps
    )
    XCTAssertThrowsError(
      try PlanImporter.setPick(in: current, at: fixedLocation, to: 4)
    ) { error in
      XCTAssertEqual(error as? PlanImportError, .noRangeAt(location: fixedLocation))
    }
  }

  // MARK: - a plan with no ranges imports with an empty pick set

  func testPlanWithoutRangesImportsWithEmptyPickSet() throws {
    let plan = TestPlans.valid()
    let data = try SharedPlanCodec.encode(plan)
    let imported = try PlanImporter.importPlan(from: data, picks: [:])
    XCTAssertEqual(imported, plan)
    XCTAssertTrue(PlanImporter.ranges(in: imported).isEmpty)
    XCTAssertTrue(PlanImporter.picks(in: imported).isEmpty)
  }
}
