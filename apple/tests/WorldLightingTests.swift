import Foundation
import RealityKit
import Testing
import UIKit
import simd

@testable import Lauder

@MainActor
struct WorldLightingTests {
  private func document() throws -> [String: Any] {
    try #require(JSONSerialization.jsonObject(with: Game.worldData()) as? [String: Any])
  }

  private func changed(_ edit: (inout [String: Any]) -> Void) throws -> Data {
    var value = try document()
    edit(&value)
    return try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
  }

  private func changedLighting(_ edit: (inout [String: Any]) -> Void) throws -> Data {
    try changed { document in
      var lighting = document["lighting"] as! [String: Any]
      edit(&lighting)
      document["lighting"] = lighting
    }
  }

  @Test func requiredSunsetProfileRejectsMissingRolesAndUnknownFields() throws {
    let missing = try changed { $0.removeValue(forKey: "lighting") }
    #expect(throws: WorldDefinition.Failure.self) { try WorldDefinition.load(data: missing) }
    for name in ["version", "id", "exposure", "key", "fill"] {
      let data = try changedLighting { $0.removeValue(forKey: name) }
      #expect(throws: WorldDefinition.Failure.self) { try WorldDefinition.load(data: data) }
    }
    let extraRole = try changedLighting { $0["rim"] = $0["key"] }
    #expect(throws: WorldDefinition.Failure.self) { try WorldDefinition.load(data: extraRole) }
    for field in ["direction", "colour", "energy", "position"] {
      let data = try changedLighting { lighting in
        var key = lighting["key"] as! [String: Any]
        if field == "position" {
          key[field] = [0, 4, 0]
        } else {
          key.removeValue(forKey: field)
        }
        lighting["key"] = key
      }
      #expect(throws: WorldDefinition.Failure.self) { try WorldDefinition.load(data: data) }
    }
  }

  @Test func profileAndLightRangesRejectInvalidAuthoredData() throws {
    let profileMutations: [(String, Any)] = [
      ("version", 2), ("id", "other"), ("exposure", -4.001), ("exposure", 4.001),
    ]
    for (field, value) in profileMutations {
      let data = try changedLighting { $0[field] = value }
      #expect(throws: WorldDefinition.Failure.self) { try WorldDefinition.load(data: data) }
    }
    let lightMutations: [(String, Any)] = [
      ("direction", [0, 0, 0]), ("direction", [0, -2, 0]), ("direction", [0, -1]),
      ("direction", [0, -1.001, 0]), ("colour", [-0.001, 0.5, 1]),
      ("colour", [0, 0.5, 1.001]), ("colour", [1, 1]),
      ("energy", 0), ("energy", -1), ("energy", 20.001),
    ]
    for role in ["key", "fill"] {
      for (field, value) in lightMutations {
        let data = try changedLighting { lighting in
          var light = lighting[role] as! [String: Any]
          light[field] = value
          lighting[role] = light
        }
        #expect(throws: WorldDefinition.Failure.self) { try WorldDefinition.load(data: data) }
      }
    }
  }

  @Test func boundedProfilesKeepTheirValuesRatherThanNormalizingOrClamping() throws {
    for exposure: Float in [-4, 4] {
      let data = try changedLighting { lighting in
        lighting["exposure"] = exposure
        lighting["key"] = ["direction": [0, -1, 0], "colour": [1, 0, 0.5], "energy": 20]
        lighting["fill"] = ["direction": [0, 0, -1], "colour": [0, 0.5, 1], "energy": 0.001]
      }
      let profile = try WorldDefinition.load(data: data).lighting
      #expect(profile.exposure == exposure && profile.key.energy == 20)
      #expect(profile.key.direction == [0, -1, 0] && profile.key.colour == [1, 0, 0.5])
      #expect(profile.fill.direction == [0, 0, -1] && profile.fill.energy == 0.001)
    }
  }

  @Test func malformedLightingBlocksStartupBeforeConsumersAreCreated() throws {
    let data = try changedLighting { $0["exposure"] = 5 }
    let game = Game()
    var constructed = 0
    game.prepare(
      read: { data },
      build: {
        constructed += 1
        return GameWorld()
      })
    #expect(constructed == 0 && game.world == nil)
    #expect(game.failure == Game.assetFailureMessage)
  }

  @Test func nativeLightRolesUseExportedRayDirectionsColoursAndCalibratedEnergy() throws {
    let profile = try WorldDefinition.load(data: Game.worldData()).lighting
    #expect(profile.version == 1 && profile.id == "sunset")
    let stage = DuelStage()
    #expect(stage.root.children.filter { $0 is DirectionalLight }.count == 2)
    for (role, specification) in [("key", profile.key), ("fill", profile.fill)] {
      let light = try #require(
        stage.root.findEntity(named: "world.light.\(role)") as? DirectionalLight)
      let emitted = light.orientation(relativeTo: stage.root).act(SIMD3<Float>(0, 0, -1))
      let direction = SIMD3<Float>(
        specification.direction[0], specification.direction[1], specification.direction[2])
      #expect(simd_length(emitted - direction) < 0.0001)
      #expect(light.position(relativeTo: stage.root) == .zero)
      #expect(abs(light.light.intensity - specification.energy * 1_000) < 0.0001)
      var red: CGFloat = 0
      var green: CGFloat = 0
      var blue: CGFloat = 0
      var alpha: CGFloat = 0
      #expect(light.light.color.getRed(&red, green: &green, blue: &blue, alpha: &alpha))
      #expect(abs(Float(red) - specification.colour[0]) < 0.00001)
      #expect(abs(Float(green) - specification.colour[1]) < 0.00001)
      #expect(abs(Float(blue) - specification.colour[2]) < 0.00001 && alpha == 1)
    }
  }
}
