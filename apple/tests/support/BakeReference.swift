import Foundation

/// Independent test-only reading of the capture and depth-geometry contract.
struct BakeReference: Decodable {
  struct Box: Decodable {
    let name: String
    let position: [Float]
    let rotation: [Float]
    let size: [Float]
    let colour: [Float]
  }

  struct Frame: Decodable {
    let id: String
    let clip: String
    let yawDegrees: Float
    let poseTime: Float
    let phase: String?
    let phaseProgress: Float?
    let landmarks: [String: [Float]]
    let boxes: [Box]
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
      let shieldHoldPosition: [Float]
    }
    let equipment: Equipment
    let palette: [String: [Float]]
    let roughness: Float
    let metallic: Float
  }

  let frames: [Frame]
  let assembly: Assembly
}
