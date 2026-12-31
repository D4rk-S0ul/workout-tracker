import XCTest

@testable import WorkoutCore

/// Step 5.4 (a–c): block/week progression and overrides, exercise types,
/// variants and groupings, reference records, total-load resolution, test-day
/// updates and cycle restarts.
final class PlanLogicTests: XCTestCase {
  private let benchReference = SetPrescription(
    load: .percentOfReference(lift: "Bench Press", percent: 70),
    reps: 5,
    restSeconds: 180,
    targetRIR: 2,
    note: "base"
  )

  private func benchBaseExercise() -> Exercise {
    Exercise(
      lift: "Bench Press",
      setCount: .fixed(3),
      sets: [benchReference],
      restSeconds: .fixed(180),
      weightStepKg: 2.5,
      kind: .weightReps,
      note: "base exercise"
    )
  }

  // MARK: - (a) block/week model, progression and overrides

  func testRuleBasedBlockMaterializesWeeksWithoutDuplicatingBaseDays() throws {
    let block = PlanBlockDefinition(
      name: "Strength",
      weekCount: 4,
      baseDays: [
        TrainingDay(
          name: "Day 1", exercises: [benchBaseExercise()], suggestedWeekday: 2,
          notes: "base day")
      ],
      progression: BlockProgressionRule(
        percentPointStepPerWeek: 2.0,
        referenceGrowthPercentPerWeek: 1.5,
        deloadVolumeScale: 0.5,
        deloadIntensityScale: 0.9,
        weekOverrides: [
          WeekProgressionOverride(weekOffset: 1, kind: .deload, label: "Deload"),
          WeekProgressionOverride(
            weekOffset: 2,
            kind: .custom,
            label: "Peak",
            percentPointAdjustment: 3,
            exerciseOverrides: [
              ExerciseOverride(
                lift: "Bench Press",
                setCount: 4,
                reps: .fixed(3),
                load: nil,
                restSeconds: .fixed(240),
                durationSeconds: nil,
                targetRIR: 1,
                note: "override exercise",
                setOverrides: [
                  SetOverride(
                    setIndex: 3, reps: .fixed(1), load: nil, restSeconds: nil,
                    durationSeconds: nil, targetRIR: 0, note: "top set")
                ]
              )
            ]
          ),
          WeekProgressionOverride(
            weekOffset: 3,
            kind: .test,
            label: "Test",
            referenceGrowthPercentOverride: 2.0
          ),
        ]
      )
    )
    let plan = Plan(
      name: "Rule Based",
      references: ["Bench Press": 100],
      weeks: [],
      blocks: [block]
    )

    let weeks = PlanProgression.resolvedWeeks(of: plan)
    XCTAssertEqual(weeks.count, 4)
    XCTAssertEqual(weeks.map(\.number), [1, 2, 3, 4])
    XCTAssertEqual(weeks.map(\.block), ["Strength", "Strength", "Strength", "Strength"])
    XCTAssertEqual(weeks.map(\.kind), [.loading, .deload, .custom, .test])
    XCTAssertEqual(weeks.map(\.label), [nil, "Deload", "Peak", "Test"])
    XCTAssertEqual(plan.blocks?.first?.baseDays.count, 1, "base days are stored once")

    // Week 1: 70% of 100 kg at 3 sets of 5, 180 s rest, RIR 2 / note.
    let week1 = try XCTUnwrap(weeks[0].days.first?.exercises.first)
    XCTAssertEqual(week1.setCount, .fixed(3))
    XCTAssertEqual(week1.sets.count, 3)
    XCTAssertEqual(week1.sets.map(\.reps), [.fixed(5), .fixed(5), .fixed(5)])
    for set in week1.sets {
      guard case .percentOfReference(let lift, let percent) = set.load else {
        return XCTFail("expected percent load")
      }
      XCTAssertEqual(lift, "Bench Press")
      XCTAssertEqual(percent, 70, accuracy: 0.0001)
      XCTAssertEqual(set.restSeconds, .fixed(180))
      XCTAssertEqual(set.targetRIR, 2)
      XCTAssertEqual(set.note, "base")
    }
    XCTAssertNil(weeks[0].referenceScale)
    XCTAssertEqual(weeks[0].days.first?.suggestedWeekday, 2)
    XCTAssertEqual(weeks[0].days.first?.notes, "base day")

    // Week 2 (deload): +2 points => 72%, intensity x0.9 => 64.8%;
    // volume x0.5 on 3 sets rounds to 2 sets; reference grows to 101.5 kg.
    let week2 = try XCTUnwrap(weeks[1].days.first?.exercises.first)
    XCTAssertEqual(week2.setCount, .fixed(2))
    XCTAssertEqual(week2.sets.count, 2)
    for set in week2.sets {
      guard case .percentOfReference(_, let percent) = set.load else {
        return XCTFail("expected percent load")
      }
      XCTAssertEqual(percent, 64.8, accuracy: 0.0001)
      XCTAssertEqual(set.reps, .fixed(5))
    }
    XCTAssertEqual(try XCTUnwrap(weeks[1].referenceScale), 1.015, accuracy: 0.000001)
    let week2Refs = PlanProgression.effectiveReferences(for: weeks[1], in: plan)
    XCTAssertEqual(try XCTUnwrap(week2Refs["Bench Press"]), 101.5, accuracy: 0.0001)

    // Week 3 (custom override): 70 + 2*2 + 3 = 77%, 4 sets of 3 at 240 s
    // except the top set (set 4 = 1 rep, RIR 0, note "top set").
    let week3 = try XCTUnwrap(weeks[2].days.first?.exercises.first)
    XCTAssertEqual(week3.setCount, .fixed(4))
    XCTAssertEqual(week3.sets.count, 4)
    XCTAssertEqual(try XCTUnwrap(weeks[2].referenceScale), pow(1.015, 2), accuracy: 1e-9)
    let week3Refs = PlanProgression.effectiveReferences(for: weeks[2], in: plan)
    XCTAssertEqual(
      try XCTUnwrap(week3Refs["Bench Press"]), 100 * pow(1.015, 2), accuracy: 0.0001)
    for (index, set) in week3.sets.enumerated() {
      guard case .percentOfReference(_, let percent) = set.load else {
        return XCTFail("expected percent load")
      }
      XCTAssertEqual(percent, 77, accuracy: 0.0001)
      XCTAssertEqual(set.restSeconds, .fixed(240))
      if index == 3 {
        XCTAssertEqual(set.reps, .fixed(1))
        XCTAssertEqual(set.targetRIR, 0)
        XCTAssertEqual(set.note, "top set")
      } else {
        XCTAssertEqual(set.reps, .fixed(3))
        XCTAssertEqual(set.targetRIR, 1)
        XCTAssertEqual(set.note, "override exercise")
      }
    }
    XCTAssertEqual(week3.effectiveRestSeconds, .fixed(240))
    XCTAssertEqual(week3.note, "override exercise")

    // Week 4 (test): +6 points => 76%, reference growth override 2%/week
    // compounding over 3 weeks => 100 * 1.02^3.
    let week4 = try XCTUnwrap(weeks[3].days.first?.exercises.first)
    guard case .percentOfReference(_, let week4Percent) = week4.sets[0].load else {
      return XCTFail("expected percent load")
    }
    XCTAssertEqual(week4Percent, 76, accuracy: 0.0001)
    let week4Refs = PlanProgression.effectiveReferences(for: weeks[3], in: plan)
    XCTAssertEqual(
      try XCTUnwrap(week4Refs["Bench Press"]), 100 * pow(1.02, 3), accuracy: 0.0001)

    // Stored base days are untouched by materialization.
    let stored = try XCTUnwrap(plan.blocks?.first?.baseDays.first?.exercises.first)
    XCTAssertEqual(stored.setCount, .fixed(3))
    XCTAssertEqual(stored.sets.count, 1)
    guard case .percentOfReference(_, let storedPercent) = stored.sets[0].load else {
      return XCTFail("expected percent load")
    }
    XCTAssertEqual(storedPercent, 70, accuracy: 0.0001)

    // Resolving a session in week 2 uses the grown reference and deload volume.
    let log = try SessionLog.start(
      plan: plan, weekNumber: 2, dayName: "Day 1",
      context: LoadContext(references: plan.effectiveReferences, bodyweightKg: 80),
      startedAt: Date(timeIntervalSince1970: 1_700_000_000)
    )
    let logged = try XCTUnwrap(log.exercises.first)
    XCTAssertEqual(logged.sets.count, 2)
    XCTAssertEqual(logged.sets[0].targetKg, 65.0, accuracy: 0.0001)
  }

  func testLegacyPlanWithoutBlocksReturnsStoredWeeks() {
    let plan = TestPlans.valid()
    XCTAssertEqual(PlanProgression.resolvedWeeks(of: plan), plan.weeks)
  }

  func testExplicitOverridesApplyOnlyToMatchingDayAndSet() {
    let block = PlanBlockDefinition(
      name: "B",
      weekCount: 1,
      baseDays: [
        TrainingDay(
          name: "A",
          exercises: [
            Exercise(
              lift: "Squat",
              setCount: .fixed(1),
              sets: [SetPrescription(load: .absoluteKg(60), reps: 5, restSeconds: 120)],
              restSeconds: .fixed(120)
            )
          ]
        ),
        TrainingDay(
          name: "B",
          exercises: [
            Exercise(
              lift: "Squat",
              setCount: .fixed(1),
              sets: [SetPrescription(load: .absoluteKg(60), reps: 5, restSeconds: 120)],
              restSeconds: .fixed(120)
            )
          ]
        ),
      ],
      progression: BlockProgressionRule(
        weekOverrides: [
          WeekProgressionOverride(
            weekOffset: 0,
            exerciseOverrides: [
              ExerciseOverride(
                lift: "Squat",
                dayName: "B",
                reps: .fixed(3),
                load: .absoluteKg(70),
                setOverrides: [SetOverride(setIndex: 0, targetRIR: 1, note: "hard")]
              )
            ]
          )
        ]
      )
    )
    let plan = Plan(name: "Days", weeks: [], blocks: [block])
    let week = PlanProgression.resolvedWeeks(of: plan)[0]
    XCTAssertEqual(week.days[0].exercises[0].sets[0].reps, .fixed(5))
    XCTAssertEqual(week.days[0].exercises[0].sets[0].load, .absoluteKg(60))
    XCTAssertEqual(week.days[1].exercises[0].sets[0].reps, .fixed(3))
    XCTAssertEqual(week.days[1].exercises[0].sets[0].load, .absoluteKg(70))
    XCTAssertEqual(week.days[1].exercises[0].sets[0].targetRIR, 1)
    XCTAssertEqual(week.days[1].exercises[0].sets[0].note, "hard")
    XCTAssertEqual(PlanValidator.validate(plan), [])
  }

  // MARK: - (b) exercise types, variants, groupings

  func testTimedIntervalsPrescriptionAndExerciseKindSnapshot() throws {
    let hang = Exercise(
      lift: "Hang",
      setCount: .fixed(2),
      sets: [
        SetPrescription(
          load: .bodyweight, reps: 1, restSeconds: 90, durationSeconds: .fixed(7),
          targetRIR: 0, note: "7 s max"),
        SetPrescription(
          load: .bodyweight, reps: 1, restSeconds: 90, durationSeconds: .fixed(10),
          targetRIR: 0, note: "10 s"),
      ],
      restSeconds: .fixed(90),
      kind: .timedIntervals,
      note: "grip set",
      intervalPauseSeconds: .fixed(6),
      preStartCountdownSeconds: 4
    )
    let plan = Plan(
      name: "Hangs",
      weeks: [
        PlanWeek(
          number: 1, block: "Fingers",
          days: [TrainingDay(name: "Day 1", exercises: [hang])])
      ]
    )
    XCTAssertEqual(PlanValidator.validate(plan), [])
    let log = try SessionLog.start(
      plan: plan, weekNumber: 1, dayName: "Day 1",
      context: LoadContext(references: [:], bodyweightKg: 80),
      startedAt: Date(timeIntervalSince1970: 1_700_000_000)
    )
    let logged = try XCTUnwrap(log.exercises.first)
    XCTAssertEqual(logged.kind, .timedIntervals)
    XCTAssertEqual(logged.note, "grip set")
    XCTAssertEqual(logged.sets.map(\.targetDurationSeconds), [7, 10])
    XCTAssertEqual(logged.sets.map(\.targetRIR), [0, 0])
    XCTAssertEqual(logged.sets.map(\.targetNote), ["7 s max", "10 s"])
    XCTAssertEqual(logged.sets.map(\.targetKg), [80, 80])
    XCTAssertEqual(logged.sets.map(\.targetRestSeconds), [90, 90])

    // TimedHold requires a duration; validation reports it when absent.
    var invalid = plan
    invalid.weeks[0].days[0].exercises[0].kind = .timedHold
    invalid.weeks[0].days[0].exercises[0].sets[0].durationSeconds = nil
    XCTAssertTrue(
      PlanValidator.validate(invalid).contains {
        if case .invalidDuration(let lift, _) = $0 { return lift == "Hang" }
        return false
      })
  }

  func testBodyweightPlusAddedResolvesNegativeAddedLoad() throws {
    let context = LoadContext(bodyweightKg: 80)
    XCTAssertEqual(
      try LoadResolution.resolve(.bodyweightPlusAdded(addedKg: 10), context: context), 90)
    XCTAssertEqual(
      try LoadResolution.resolve(.bodyweightPlusAdded(addedKg: -20), context: context), 60)
    XCTAssertEqual(
      try LoadResolution.resolve(
        .bodyweightPlusAdded(addedKg: -20), context: context, roundingStepKg: 2.5), 60)

    let pullUp = Exercise(
      lift: "Weighted pull-up",
      setCount: .fixed(1),
      sets: [SetPrescription(load: .bodyweightPlusAdded(addedKg: -15), reps: 6, restSeconds: 120)],
      restSeconds: .fixed(120),
      kind: .bodyweightPlusAdded
    )
    let plan = Plan(
      name: "Assisted",
      weeks: [
        PlanWeek(
          number: 1, block: "B",
          days: [TrainingDay(name: "Day 1", exercises: [pullUp])])
      ]
    )
    let log = try SessionLog.start(
      plan: plan, weekNumber: 1, dayName: "Day 1", context: context,
      startedAt: Date(timeIntervalSince1970: 1_700_000_000)
    )
    XCTAssertEqual(log.exercises.first?.kind, .bodyweightPlusAdded)
    XCTAssertEqual(log.exercises.first?.sets.first?.targetKg, 65)
  }

  func testVariantsOrderReferencesAndSchedules() throws {
    let exercise = Exercise(
      lift: "Finger hang",
      setCount: .fixed(3),
      sets: [SetPrescription(load: .percentOfReference(lift: "Half", percent: 80), reps: 1, restSeconds: 60)],
      restSeconds: .fixed(60),
      kind: .timedIntervals,
      variants: [
        ExerciseVariant(name: "Open", referenceKey: "Open", order: 2),
        ExerciseVariant(name: "Half", referenceKey: "Half", order: 1),
      ],
      variantSchedule: .alternatingWithinSet
    )
    let plan = Plan(
      name: "Variants", references: ["Half": 50, "Open": 45], weeks: []
    )
    let ordered = ExerciseVariants.ordered(exercise, weekNumber: 1)
    XCTAssertEqual(ordered.map(\.name), ["Half", "Open"], "explicit order wins")
    let assignments = ExerciseVariants.assignments(
      for: exercise, weekNumber: 1, setCount: 3)
    XCTAssertEqual(assignments.map(\.variant.name), ["Half", "Open", "Half"])
    XCTAssertEqual(assignments.map { $0.referenceKey }, ["Half", "Open", "Half"])
    XCTAssertEqual(
      assignments.map { plan.referenceKg(for: $0.referenceKey) }, [50, 45, 50])
    XCTAssertEqual(
      exercise.variantAssignments(weekNumber: 1).map { $0.variant.name },
      ["Half", "Open", "Half"])

    var byWeek = exercise
    byWeek.variantSchedule = .alternatingFirstByWeek
    XCTAssertEqual(
      ExerciseVariants.ordered(byWeek, weekNumber: 1).map(\.name), ["Half", "Open"])
    XCTAssertEqual(
      ExerciseVariants.ordered(byWeek, weekNumber: 2).map(\.name), ["Open", "Half"])
    XCTAssertEqual(
      ExerciseVariants.ordered(byWeek, weekNumber: 3).map(\.name), ["Half", "Open"])

    var single = exercise
    single.variantSchedule = .single
    XCTAssertEqual(ExerciseVariants.ordered(single, weekNumber: 2).map(\.name), ["Half"])
  }

  func testSupersetAndContrastPairGroupingsWithIntraPairPause() {
    let day = TrainingDay(
      name: "Contrast",
      exercises: [
        Exercise(
          lift: "Heavy Squat",
          sets: [SetPrescription(load: .absoluteKg(100), reps: 3, restSeconds: 120)]),
        Exercise(
          lift: "Jump Squat",
          sets: [SetPrescription(load: .bodyweight, reps: 6, restSeconds: 60)]),
        Exercise(
          lift: "Row",
          sets: [SetPrescription(load: .absoluteKg(50), reps: 8, restSeconds: 90)]),
      ],
      groups: [
        ExerciseGrouping(
          kind: .contrastPair,
          exerciseNames: ["Heavy Squat", "Jump Squat"],
          intraPairPauseSeconds: 30),
        ExerciseGrouping(kind: .superset, exerciseNames: ["Heavy Squat", "Row"]),
      ]
    )
    XCTAssertTrue(
      ExerciseGroupingResolver.formsContrastPair(
        heavy: "Heavy Squat", explosive: "Jump Squat", in: day))
    XCTAssertFalse(
      ExerciseGroupingResolver.formsContrastPair(
        heavy: "Jump Squat", explosive: "Heavy Squat", in: day))
    XCTAssertEqual(
      ExerciseGroupingResolver.partnerOrder(for: "Jump Squat", in: day),
      ["Heavy Squat", "Jump Squat"])
    XCTAssertEqual(ExerciseGroupingResolver.groups(containing: "Heavy Squat", in: day).count, 2)
    let contrast = ExerciseGroupingResolver.groups(containing: "Heavy Squat", in: day)
      .first { $0.kind == .contrastPair }!
    XCTAssertEqual(ExerciseGroupingResolver.intraPairPauseSeconds(for: contrast), 30)
  }

  // MARK: - (c) references, total-load resolution, tests, cycles

  func testReferenceValueRoundTripAndLegacyFallback() throws {
    let date = Date(timeIntervalSince1970: 1_700_000_000)
    let record = ReferenceValue(
      kg: 105, kind: .estimated, date: date, source: "day 15",
      appliesToTotalLoad: true, referenceBodyweightKg: 80,
      estimatedFromWeightKg: 95, estimatedFromReps: 5)
    let data = try JSONEncoder().encode(record)
    let decoded = try JSONDecoder().decode(ReferenceValue.self, from: data)
    XCTAssertEqual(decoded, record)

    var plan = Plan(name: "Refs", references: ["Bench Press": 100], weeks: [])
    XCTAssertEqual(plan.referenceKg(for: "Bench Press"), 100)
    XCTAssertEqual(plan.referenceValue(for: "Bench Press"), ReferenceValue(kg: 100))
    XCTAssertFalse(plan.totalLoadReferenceLifts.contains("Bench Press"))
    plan.referenceRecords = ["Pull-up": record]
    XCTAssertEqual(plan.totalLoadReferenceLifts, ["Pull-up"])
    XCTAssertEqual(plan.totalLoadReferenceBodyweights, ["Pull-up": 80])
    XCTAssertEqual(plan.referenceKg(for: "Pull-up"), 105)
    XCTAssertEqual(
      plan.effectiveReferences,
      ["Bench Press": 100, "Pull-up": 105])
  }

  func testTotalLoadReferenceResolvesAddedLoadIncludingNegative() throws {
    let plan = Plan(
      name: "Total load",
      references: [:],
      weeks: [
        PlanWeek(
          number: 1, block: "B",
          days: [
            TrainingDay(
              name: "Day 1",
              exercises: [
                Exercise(
                  lift: "Pull-up",
                  setCount: .fixed(3),
                  sets: [
                    SetPrescription(
                      load: .percentOfReference(lift: "Pull-up", percent: 100),
                      reps: 5, restSeconds: 120),
                    SetPrescription(
                      load: .percentOfReference(lift: "Pull-up", percent: 80),
                      reps: 5, restSeconds: 120),
                    SetPrescription(
                      load: .percentOfReference(lift: "Pull-up", percent: 50),
                      reps: 5, restSeconds: 120),
                  ],
                  restSeconds: .fixed(120),
                  kind: .bodyweightPlusAdded)
              ])
          ])
      ],
      referenceRecords: [
        "Pull-up": ReferenceValue(
          kg: 105, kind: .direct, date: Date(timeIntervalSince1970: 1_700_000_000),
          source: "start test", appliesToTotalLoad: true, referenceBodyweightKg: 80)
      ]
    )
    XCTAssertEqual(PlanValidator.validate(plan), [])
    // Session bodyweight differs (85 kg) but total-load formulas use the
    // reference-day bodyweight (80 kg): 100% = 25 added, 80% = 4 added,
    // 50% = -27.5 added (negative assisted/unloaded).
    let log = try SessionLog.start(
      plan: plan, weekNumber: 1, dayName: "Day 1",
      context: LoadContext(references: [:], bodyweightKg: 85),
      startedAt: Date(timeIntervalSince1970: 1_700_000_000)
    )
    XCTAssertEqual(log.exercises.first?.sets.map { $0.targetKg }, [25, 4, -27.5])

    // Direct resolver form with and without a per-lift reference bodyweight.
    let context = LoadContext(
      references: ["Pull-up": 105], bodyweightKg: 85,
      totalLoadReferenceLifts: ["Pull-up"], referenceBodyweightByLift: ["Pull-up": 80])
    XCTAssertEqual(
      try LoadResolution.resolve(
        .percentOfReference(lift: "Pull-up", percent: 50), context: context), -27.5)
    XCTAssertEqual(
      try LoadResolution.resolve(
        .bodyweightPlusAdded(addedKg: -20), context: context), 65)
    let withSessionWeight = LoadContext(
      references: ["Pull-up": 105], bodyweightKg: 80,
      totalLoadReferenceLifts: ["Pull-up"])
    XCTAssertEqual(
      try LoadResolution.resolve(
        .percentOfReference(lift: "Pull-up", percent: 100), context: withSessionWeight), 25)
  }

  func testTestDayRecordingUsesBrzyckiAndRequiresConfirmation() throws {
    let date = Date(timeIntervalSince1970: 1_700_100_000)
    var plan = Plan(name: "Test", references: ["Bench Press": 100], weeks: [])
    let result = TestResult(
      lift: "Bench Press", date: date, weightKg: 90, reps: 5, source: "day 15")
    let proposal = try ReferenceUpdates.proposal(for: result, in: plan)
    let expectedEstimate = LoadResolution.brzyckiOneRepMax(weightKg: 90, reps: 5)
    XCTAssertEqual(proposal.previousKg, 100)
    XCTAssertEqual(proposal.proposedKg, expectedEstimate, accuracy: 0.0001)
    XCTAssertEqual(proposal.kind, .estimated)
    XCTAssertEqual(proposal.brzyckiEstimateKg, expectedEstimate)
    XCTAssertEqual(proposal.weightKg, 90)
    XCTAssertEqual(proposal.reps, 5)
    XCTAssertEqual(proposal.source, "day 15")

    XCTAssertThrowsError(
      try ReferenceUpdates.apply(proposal, to: plan, confirmed: false)
    ) { error in
      XCTAssertEqual(error as? ReferenceUpdateError, .confirmationRequired(lift: "Bench Press"))
    }
    XCTAssertThrowsError(
      try ReferenceUpdates.record(result, in: plan, confirmed: false)
    ) { error in
      XCTAssertEqual(error as? ReferenceUpdateError, .confirmationRequired(lift: "Bench Press"))
    }
    XCTAssertNil(plan.referenceRecords?["Bench Press"], "plan stays untouched without confirmation")

    let (updated, recordedProposal) = try ReferenceUpdates.record(
      result, in: plan, confirmed: true)
    XCTAssertEqual(recordedProposal, proposal)
    XCTAssertEqual(updated.referenceKg(for: "Bench Press"), expectedEstimate)
    let record = try XCTUnwrap(updated.referenceRecords?["Bench Press"])
    XCTAssertEqual(record.kind, .estimated)
    XCTAssertEqual(record.date, date)
    XCTAssertEqual(record.source, "day 15")
    XCTAssertEqual(record.estimatedFromWeightKg, 90)
    XCTAssertEqual(record.estimatedFromReps, 5)
    XCTAssertEqual(record.kg, expectedEstimate)
    XCTAssertFalse(record.appliesToTotalLoad)

    // Direct 1RM test.
    let direct = try ReferenceUpdates.record(
      TestResult(
        lift: "Deadlift", date: date, directOneRepMaxKg: 180, source: "max test"),
      in: updated, confirmed: true)
    XCTAssertEqual(direct.plan.referenceKg(for: "Deadlift"), 180)
    XCTAssertEqual(direct.proposal.kind, .direct)
    XCTAssertEqual(direct.plan.referenceRecords?["Deadlift"]?.kind, .direct)

    // Total-load test records the reference-day bodyweight and per-lift setting.
    let pull = try ReferenceUpdates.record(
      TestResult(
        lift: "Pull-up", date: date, weightKg: 25, reps: 5,
        appliesToTotalLoad: true, bodyweightKg: 80),
      in: direct.plan, confirmed: true)
    XCTAssertEqual(pull.plan.totalLoadReferenceLifts, ["Pull-up"])
    XCTAssertEqual(pull.plan.referenceRecords?["Pull-up"]?.referenceBodyweightKg, 80)
    XCTAssertEqual(
      try XCTUnwrap(pull.plan.referenceRecords?["Pull-up"]?.kg),
      LoadResolution.brzyckiOneRepMax(weightKg: 25, reps: 5), accuracy: 0.0001)

    // Invalid test results are refused instead of producing a bad reference.
    XCTAssertThrowsError(
      try ReferenceUpdates.proposal(
        for: TestResult(lift: "Bench Press", date: date, weightKg: 0, reps: 5), in: plan)
    ) { error in
      XCTAssertEqual(error as? ReferenceUpdateError, .invalidTestResult(lift: "Bench Press"))
    }
    XCTAssertThrowsError(
      try ReferenceUpdates.proposal(
        for: TestResult(lift: "Bench Press", date: date, weightKg: 90, reps: 40), in: plan)
    ) { error in
      XCTAssertEqual(error as? ReferenceUpdateError, .invalidTestResult(lift: "Bench Press"))
    }
    XCTAssertThrowsError(
      try ReferenceUpdates.proposal(
        for: TestResult(lift: "Bench Press", date: date, directOneRepMaxKg: -5), in: plan)
    ) { error in
      XCTAssertEqual(
        error as? ReferenceUpdateError, .nonPositiveReference(lift: "Bench Press", kg: -5))
    }
  }

  func testCycleRestartPreservesOldCycleSnapshotAndOldLogs() throws {
    let firstCycleID = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!
    let secondCycleID = UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!
    let start = Date(timeIntervalSince1970: 1_700_000_000)
    let plan = Plan(
      name: "Cycles", references: ["Bench Press": 100],
      weeks: [
        PlanWeek(
          number: 1, block: "B",
          days: [
            TrainingDay(
              name: "Day 1",
              exercises: [
                Exercise(
                  lift: "Bench Press",
                  sets: [
                    SetPrescription(
                      load: .percentOfReference(lift: "Bench Press", percent: 80),
                      reps: 5, restSeconds: 120)
                  ])
              ])
          ])
      ],
      adjustmentRuleEnabled: true, cycleID: firstCycleID, cycleNumber: 1
    )
    let oldLog = try SessionLog.start(
      plan: plan, weekNumber: 1, dayName: "Day 1",
      context: LoadContext(references: plan.references, bodyweightKg: 80),
      startedAt: start)
    XCTAssertEqual(oldLog.exercises.first?.sets.first?.targetKg, 80)
    XCTAssertEqual(oldLog.cycleID, firstCycleID)
    XCTAssertEqual(oldLog.cycleNumber, 1)
    let sortedEncoder = JSONEncoder()
    sortedEncoder.outputFormatting = [.sortedKeys]
    let oldLogBytes = try sortedEncoder.encode(oldLog)

    // Updated references require explicit confirmation; without it nothing changes.
    XCTAssertThrowsError(
      try PlanCycle.restart(
        plan,
        newCycleID: secondCycleID,
        updatedReferences: ["Bench Press": ReferenceValue(kg: 110)],
        confirmed: false)
    ) { error in
      XCTAssertEqual(error as? ReferenceUpdateError, .confirmationRequired(lift: "*"))
    }

    let restarted = try PlanCycle.restart(
      plan,
      newCycleID: secondCycleID,
      updatedReferences: [
        "Bench Press": ReferenceValue(
          kg: 110, kind: .estimated, source: "cycle test")
      ],
      confirmed: true)
    XCTAssertEqual(restarted.cycleID, secondCycleID)
    XCTAssertEqual(restarted.cycleNumber, 2)
    XCTAssertEqual(restarted.referenceKg(for: "Bench Press"), 110)
    XCTAssertEqual(restarted.cycleHistory, [
      PlanCycleSnapshot(
        cycleID: firstCycleID, cycleNumber: 1, references: ["Bench Press": 100],
        referenceRecords: plan.referenceRecords)
    ])
    XCTAssertEqual(
      PlanCycle.cycleSummaries(in: restarted),
      [
        PlanCycleSummary(cycleID: firstCycleID, cycleNumber: 1, isCurrent: false),
        PlanCycleSummary(cycleID: secondCycleID, cycleNumber: 2, isCurrent: true),
      ])

    // Old log bytes are untouched; a new cycle log uses the updated reference
    // and cycle id/number.
    XCTAssertEqual(try sortedEncoder.encode(oldLog), oldLogBytes)
    XCTAssertEqual(oldLog.exercises.first?.sets.first?.targetKg, 80)
    let newLog = try SessionLog.start(
      plan: restarted, weekNumber: 1, dayName: "Day 1",
      context: LoadContext(references: restarted.references, bodyweightKg: 80),
      startedAt: start.addingTimeInterval(3600))
    XCTAssertEqual(newLog.exercises.first?.sets.first?.targetKg, 88)
    XCTAssertEqual(newLog.cycleID, secondCycleID)
    XCTAssertEqual(newLog.cycleNumber, 2)

    // Restarting without updated references needs no confirmation and still
    // snapshots the old cycle.
    let thirdID = UUID(uuidString: "CCCCCCCC-CCCC-CCCC-CCCC-CCCCCCCCCCCC")!
    let third = try PlanCycle.restart(restarted, newCycleID: thirdID)
    XCTAssertEqual(third.cycleNumber, 3)
    XCTAssertEqual(third.cycleHistory.count, 2)
    XCTAssertEqual(third.cycleHistory.last?.cycleNumber, 2)
    XCTAssertEqual(third.cycleHistory.last?.cycleID, secondCycleID)
    XCTAssertEqual(third.cycleHistory.last?.references["Bench Press"], 110)
  }
}
