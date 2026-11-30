import simd

/// The simulation owns room eligibility. Doorway body overlap enters before a shroud can
/// intersect the hero; leaving waits for clearance, without revealing adjacent solid facades.
struct InteriorMembership: Sendable {
  static let exitClearance: Float = 0.3
  private(set) var inside = false

  init() {}

  init(position: SIMD2<Float>, level: DungeonLayout.Level) {
    update(position: position, level: level)
  }

  mutating func update(position: SIMD2<Float>, level: DungeonLayout.Level) {
    guard position.x.isFinite, position.y.isFinite else { return }
    if DungeonLayout.interiorContains(position, level: level) {
      inside = true
    } else {
      // Portal planes may sit in the wall thickness beyond a room's inner volume edge.
      // Use the same actual opening and body-fit band as guard exposure on either side.
      inside = DungeonLayout.isExposedAtExteriorDoor(
        position, level: level, clearance: inside ? Self.exitClearance : 0)
    }
  }
}
