import XCTest

@testable import WorkoutCore

/// Step 5.4 (h): legacy plan/log payloads keep decoding and their encoded shape
/// stays legacy-only, while new plan fields are validated and survive sharing.
final class CompatibilityValidationTests: XCTestCase {
  private let legacyPlanV1 = """
    {
      "name": "Legacy v1",
      "references": { "Back Squat": 137.5 },
      "schemaVersion": 1,
      "weeks": [
        {
          "block": "hypertrophy",
          "days": [
            {
              "exercises": [
                {
                  "lift": "Back Squat",
                  "sets": [
                    {
                      "load": {
                        "percentOfReference": { "lift": "Back Squat", "percent": 70 }
                      },
                      "reps": 8,
                      "restSeconds": 180
                    }
                  ]
                }
              ],
              "isTestDay": false,
              "name": "Day A"
            }
          ],
          "number": 1
        }
      ]
    }
    """

  private let legacyPlanV2 = """
    {
      "name": "Legacy v2",
      "references": { "Back Squat": 140 },
      "schemaVersion": 2,
      "weeks": [
        {
          "block": "hypertrophy",
          "days": [
            {
              "exercises": [
                {
                  "lift": "Back Squat",
                  "setCount": { "lower": 4, "selected": 5, "upper": 5 },
                  "sets": [
                    {
                      "load": {
                        "percentOfReference": { "lift": "Back Squat", "percent": 75 }
                      },
                      "reps": { "lower": 3, "upper": 5 },
                      "restSeconds": { "lower": 120, "selected": 150, "upper": 180 }
                    }
                  ]
                }
              ],
              "isTestDay": false,
              "name": "Day A"
            }
          ],
          "number": 1
        }
      ]
    }
    """

  private let legacyLogV1 = """
    {
      "dayName": "Lower A",
      "exercises": [
        {
          "lift": "Back Squat",
          "sets": [
            { "targetKg": 101.5, "targetReps": 8, "targetRestSeconds": 180 },
            { "targetKg": 102.5, "targetReps": 8, "targetRestSeconds": 180 }
          ]
        }
      ],
      "id": "11111111-1111-1111-1111-111111111111",
      "startedAt": 721692800,
      "weekNumber": 1
    }
    """

  private func object(_ data: Data) throws -> [String: Any] {
    try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
  }

  func testLegacyV1PlanBytesDecodeUnchangedWithDefaultedNewFields() throws {
    let data = Data(legacyPlanV1.utf8)
    let plan = try PlanCodec.decode(data)
    XCTAssertEqual(plan.schemaVersion, 1)
    XCTAssertEqual(plan.name, "Legacy v1")
    XCTAssertEqual(plan.references, ["Back Squat": 137.5])
    XCTAssertNil(plan.blocks)
    XCTAssertNil(plan.referenceRecords)
    XCTAssertFalse(plan.adjustmentRuleEnabled)
    XCTAssertNil(plan.cycleID)
    XCTAssertEqual(plan.cycleNumber, 1)
    XCTAssertNil(plan.defaultRestSeconds)
    XCTAssertEqual(plan.cycleHistory, [])
    let week = try XCTUnwrap(plan.weeks.first)
    XCTAssertEqual(week.kind, .loading)
    XCTAssertNil(week.label)
    XCTAssertNil(week.referenceScale)
    let day = try XCTUnwrap(week.days.first)
    XCTAssertEqual(day.name, "Day A")
    XCTAssertFalse(day.isTestDay)
    XCTAssertNil(day.suggestedWeekday)
    XCTAssertEqual(day.groups, [])
    XCTAssertNil(day.notes)
    let exercise = try XCTUnwrap(day.exercises.first)
    XCTAssertEqual(exercise.lift, "Back Squat")
    XCTAssertEqual(exercise.setCount, .fixed(1))
    XCTAssertNil(exercise.restSeconds)
    XCTAssertEqual(exercise.weightStepKg, 0.5)
    XCTAssertEqual(exercise.kind, .weightReps)
    XCTAssertEqual(exercise.variants, [])
    XCTAssertNil(exercise.variantSchedule)
    XCTAssertNil(exercise.note)
    XCTAssertNil(exercise.intervalPauseSeconds)
    XCTAssertNil(exercise.preStartCountdownSeconds)
    let set = try XCTUnwrap(exercise.sets.first)
    XCTAssertNil(set.durationSeconds)
    XCTAssertNil(set.targetRIR)
    XCTAssertNil(set.note)

    // Encoding keeps the legacy shape: no new fields appear.
    let encoded = try PlanCodec.encode(plan)
    XCTAssertTrue((try object(encoded) as NSDictionary).isEqual(try object(data)))
    XCTAssertEqual(try PlanCodec.decode(encoded), plan)
  }

  func testLegacyV2PlanBytesWithRangesDecodeAndKeepTheirShape() throws {
    let data = Data(legacyPlanV2.utf8)
    let plan = try PlanCodec.decode(data)
    XCTAssertEqual(plan.schemaVersion, 2)
    let exercise = try XCTUnwrap(plan.weeks.first?.days.first?.exercises.first)
    XCTAssertEqual(exercise.setCount, .range(PrescriptionRange(lower: 4, upper: 5, selected: 5)))
    let set = try XCTUnwrap(exercise.sets.first)
    XCTAssertEqual(set.reps, .range(PrescriptionRange(lower: 3, upper: 5)))
    XCTAssertEqual(
      set.restSeconds, .range(PrescriptionRange(lower: 120, upper: 180, selected: 150)))
    XCTAssertEqual(exercise.kind, .weightReps)
    XCTAssertEqual(exercise.weightStepKg, 0.5)
    XCTAssertNil(exercise.restSeconds)
    XCTAssertNil(set.durationSeconds)
    XCTAssertNil(exercise.intervalPauseSeconds)

    let encoded = try PlanCodec.encode(plan)
    XCTAssertTrue((try object(encoded) as NSDictionary).isEqual(try object(data)))
  }

  func testLegacyV1LogBytesDecodeAndReencodeWithLegacyShape() throws {
    let data = Data(legacyLogV1.utf8)
    let log = try JSONDecoder().decode(SessionLog.self, from: data)
    XCTAssertEqual(log.id, UUID(uuidString: "11111111-1111-1111-1111-111111111111"))
    XCTAssertNil(log.planID)
    XCTAssertEqual(log.startedAt, Date(timeIntervalSince1970: 1_700_000_000))
    XCTAssertEqual(log.weekNumber, 1)
    XCTAssertEqual(log.dayName, "Lower A")
    XCTAssertNil(log.completedAt)
    XCTAssertNil(log.endedAt)
    XCTAssertNil(log.blockName)
    XCTAssertNil(log.cycleID)
    XCTAssertNil(log.cycleNumber)
    XCTAssertNil(log.bodyWeightKg)
    XCTAssertNil(log.notes)
    let exercise = try XCTUnwrap(log.exercises.first)
    XCTAssertEqual(exercise.lift, "Back Squat")
    XCTAssertEqual(exercise.weightStepKg, 0.5)
    XCTAssertEqual(exercise.kind, .weightReps)
    XCTAssertNil(exercise.note)
    XCTAssertNil(exercise.hangResults)
    let set = try XCTUnwrap(exercise.sets.first)
    XCTAssertEqual(set.targetKg, 101.5)
    XCTAssertEqual(set.targetReps, 8)
    XCTAssertEqual(set.targetRestSeconds, 180)
    XCTAssertNil(set.actualKg)
    XCTAssertNil(set.actualReps)
    XCTAssertNil(set.completedAt)
    XCTAssertFalse(set.isSkipped)
    XCTAssertFalse(set.isRecorded)

    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let encoded = try encoder.encode(log)
    XCTAssertTrue((try object(encoded) as NSDictionary).isEqual(try object(data)))
  }

  func testValidatorRejectsInvalidNewBlockExerciseGroupingAndPrescriptionFields() {
    // Block validation: week count, override week range and unknown lifts.
    let baseExercise = Exercise(
      lift: "Squat",
      setCount: .fixed(1),
      sets: [SetPrescription(load: .absoluteKg(60), reps: 5, restSeconds: 120)]
    )
    let badBlock = PlanBlockDefinition(
      name: "Bad",
      weekCount: 0,
      baseDays: [TrainingDay(name: "Day 1", exercises: [baseExercise])],
      progression: BlockProgressionRule(
        weekOverrides: [
          WeekProgressionOverride(
            weekOffset: 0,
            exerciseOverrides: [
              ExerciseOverride(lift: "Ghost"),
              ExerciseOverride(lift: "Squat", setCount: 0),
              ExerciseOverride(lift: "Squat", targetRIR: 11),
              ExerciseOverride(lift: "Squat", setOverrides: [SetOverride(setIndex: -1)]),
            ]
          ),
          WeekProgressionOverride(weekOffset: 3, kind: .deload),
        ]
      )
    )
    let blockPlan = Plan(name: "Block", weeks: [], blocks: [badBlock])
    let blockIssues = PlanValidator.validate(blockPlan)
    XCTAssertTrue(blockIssues.contains(.invalidWeekCount(block: "Bad", count: 0)))
    XCTAssertTrue(blockIssues.contains(.invalidOverrideWeek(block: "Bad", offset: 3)))
    XCTAssertTrue(blockIssues.contains(.unknownOverrideExercise(block: "Bad", lift: "Ghost")))
    XCTAssertGreaterThanOrEqual(
      blockIssues.filter {
        if case .invalidOverrideWeek(block: "Bad", offset: 0) = $0 { return true }
        return false
      }.count, 3)

    // Exercise-kind, grouping, variants, duration/RIR/countdown validation.
    let invalidExercise = Exercise(
      lift: "Hang",
      setCount: .fixed(1),
      sets: [
        SetPrescription(
          load: .absoluteKg(0), reps: 5, restSeconds: 60,
          durationSeconds: .fixed(-4), targetRIR: 11, note: "bad")
      ],
      restSeconds: .fixed(60),
      kind: .timedHold,
      variants: [ExerciseVariant(name: "Half", referenceKey: "Missing Ref", order: 1)],
      intervalPauseSeconds: .fixed(-1),
      preStartCountdownSeconds: -2
    )
    let plainExercise = Exercise(
      lift: "Squat",
      setCount: .fixed(1),
      sets: [SetPrescription(load: .absoluteKg(60), reps: 5, restSeconds: 120)]
    )
    let invalidPlan = Plan(
      name: "Invalid",
      references: [:],
      weeks: [
        PlanWeek(
          number: 1, block: "B",
          days: [
            TrainingDay(
              name: "Day 1",
              exercises: [invalidExercise, plainExercise],
              groups: [
                ExerciseGrouping(
                  kind: .contrastPair, exerciseNames: ["Hang", "Ghost"], intraPairPauseSeconds: -5),
                ExerciseGrouping(
                  kind: .contrastPair, exerciseNames: ["Hang", "Squat", "Ghost"]),
                ExerciseGrouping(kind: .superset, exerciseNames: ["Squat", "Hang"]),
              ])
          ])
      ])
    let issues = PlanValidator.validate(invalidPlan)
    XCTAssertTrue(issues.contains {
      if case .missingVariantReference(let lift, let key) = $0 {
        return lift == "Hang" && key == "Missing Ref"
      }
      return false
    })
    XCTAssertTrue(issues.contains {
      if case .unknownGroupingExercise(let day, let lift) = $0 {
        return day == "Day 1" && lift == "Ghost"
      }
      return false
    })
    XCTAssertTrue(issues.contains {
      if case .invalidContrastPair(let day, let count) = $0 {
        return day == "Day 1" && count == 3
      }
      return false
    })
    XCTAssertTrue(issues.contains {
      if case .invalidGroupingPause(let day, let seconds) = $0 {
        return day == "Day 1" && seconds == -5
      }
      return false
    })
    XCTAssertTrue(issues.contains {
      if case .invalidRIR(let lift, _, let value) = $0 { return lift == "Hang" && value == 11 }
      return false
    })
    XCTAssertTrue(issues.contains {
      if case .negativeDuration(_, let seconds) = $0 { return seconds == -4 }
      return false
    })
    XCTAssertTrue(issues.contains {
      if case .invalidCountdown(let lift, let seconds) = $0 {
        return lift == "Hang" && seconds == -2
      }
      return false
    })
    XCTAssertTrue(issues.contains {
      if case .invalidCountdown(let lift, let seconds) = $0 {
        return lift == "Hang" && seconds == -1
      }
      return false
    })
  }

  func testRichPlanSharingRoundTripsAllNewFieldsAndImportsDurationPicks() throws {
    let date = Date(timeIntervalSince1970: 1_700_000_000)
    let cycleID = UUID(uuidString: "ABCDEF01-2345-6789-ABCD-EF0123456789")!
    let exercise = Exercise(
      lift: "Hang",
      setCount: .fixed(2),
      sets: [
        SetPrescription(
          load: .percentOfReference(lift: "Half", percent: 80),
          reps: .fixed(1),
          restSeconds: .fixed(120),
          durationSeconds: .range(PrescriptionRange(lower: 5, upper: 10)),
          targetRIR: 0,
          note: "7 s max")
      ],
      restSeconds: .fixed(120),
      weightStepKg: 2.5,
      kind: .timedIntervals,
      variants: [
        ExerciseVariant(name: "Half", referenceKey: "Half", order: 1),
        ExerciseVariant(name: "Open", referenceKey: "Open", order: 2),
      ],
      variantSchedule: .alternatingWithinSet,
      note: "grip",
      intervalPauseSeconds: .fixed(6),
      preStartCountdownSeconds: 4
    )
    let block = PlanBlockDefinition(
      name: "Strength",
      weekCount: 2,
      baseDays: [
        TrainingDay(
          name: "Day 1",
          exercises: [exercise],
          suggestedWeekday: 2,
          groups: [
            ExerciseGrouping(
              kind: .contrastPair, exerciseNames: ["Hang", "Hang"], intraPairPauseSeconds: 30)
          ],
          notes: "base day")
      ],
      progression: BlockProgressionRule(
        percentPointStepPerWeek: 2,
        weekOverrides: [
          WeekProgressionOverride(weekOffset: 1, kind: .deload, label: "Deload")
        ]
      )
    )
    let plan = Plan(
      name: "Rich Plan",
      references: ["Half": 50, "Open": 45],
      weeks: [],
      blocks: [block],
      referenceRecords: [
        "Half": ReferenceValue(
          kg: 52, kind: .estimated, date: date, source: "test",
          appliesToTotalLoad: true, referenceBodyweightKg: 80,
          estimatedFromWeightKg: 47, estimatedFromReps: 5)
      ],
      adjustmentRuleEnabled: true,
      cycleID: cycleID,
      cycleNumber: 2,
      defaultRestSeconds: 120,
      cycleHistory: [
        PlanCycleSnapshot(
          cycleID: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
          cycleNumber: 1, references: ["Half": 50])
      ]
    )
    let data = try SharedPlanCodec.encode(plan)
    let decoded = try SharedPlanCodec.decode(data)
    XCTAssertEqual(decoded, plan)

    let payload = try XCTUnwrap(
      (JSONSerialization.jsonObject(with: data) as? [String: Any])?["plan"] as? [String: Any])
    XCTAssertNotNil(payload["blocks"])
    XCTAssertNotNil(payload["referenceRecords"])
    XCTAssertEqual(payload["adjustmentRuleEnabled"] as? Bool, true)
    XCTAssertEqual(payload["cycleID"] as? String, cycleID.uuidString)
    XCTAssertEqual((payload["cycleNumber"] as? NSNumber)?.intValue, 2)
    XCTAssertEqual((payload["defaultRestSeconds"] as? NSNumber)?.intValue, 120)
    XCTAssertNotNil(payload["cycleHistory"])

    // Duration ranges inside block base days are imported with an explicit pick.
    let ranges = PlanImporter.ranges(in: plan)
    let durationKey = try XCTUnwrap(
      ranges.first { $0.location.field == .durationSeconds }).key
    XCTAssertThrowsError(try PlanImporter.importPlan(from: data, picks: [:])) { error in
      guard case .missingPicks(let missing) = error as? PlanImportError else {
        return XCTFail("expected missingPicks, got \(error)")
      }
      XCTAssertEqual(missing.map(\.key), [durationKey])
    }
    let imported = try PlanImporter.importPlan(from: data, picks: [durationKey: 7])
    let importedSet = try XCTUnwrap(
      imported.blocks?.first?.baseDays.first?.exercises.first?.sets.first)
    XCTAssertEqual(
      importedSet.durationSeconds,
      .range(PrescriptionRange(lower: 5, upper: 10, selected: 7)))
    XCTAssertEqual(PlanImporter.picks(in: imported), [durationKey: 7])
  }
}
