import simd

/// Fixed orientation with smooth translation: follow the hero or frame the focused duel.
struct CameraRig {
  static let followRate: Float = 8

  let offset: SIMD3<Float>
  let fieldOfView: Float
  let orthographicHeight: Float?
  private(set) var target: SIMD3<Float>

  init(
    offset: SIMD3<Float>, fieldOfView: Float, over point: SIMD2<Float>,
    orthographicHeight: Float? = nil, elevation: Float = 0
  ) {
    self.offset = offset
    self.fieldOfView = fieldOfView
    self.orthographicHeight = orthographicHeight
    target = [point.x, elevation.isFinite ? elevation + 0.85 : 0.85, point.y]
  }

  var eye: SIMD3<Float> { target + offset }

  mutating func update(
    hero: SIMD2<Float>, enemy: SIMD2<Float>, isFocused: Bool, heroElevation: Float = 0,
    enemyElevation: Float = 0, deltaTime: Float
  ) {
    guard deltaTime.isFinite, deltaTime > 0,
      let wanted = Self.composition(
        hero: hero, enemy: enemy, isFocused: isFocused, heroElevation: heroElevation,
        enemyElevation: enemyElevation)
    else { return }
    // Exponential damping has the same response at 30 Hz and 60 Hz; it never overshoots.
    let amount = 1 - exp(-Self.followRate * deltaTime)
    target += (wanted - target) * amount
  }

  mutating func reset(
    hero: SIMD2<Float>, enemy: SIMD2<Float>, isFocused: Bool, heroElevation: Float = 0,
    enemyElevation: Float = 0
  ) {
    guard
      let wanted = Self.composition(
        hero: hero, enemy: enemy, isFocused: isFocused, heroElevation: heroElevation,
        enemyElevation: enemyElevation)
    else {
      return
    }
    target = wanted
  }

  func projection(aspect: Float) -> CameraProjection {
    CameraProjection(
      eye: eye, target: target, fieldOfView: fieldOfView, aspect: aspect,
      orthographicHeight: orthographicHeight)
  }

  private static func composition(
    hero: SIMD2<Float>, enemy: SIMD2<Float>, isFocused: Bool, heroElevation: Float,
    enemyElevation: Float
  ) -> SIMD3<Float>? {
    guard hero.x.isFinite, hero.y.isFinite, heroElevation.isFinite else { return nil }
    var point = hero
    var elevation = heroElevation
    if isFocused {
      guard enemy.x.isFinite, enemy.y.isFinite, enemyElevation.isFinite else { return nil }
      point = hero / 2 + enemy / 2
      elevation = heroElevation / 2 + enemyElevation / 2
    }
    return [point.x, elevation + 0.85, point.y]
  }
}
