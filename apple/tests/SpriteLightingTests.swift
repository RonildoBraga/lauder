import Foundation
import Testing
import simd

@testable import Lauder

struct SpriteLightingTests {
  private func lighting(
    origin: [Float] = [6, 6], size: Int = 2, colours: [[Float]]? = nil, valid: [Bool]? = nil
  ) -> SpriteLighting {
    .init(
      version: 1, outsideColour: [1, 0.8, 0.6], minimum: 0.1,
      floors: DungeonLayout.Level.allCases.map { level in
        .init(
          level: level.rawValue, origin: origin, cellSize: 1, width: size, height: size,
          colours: colours ?? Array(repeating: [0.4, 0.5, 0.6], count: size * size),
          valid: valid ?? Array(repeating: true, count: size * size))
      })
  }

  @Test func bilinearTintRenormalisesOnlyValidVisibleSamples() throws {
    let colours: [[Float]] = [[0.2, 0.4, 0.6], [0.4, 0.6, 0.8], [0.6, 0.8, 1], [0.8, 1, 0.2]]
    let field = lighting(colours: colours)
    try field.validate()
    let result = field.sample(at: [6.5, 6.5], level: .ground, shortcutOpen: false)
    #expect(simd_distance(result, [0.5, 0.7, 0.65]) < 0.00001)
    let partial = lighting(colours: colours, valid: [true, true, true, false])
    #expect(
      simd_distance(
        partial.sample(at: [6.5, 6.5], level: .ground, shortcutOpen: false), [0.4, 0.6, 0.8])
        < 0.00001)
  }

  @Test func theHouseWallStopsBrightSamplesFromBleedingInside() throws {
    let field = lighting(
      origin: [1.5, -4.5], colours: [[0.2, 0.3, 0.4], [1, 1, 1], [0.2, 0.3, 0.4], [1, 1, 1]])
    try field.validate()
    let colour = field.sample(at: [1.8, -4], level: .ground, shortcutOpen: false)
    #expect(simd_distance(colour, [0.2, 0.3, 0.4]) < 0.00001)
  }

  @Test func uncoveredCellsStayReadableAndNonfinitePositionsCannotIndexTheGrid() throws {
    let field = lighting(
      size: 3, valid: [false, false, false, false, false, false, false, false, true])
    try field.validate()
    #expect(
      field.sample(at: [6.2, 6.2], level: .ground, shortcutOpen: false) == SIMD3(repeating: 0.1))
    #expect(
      field.sample(at: [.infinity, 0], level: .ground, shortcutOpen: false) == SIMD3(repeating: 0.1)
    )
    #expect(
      field.sample(at: [.greatestFiniteMagnitude, 0], level: .ground, shortcutOpen: false).x
        .isFinite)
  }

  @Test func malformedOrUnboundedFieldsFailBeforeRendering() throws {
    let baseline: [String: Any] = [
      "version": 1, "outsideColour": [1, 1, 1], "minimum": 0.1,
      "floors": [-1, 0, 1].map { level in
        [
          "level": level, "origin": [6, 6], "cellSize": 1, "width": 2, "height": 2,
          "colours": Array(repeating: [0.5, 0.5, 0.5], count: 4),
          "valid": [true, true, true, true],
        ] as [String: Any]
      },
    ]
    _ = try SpriteLighting.load(data: JSONSerialization.data(withJSONObject: baseline))
    let invalid: [String: Any] = [
      "version": 2, "minimum": -0.1, "outsideColour": [1, 1], "floors": [],
    ]
    for key in ["version", "minimum", "outsideColour", "floors"] {
      var value = baseline
      value[key] = invalid[key]
      #expect(throws: (any Error).self) {
        try SpriteLighting.load(data: JSONSerialization.data(withJSONObject: value))
      }
    }
    var value = baseline
    var floors = value["floors"] as! [[String: Any]]
    floors[0]["width"] = Int.max
    value["floors"] = floors
    #expect(throws: (any Error).self) {
      try SpriteLighting.load(data: JSONSerialization.data(withJSONObject: value))
    }
  }

  @Test func authoritativeHeroMembershipOverridesThePresentationPosition() {
    let field = lighting()
    var state = SpriteLighting.TintState()
    let fighter = DuelFighter(position: [-5, -4], yaw: 0, health: 100)
    let colour = state.update(
      fighter: fighter, lighting: field, shortcutOpen: false, inside: false, deltaTime: 0)
    #expect(colour == SIMD3(1, 0.8, 0.6))
  }

  @Test func stairTintBlendsItsTwoFloorsAndTransitionsAreSmoothed() throws {
    let colours: [[Float]] = [[0.2, 0.2, 0.3], [0.4, 0.4, 0.4], [0.6, 0.5, 0.4]]
    let field = SpriteLighting(
      version: 1, outsideColour: [1, 0.8, 0.6], minimum: 0.1,
      floors: DungeonLayout.Level.allCases.map { level in
        .init(
          level: level.rawValue, origin: [-20, -10], cellSize: 0.5, width: 51, height: 31,
          colours: Array(repeating: colours[level.rawValue + 1], count: 51 * 31),
          valid: Array(repeating: true, count: 51 * 31))
      })
    try field.validate()
    for stair in DungeonLayout.stairs {
      let fighter = DuelFighter(
        position: (stair.start + stair.end) / 2,
        location: .init(level: stair.from, stair: stair.id), yaw: 0, health: 100)
      let from = colours[stair.from.rawValue + 1]
      let to = colours[stair.to.rawValue + 1]
      let expected = SIMD3((from[0] + to[0]) / 2, (from[1] + to[1]) / 2, (from[2] + to[2]) / 2)
      #expect(
        simd_distance(field.colour(for: fighter, inside: true, shortcutOpen: false), expected)
          < 0.00001)
    }
    let simple = lighting()
    let fighter = DuelFighter(position: [6.5, 6.5], yaw: 0, health: 100)
    var state = SpriteLighting.TintState()
    let outside = state.update(
      fighter: fighter, lighting: simple, shortcutOpen: false, inside: false, deltaTime: 0)
    let first = state.update(
      fighter: fighter, lighting: simple, shortcutOpen: false, inside: true, deltaTime: 1 / 60)
    #expect(first.x < outside.x && first.x > 0.4)
    let second = state.update(
      fighter: fighter, lighting: simple, shortcutOpen: false, inside: true, deltaTime: 1 / 60)
    #expect(second.x < first.x && second.x > 0.4)
  }

  @Test func outdoorsDoesNotSampleAnIndoorFloor() throws {
    let field = lighting()
    let fighter = DuelFighter(position: [6.5, 6.5], yaw: 0, health: 100)
    #expect(field.colour(for: fighter, inside: false, shortcutOpen: false) == SIMD3(1, 0.8, 0.6))
  }
}
