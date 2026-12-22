import XCTest

@testable import WorkoutCore

final class SerializationTests: XCTestCase {
  func testRoundTripIdentity() throws {
    let plan = TestPlans.valid()
    let data = try PlanCodec.encode(plan)
    let decoded = try PlanCodec.decode(data)
    XCTAssertEqual(decoded, plan)
  }

  func testRoundTripIdentityViaJSONString() throws {
    // File transport (spec §6.2): encode -> UTF-8 string -> decode must be identity too.
    let plan = TestPlans.valid()
    let data = try PlanCodec.encode(plan)
    let jsonString = try XCTUnwrap(String(data: data, encoding: .utf8))
    let decoded = try PlanCodec.decode(Data(jsonString.utf8))
    XCTAssertEqual(decoded, plan)
  }

  func testSchemaVersionCarriedInPayload() throws {
    let plan = TestPlans.valid()
    let data = try PlanCodec.encode(plan)
    // The version lives in the payload, not only in the Swift type.
    let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    let carried = (object["schemaVersion"] as? NSNumber)?.intValue
    XCTAssertEqual(carried, PlanFormat.currentSchemaVersion)
    XCTAssertEqual(try PlanCodec.decode(data).schemaVersion, PlanFormat.currentSchemaVersion)
  }

  func testUnsupportedSchemaVersionRefused() throws {
    // Future and past versions are refused rather than misread; migrations land
    // with the persistence step (spec §7.3).
    for version in [0, PlanFormat.currentSchemaVersion + 1] {
      var stale = TestPlans.valid()
      stale.schemaVersion = version
      let data = try PlanCodec.encode(stale)
      XCTAssertThrowsError(try PlanCodec.decode(data)) { error in
        XCTAssertEqual(
          error as? PlanSerializationError,
          .unsupportedSchemaVersion(found: version, current: PlanFormat.currentSchemaVersion)
        )
      }
    }
  }

  func testMalformedPayloadRefused() {
    XCTAssertThrowsError(try PlanCodec.decode(Data("not a plan".utf8)))
  }

  func testAllLoadBasesSurviveRoundTrip() throws {
    // Every LoadBasis case decodes back to the same case (synthesized Codable).
    let bases: [LoadBasis] = [
      .absoluteKg(102.5),
      .percentOfReference(lift: "Back Squat", percent: 72.5),
      .percentOfTotalLoad(percent: 60),
      .bodyweight,
    ]
    for basis in bases {
      var mutated = TestPlans.valid()
      mutated.weeks[0].days[0].exercises[0].sets[0].load = basis
      let data = try PlanCodec.encode(mutated)
      let decoded = try PlanCodec.decode(data)
      XCTAssertEqual(decoded.weeks[0].days[0].exercises[0].sets[0].load, basis)
    }
  }
}
