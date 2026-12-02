import Foundation

/// Sampling policies shared by the checked animation reference and sprite clock.
enum MannequinStyle: String, Codable, CaseIterable, Sendable {
  case continuous, stepped, held

  // Continuous facing with the existing held-pose sample cadence.
  static let current: Self = .held

  static let poseInterval: Float = 1 / 12

  func drawnYaw(for yaw: Float) -> Float {
    guard self == .stepped else { return yaw }
    // Zero faces -Z. The fixed camera yaw is also a multiple of this 45-degree grid.
    let sector: Float = .pi / 4
    let snapped = (yaw / sector).rounded() * sector
    return atan2(sin(snapped), cos(snapped))
  }
}

#if DEBUG
  /// Measurements of the actual stage entities and sampled base pose, not the requested mode.
  struct MannequinPresentation: Codable, Sendable {
    let style: MannequinStyle
    let drawnYaw: Float
    let bodyYaw: Float
    let weaponYaw: Float
    let selectedClip: String
    let sampledPoseTime: Float
    let basePoseRevision: Int
    let rightGripGap: Float
    let leftGripGap: Float
    let enabled: Bool
  }
#endif
