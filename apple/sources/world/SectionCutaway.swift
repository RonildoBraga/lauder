import simd

/// Value-only selection of sealed architectural sections. Rendering and collision keep their owners.
struct SectionCutaway: Sendable {
  struct Body: Sendable {
    let minimum: SIMD3<Float>
    let maximum: SIMD3<Float>

    init(minimum: SIMD3<Float>, maximum: SIMD3<Float>) {
      self.minimum = minimum
      self.maximum = maximum
    }

    init(at origin: SIMD3<Float>, radius: Float = DuelArena.radius, height: Float = 1.85) {
      let halfWidth = radius / sqrt(Float(2))
      minimum = origin - [halfWidth, 0, halfWidth]
      maximum = origin + [halfWidth, height, halfWidth]
    }

    func expanded(by margin: Float) -> Body {
      let amount = SIMD3<Float>(repeating: margin.isFinite ? max(0, margin) : 0)
      return Body(minimum: minimum - amount, maximum: maximum + amount)
    }

    fileprivate var isValid: Bool {
      (0..<3).allSatisfy {
        minimum[$0].isFinite && maximum[$0].isFinite && minimum[$0] <= maximum[$0]
      }
    }

    fileprivate func clearance(_ margin: Float, towardCamera: SIMD3<Float>) -> Body {
      // Expand only camera-facing sides: the far sides must stay inside the collision circle.
      let shift = SIMD3<Float>(
        towardCamera.x.sign == .minus ? -margin : margin,
        towardCamera.y.sign == .minus ? -margin : margin,
        towardCamera.z.sign == .minus ? -margin : margin)
      return Body(
        minimum: minimum + simd_min(shift, .zero), maximum: maximum + simd_max(shift, .zero))
    }
  }

  struct Section: Sendable {
    let minimum: SIMD3<Float>
    let maximum: SIMD3<Float>
    /// Absolute world heights, ascending; the lowest entry is the retained base/cap.
    let levels: [Float]
    /// Actual full-state pieces, so terraced roofs do not become one fictitious tall box.
    let occluders: [Body]

    init(
      minimum: SIMD3<Float>, maximum: SIMD3<Float>, levels: [Float], occluders: [Body]? = nil
    ) {
      self.minimum = minimum
      self.maximum = maximum
      self.levels = Array(Set(levels.filter { $0.isFinite && $0 > minimum.y && $0 < maximum.y }))
        .sorted()
      self.occluders = occluders ?? [Body(minimum: minimum, maximum: maximum)]
    }
  }

  static let restoreDelay: Float = 0.5
  static let restoreMargin: Float = 0.15
  private(set) var height: Float?
  private(set) var clearTime: Float = 0
  private var presented = false
  private var pendingRestoration: Float?

  mutating func reset() { self = SectionCutaway() }

  mutating func update(
    section: Section, bodies: [Body], projection: CameraProjection, deltaTime: Float
  ) {
    // An immutable fixture needs an initial result at dt=0; subsequent paused updates freeze.
    if !presented {
      height = Self.desiredHeight(section: section, bodies: bodies, projection: projection)
      presented = true
      return
    }
    guard deltaTime.isFinite, deltaTime > 0 else { return }
    let dt = min(deltaTime, 0.1)
    let desired = Self.desiredHeight(section: section, bodies: bodies, projection: projection)
    let current = height ?? .infinity
    let target = desired ?? .infinity
    if target <= current {
      height = desired
      clearTime = 0
      pendingRestoration = nil
      return
    }
    let safe = Self.desiredHeight(
      section: section, bodies: bodies, projection: projection, clearance: Self.restoreMargin)
    let candidate = safe ?? .infinity
    guard candidate > current else {
      clearTime = 0
      pendingRestoration = nil
      return
    }
    if pendingRestoration != candidate {
      pendingRestoration = candidate
      clearTime = 0
    }
    clearTime += dt
    if clearTime + 0.000001 >= Self.restoreDelay {
      height = safe
      clearTime = 0
      pendingRestoration = nil
    }
  }

  /// Highest section line whose closed volume leaves every relevant body unobstructed.
  /// If even the base blocks the view, retain it; the caller must diagnose that layout case.
  static func desiredHeight(
    section: Section, bodies: [Body], projection: CameraProjection, clearance: Float = 0
  ) -> Float? {
    guard !section.levels.isEmpty else { return nil }
    let direction = projection.eye - projection.target
    func blocked(_ minimum: SIMD3<Float>, _ maximum: SIMD3<Float>) -> Bool {
      bodies.contains {
        let body = clearance > 0 ? $0.clearance(clearance, towardCamera: direction) : $0
        return obstructs(minimum: minimum, maximum: maximum, body: body, projection: projection)
      }
    }
    guard section.occluders.contains(where: { blocked($0.minimum, $0.maximum) }) else { return nil }
    for height in section.levels.reversed() {
      let maximum = SIMD3(section.maximum.x, height, section.maximum.z)
      if !blocked(section.minimum, maximum) { return height }
    }
    return section.levels[0]
  }

  static func obstructs(
    minimum: SIMD3<Float>, maximum: SIMD3<Float>, body: Body, projection: CameraProjection
  ) -> Bool {
    guard body.isValid, Body(minimum: minimum, maximum: maximum).isValid else { return false }
    if projection.orthographicHeight != nil {
      return parallelObstructs(
        minimum: minimum, maximum: maximum, body: body,
        towardCamera: projection.eye - projection.target)
    }
    // The retained Debug perspective control uses conservative screen rectangles. Exact slab
    // selection belongs to the fixed orthographic game camera, never a perspective eye ray.
    let toward = projection.target - projection.eye
    guard toward.indices.allSatisfy({ toward[$0].isFinite }), simd_length_squared(toward) > 0.000001
    else { return false }
    let forward = simd_normalize(toward)
    let absoluteForward = SIMD3<Float>(abs(forward.x), abs(forward.y), abs(forward.z))
    let blockerNear =
      simd_dot((minimum + maximum) / 2 - projection.eye, forward)
      - simd_dot((maximum - minimum) / 2, absoluteForward)
    let bodyFar =
      simd_dot((body.minimum + body.maximum) / 2 - projection.eye, forward)
      + simd_dot((body.maximum - body.minimum) / 2, absoluteForward)
    guard bodyFar > 0, blockerNear < bodyFar - 0.01 else { return false }
    func rectangle(_ low: SIMD3<Float>, _ high: SIMD3<Float>) -> (SIMD2<Float>, SIMD2<Float>)? {
      var a = SIMD2<Float>(repeating: .infinity)
      var b = SIMD2<Float>(repeating: -.infinity)
      for x in [low.x, high.x] {
        for y in [low.y, high.y] {
          for z in [low.z, high.z] {
            guard let p = projection.screen(ofWorld: [x, y, z]) else { return nil }
            a = simd_min(a, p)
            b = simd_max(b, p)
          }
        }
      }
      return (a, b)
    }
    guard let a = rectangle(minimum, maximum), let b = rectangle(body.minimum, body.maximum)
    else { return true }
    return a.0.x <= b.1.x && a.1.x >= b.0.x && a.0.y <= b.1.y && a.1.y >= b.0.y
  }

  /// Exact positive-ray intersection with blocker-minus-body (a Minkowski AABB).
  static func parallelObstructs(
    minimum: SIMD3<Float>, maximum: SIMD3<Float>, body: Body, towardCamera: SIMD3<Float>
  ) -> Bool {
    guard body.isValid, Body(minimum: minimum, maximum: maximum).isValid,
      towardCamera.indices.allSatisfy({ towardCamera[$0].isFinite })
    else { return false }
    let scale = max(abs(towardCamera.x), abs(towardCamera.y), abs(towardCamera.z))
    guard scale > 0 else { return false }
    let direction = simd_normalize(towardCamera / scale)
    let low = minimum - body.maximum
    let high = maximum - body.minimum
    var near: Float = 0
    var far = Float.infinity
    for axis in 0..<3 {
      guard low[axis].isFinite, high[axis].isFinite else { return false }
      if direction[axis] == 0 {
        guard low[axis] <= 0, high[axis] >= 0 else { return false }
      } else {
        let a = low[axis] / direction[axis]
        let b = high[axis] / direction[axis]
        near = max(near, min(a, b))
        far = min(far, max(a, b))
        guard far - near > 0.01 else { return false }
      }
    }
    return far - near > 0.01
  }
}
