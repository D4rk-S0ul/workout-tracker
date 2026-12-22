@testable import WorkoutCore

/// Realistic sample plans shared by the test files. `valid()` covers all four
/// LoadBasis cases, two weeks (hypertrophy + test) and a test day.
enum TestPlans {
  static func valid() -> Plan {
    Plan(
      name: "14-week climbing block",
      references: ["Back Squat": 140, "Bench Press": 100, "Deadlift": 180],
      weeks: [
        PlanWeek(
          number: 1,
          block: "hypertrophy",
          days: [
            TrainingDay(
              name: "Lower A",
              exercises: [
                Exercise(
                  lift: "Back Squat",
                  sets: [
                    SetPrescription(
                      load: .percentOfReference(lift: "Back Squat", percent: 72.5), reps: 8,
                      restSeconds: 180
                    ),
                    SetPrescription(load: .absoluteKg(102.5), reps: 8, restSeconds: 180),
                  ]
                ),
                Exercise(
                  lift: "Pull-ups",
                  sets: [SetPrescription(load: .bodyweight, reps: 6, restSeconds: 120)]
                ),
              ]
            ),
            TrainingDay(
              name: "Upper A",
              exercises: [
                Exercise(
                  lift: "Bench Press",
                  sets: [
                    SetPrescription(
                      load: .percentOfReference(lift: "Bench Press", percent: 80), reps: 5,
                      restSeconds: 240
                    )
                  ]
                ),
                Exercise(
                  lift: "Weighted dip",
                  sets: [
                    SetPrescription(load: .percentOfTotalLoad(percent: 60), reps: 6, restSeconds: 150)
                  ]
                ),
              ]
            ),
          ]
        ),
        PlanWeek(
          number: 2,
          block: "test",
          days: [
            TrainingDay(
              name: "Test day",
              isTestDay: true,
              exercises: [
                Exercise(
                  lift: "Deadlift",
                  sets: [
                    SetPrescription(
                      load: .percentOfReference(lift: "Deadlift", percent: 85), reps: 3,
                      restSeconds: 300
                    )
                  ]
                ),
              ]
            ),
          ]
        ),
      ]
    )
  }
}
