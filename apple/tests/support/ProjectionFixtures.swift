import simd

@testable import Lauder

/// Plane-intersection conveniences used only by projection regression tests.
extension CameraProjection {
  func ground(atScreen point: SIMD2<Float>, elevation: Float = 0) -> SIMD2<Float>? {
    guard elevation.isFinite, let ray = ray(atScreen: point), ray.direction.y < -0.0001,
      ray.origin.y > elevation
    else {
      return nil
    }
    let hit = ray.origin + ray.direction * ((elevation - ray.origin.y) / ray.direction.y)
    return SIMD2(hit.x, hit.z)
  }

  func screen(ofGround point: SIMD2<Float>, elevation: Float = 0) -> SIMD2<Float>? {
    screen(ofWorld: [point.x, elevation, point.y])
  }
}
