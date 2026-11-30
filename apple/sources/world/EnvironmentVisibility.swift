import simd

/// Room eligibility is spatial; only the cutaway restoration carries a visual time hold.
struct EnvironmentVisibility {
  private(set) var insideBuilding = false
  private(set) var level = DungeonLayout.Level.ground

  mutating func update(position: SIMD2<Float>, level: DungeonLayout.Level) {
    self.level = level
    insideBuilding = DungeonLayout.interiorContains(position, level: level)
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

}
