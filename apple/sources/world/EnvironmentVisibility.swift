import simd

/// Floor presentation consumes the simulation's room eligibility; it owns no doorway history.
struct EnvironmentVisibility {
  private(set) var insideBuilding = false
  private(set) var level = DungeonLayout.Level.ground

  mutating func update(level: DungeonLayout.Level, insideBuilding: Bool) {
    self.level = level
    self.insideBuilding = insideBuilding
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
