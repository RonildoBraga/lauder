import simd

/// Visual-only state: building membership is stable at door edges, while the simulation owns floors.
struct EnvironmentVisibility {
  private(set) var insideBuilding = false
  private(set) var level = DungeonLayout.Level.ground

  mutating func update(position: SIMD2<Float>, level: DungeonLayout.Level) {
    self.level = level
    let bounds = DungeonLayout.buildingBounds
    let margin: Float = insideBuilding ? 0.3 : 0
    insideBuilding =
      level != .ground
      || PartyMotion.Box(
        minimum: bounds.minimum - SIMD2(repeating: margin),
        maximum: bounds.maximum + SIMD2(repeating: margin)
      ).contains(position)
  }

  var hidesRoof: Bool { insideBuilding }

  func hidesStorey(_ candidate: DungeonLayout.Level) -> Bool {
    if candidate == .cellar { return level != .cellar }
    if level == .cellar { return true }
    return insideBuilding && level == .ground && candidate == .upper
  }

  func hidesStair(_ stair: DungeonLayout.Stair) -> Bool {
    level != stair.from && level != stair.to
  }

  /// A projection-correct segment ends at each protected point. Orthographic rays have separate
  /// origins, so using a perspective line from the camera eye would miss edge-of-screen blockers.
  static func obstructs(
    minimum: SIMD3<Float>, maximum: SIMD3<Float>, points: [SIMD3<Float>],
    projection: CameraProjection
  ) -> Bool {
    points.contains { point in
      guard let screen = projection.screen(ofWorld: point),
        let ray = projection.ray(atScreen: screen),
        let entry = projection.entry(along: ray, minimum: minimum, maximum: maximum)
      else { return false }
      let parameter =
        simd_dot(point - ray.origin, ray.direction)
        / simd_length_squared(ray.direction)
      return entry < parameter - 0.05
    }
  }
}
