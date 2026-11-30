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

  /// Outside, moving limbs and equipment must not erase a wall beside the collision body.
  /// Outside anchors are presentation evidence only; exterior architecture remains opaque.
  func cutawayPoints(at hero: SIMD3<Float>, sprite: [SIMD3<Float>]?) -> [SIMD3<Float>] {
    let core = [hero + [0, 0.95, 0], hero + [0, 1.7, 0]]
    return insideBuilding ? (sprite ?? [hero + [0, 0.15, 0]] + core) : core
  }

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

  /// Exact for parallel rays: can a blocker hide any point of the fixed body envelope?
  /// The ray through blocker-minus-body is the Minkowski slab test. Normalising the direction
  /// keeps epsilon in world metres; zero axes require overlap instead of division by zero.
  static func obstructs(
    minimum: SIMD3<Float>, maximum: SIMD3<Float>,
    bodyMinimum: SIMD3<Float>, bodyMaximum: SIMD3<Float>, towardCamera: SIMD3<Float>,
    epsilon: Float = 0.01
  ) -> Bool {
    guard epsilon.isFinite, epsilon >= 0,
      (0..<3).allSatisfy({ axis in
        minimum[axis].isFinite && maximum[axis].isFinite
          && bodyMinimum[axis].isFinite && bodyMaximum[axis].isFinite
          && towardCamera[axis].isFinite && minimum[axis] <= maximum[axis]
          && bodyMinimum[axis] <= bodyMaximum[axis]
      })
    else { return false }
    let scale = max(abs(towardCamera.x), max(abs(towardCamera.y), abs(towardCamera.z)))
    guard scale > 0 else { return false }
    let direction = simd_normalize(towardCamera / scale)
    let low = minimum - bodyMaximum
    let high = maximum - bodyMinimum
    var near: Float = 0
    var far = Float.infinity
    for axis in 0..<3 {
      guard low[axis].isFinite, high[axis].isFinite else { return false }
      if direction[axis] == 0 {
        guard low[axis] <= 0, high[axis] >= 0 else { return false }
      } else {
        let first = low[axis] / direction[axis]
        let last = high[axis] / direction[axis]
        near = max(near, min(first, last))
        far = min(far, max(first, last))
        guard far - near > epsilon else { return false }
      }
    }
    return far - near > epsilon
  }

  /// Full-sprite protection between point rays. Cache once per presentation, not once per wall.
  struct Silhouette {
    private let projection: CameraProjection
    private let hull: [SIMD2<Float>]
    private let minimum: SIMD3<Float>
    private let maximum: SIMD3<Float>
    private let farthestDepth: Float

    init?(points: [SIMD3<Float>], projection: CameraProjection) {
      guard let first = points.first else { return nil }
      let projected = points.compactMap { projection.screen(ofWorld: $0) }
      guard projected.count == points.count else { return nil }
      self.projection = projection
      hull = Self.convexHull(projected)
      guard hull.count >= 3 else { return nil }
      minimum = points.reduce(first, simd_min)
      maximum = points.reduce(first, simd_max)
      let forward = simd_normalize(projection.target - projection.eye)
      farthestDepth = points.map { simd_dot($0 - projection.eye, forward) }.max()!
    }

    func obstructs(minimum low: SIMD3<Float>, maximum high: SIMD3<Float>) -> Bool {
      let forward = simd_normalize(projection.target - projection.eye)
      // Screen overlap is not enough: stop at the actor on each camera-facing world axis.
      // A long wall's unrelated near corner must not hide its far side behind the hero.
      for axis in 0..<3 {
        let fromHigh =
          projection.orthographicHeight != nil
          ? forward[axis] <= 0 : projection.eye[axis] > high[axis]
        let fromLow =
          projection.orthographicHeight != nil
          ? forward[axis] >= 0 : projection.eye[axis] < low[axis]
        if fromHigh && minimum[axis] > high[axis] { return false }
        if fromLow && maximum[axis] < low[axis] { return false }
      }
      var corners: [SIMD3<Float>] = []
      for x in [low.x, high.x] {
        for y in [low.y, high.y] {
          for z in [low.z, high.z] { corners.append([x, y, z]) }
        }
      }
      guard corners.map({ simd_dot($0 - projection.eye, forward) }).min()! < farthestDepth - 0.05
      else { return false }
      let projected = corners.compactMap { projection.screen(ofWorld: $0) }
      guard projected.count == corners.count else { return false }
      let blocker = Self.convexHull(projected)
      return !Self.separates(hull, from: blocker) && !Self.separates(blocker, from: hull)
    }

    private static func convexHull(_ points: [SIMD2<Float>]) -> [SIMD2<Float>] {
      let sorted = Set(points).sorted { $0.x == $1.x ? $0.y < $1.y : $0.x < $1.x }
      guard sorted.count > 2 else { return sorted }
      func half(_ points: [SIMD2<Float>]) -> [SIMD2<Float>] {
        var result: [SIMD2<Float>] = []
        for point in points {
          while result.count >= 2 {
            let a = result[result.count - 1] - result[result.count - 2]
            let b = point - result[result.count - 1]
            if a.x * b.y - a.y * b.x > 0 { break }
            result.removeLast()
          }
          result.append(point)
        }
        return result
      }
      return Array(half(sorted).dropLast()) + half(Array(sorted.reversed())).dropLast()
    }

    private static func separates(_ polygon: [SIMD2<Float>], from other: [SIMD2<Float>]) -> Bool {
      for index in polygon.indices {
        let edge = polygon[(index + 1) % polygon.count] - polygon[index]
        let normal = SIMD2(-edge.y, edge.x)
        let a = polygon.map { simd_dot($0, normal) }
        let b = other.map { simd_dot($0, normal) }
        if a.max()! < b.min()! || b.max()! < a.min()! { return true }
      }
      return false
    }
  }
}
