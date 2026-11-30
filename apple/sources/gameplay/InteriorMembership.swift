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
      // Circle/segment distance also covers partial overlap near either jamb. Requiring
      // the entire body to fit between jambs would introduce a second flicker boundary.
      let radius = DuelArena.radius + PartyMotion.skin + (inside ? Self.exitClearance : 0)
      inside =
        level == .ground
        && DungeonLayout.doorways.contains { doorway in
          guard doorway.spaces.contains("outdoors") else { return false }
          let offset = position - doorway.centre
          let across = doorway.alongX ? offset.x : offset.y
          let depth = doorway.alongX ? offset.y : offset.x
          let beyondEnd = max(0, abs(across) - doorway.width / 2)
          return depth * depth + beyondEnd * beyondEnd <= radius * radius
        }
    }
  }
}
