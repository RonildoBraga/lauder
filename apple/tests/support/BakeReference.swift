import Foundation

/// Test-only reading of the capture contract; the 3D app does not load an atlas.
struct BakeReference: Decodable {
  struct Frame: Decodable {
    let id: String
    let clip: String
    let yawDegrees: Float
    let poseTime: Float
    let phase: String?
    let phaseProgress: Float?
    let landmarks: [String: [Float]]
  }

  struct Assembly: Decodable {
    struct Equipment: Decodable {
      let bladeSize: [Float]
      let crossguardSize: [Float]
      let gripSize: [Float]
      let shieldSize: [Float]
      let weaponHeight: Float
      let hiltDistance: Float
      let gripOffset: Float
    }
    let equipment: Equipment
    let palette: [String: [Float]]
    let roughness: Float
    let metallic: Float
  }

  let frames: [Frame]
  let assembly: Assembly
}
