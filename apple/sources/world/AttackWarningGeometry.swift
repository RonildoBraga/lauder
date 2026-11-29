import simd

/// Conservative presentation geometry; contact, attack timing and movement remain simulation rules.
enum AttackWarningGeometry {
  struct Triangle: Sendable {
    let a: SIMD2<Float>
    let b: SIMD2<Float>
    let c: SIMD2<Float>

    var vertices: [SIMD2<Float>] { [a, b, c] }
  }

  struct Envelope {
    let positions: [SIMD2<Float>]
    let indices: [UInt32]
    let boundary: [SIMD2<Float>]
  }

  static func envelope(reach: Float, halfAngle: Float, radius: Float, segments: Int) -> Envelope {
    let bands = 8
    let inner: Float = 0.6
    let outer = reach + radius
    var positions: [SIMD2<Float>] = []
    for band in 0...bands {
      let distance = inner + (outer - inner) * Float(band) / Float(bands)
      let angle = halfAngle + asin(radius / distance)
      for segment in 0...segments {
        let yaw = -angle + 2 * angle * Float(segment) / Float(segments)
        positions.append([sin(yaw) * distance, -cos(yaw) * distance])
      }
    }
    var indices: [UInt32] = []
    for band in 0..<bands {
      for segment in 0..<segments {
        let a = UInt32(band * (segments + 1) + segment)
        let b = a + UInt32(segments + 1)
        indices += [a, a + 1, b, a + 1, b + 1, b]
      }
    }
    var boundary = Array(positions[(bands * (segments + 1))...])
    for band in stride(from: bands - 1, through: 0, by: -1) {
      boundary.append(positions[band * (segments + 1) + segments])
    }
    for segment in stride(from: segments - 1, through: 0, by: -1) {
      boundary.append(positions[segment])
    }
    for band in 1..<bands { boundary.append(positions[band * (segments + 1)]) }
    return Envelope(positions: positions, indices: indices, boundary: boundary)
  }

  /// Subdivide the existing envelope, retaining only triangles with an interior certificate.
  /// The world-space result freezes to the accepted origin/direction; no per-frame clipping.
  static func reachable(
    envelope: Envelope, origin: SIMD2<Float>, direction: SIMD2<Float>,
    floors: [PartyMotion.Box], obstacles: [PartyMotion.Box], radius: Float
  ) -> [Triangle] {
    guard radius.isFinite, radius > 0, origin.x.isFinite, origin.y.isFinite,
      direction.x.isFinite, direction.y.isFinite, simd_length_squared(direction) > 0,
      floors.contains(where: { $0.contains(origin) }),
      PartyMotion(radius: radius, obstacles: obstacles).canTraverse(from: origin, to: origin)
    else { return [] }
    let rotation = simd_quatf(angle: atan2(-direction.x, -direction.y), axis: [0, 1, 0])
    let points = envelope.positions.map {
      let rotated = rotation.act(SIMD3<Float>($0.x, 0, $0.y))
      return origin + SIMD2(rotated.x, rotated.z)
    }
    var result: [Triangle] = []
    func retain(_ triangle: Triangle, subdivisions: Int) {
      if isReachable(triangle, from: origin, floors: floors, obstacles: obstacles, radius: radius) {
        result.append(triangle)
      } else if subdivisions > 0 {
        let ab = (triangle.a + triangle.b) / 2
        let bc = (triangle.b + triangle.c) / 2
        let ca = (triangle.c + triangle.a) / 2
        for child in [
          Triangle(a: triangle.a, b: ab, c: ca), Triangle(a: ab, b: triangle.b, c: bc),
          Triangle(a: ca, b: bc, c: triangle.c), Triangle(a: ab, b: bc, c: ca),
        ] {
          retain(child, subdivisions: subdivisions - 1)
        }
      }
    }
    for index in stride(from: 0, to: envelope.indices.count, by: 3) {
      retain(
        Triangle(
          a: points[Int(envelope.indices[index])], b: points[Int(envelope.indices[index + 1])],
          c: points[Int(envelope.indices[index + 2])]), subdivisions: 2)
    }
    return result
  }

  /// One convex floor contains all triangle vertices, certifying the drawn primitive's interior.
  /// The origin/triangle hull must stay inside the floor UNION and clear every obstacle by the
  /// shared circular radius+skin: every origin→interior-point segment lies in that hull. These
  /// are whole-region certificates, not selected samples. Floor seams may omit tiny pieces;
  /// an invalid/too-tight origin can truthfully leave no drawable part of the contact envelope.
  static func isReachable(
    _ triangle: Triangle, from origin: SIMD2<Float>, floors: [PartyMotion.Box],
    obstacles: [PartyMotion.Box], radius: Float
  ) -> Bool {
    let points = [origin] + triangle.vertices
    guard radius.isFinite, radius > 0, points.allSatisfy({ $0.x.isFinite && $0.y.isFinite }),
      floors.contains(where: { $0.contains(origin) }),
      floors.contains(where: { floor in triangle.vertices.allSatisfy { floor.contains($0) } })
    else { return false }
    let hull = convexHull(points.map { SIMD2<Double>(Double($0.x), Double($0.y)) })
    guard hull.count >= 3, floorUnionContains(hull, floors: floors) else { return false }
    // PartyMotion permits at least one micrometre, or one Float spacing at the origin,
    // to account for resolved-position rounding. Every origin→point query permits AT LEAST
    // this tolerance; endpoints at larger coordinates can only increase it.
    let tolerance = max(0.000001, Double(max(abs(origin.x), abs(origin.y)).ulp))
    let clearance = Double(radius) + Double(PartyMotion.skin) - tolerance
    let minimum = hull.reduce(hull[0], simd_min)
    let maximum = hull.reduce(hull[0], simd_max)
    return obstacles.allSatisfy { box in
      // The hull is inside its bounds. Bounds-to-wall distance is a lower bound on its
      // true distance, so far walls need no polygon/edge work and retain the same certificate.
      let dx = max(0, Double(box.minimum.x) - maximum.x, minimum.x - Double(box.maximum.x))
      let dy = max(0, Double(box.minimum.y) - maximum.y, minimum.y - Double(box.maximum.y))
      return dx * dx + dy * dy >= clearance * clearance
        || separationSquared(hull, from: box) >= clearance * clearance
    }
  }

  private typealias Vector = SIMD2<Double>

  private static func cross(_ a: Vector, _ b: Vector) -> Double { a.x * b.y - a.y * b.x }

  private static func convexHull(_ points: [Vector]) -> [Vector] {
    let sorted = points.sorted { $0.x == $1.x ? $0.y < $1.y : $0.x < $1.x }
    func chain(_ points: [Vector]) -> [Vector] {
      var result: [Vector] = []
      for point in points {
        while result.count >= 2,
          cross(result.last! - result[result.count - 2], point - result.last!) <= 0
        { result.removeLast() }
        result.append(point)
      }
      return result
    }
    return Array(chain(sorted).dropLast()) + Array(chain(Array(sorted.reversed())).dropLast())
  }

  /// Floor boxes partition the hull's bounds into rectangles whose open interiors have constant
  /// floor coverage. Exact convex separating axes rule out any hull overlap with an uncovered
  /// cell. This admits doorways across adjoining boxes without allowing a connector over void.
  private static func floorUnionContains(_ polygon: [Vector], floors: [PartyMotion.Box]) -> Bool {
    func contains(_ floor: PartyMotion.Box, _ point: Vector) -> Bool {
      point.x >= Double(floor.minimum.x) && point.x <= Double(floor.maximum.x)
        && point.y >= Double(floor.minimum.y) && point.y <= Double(floor.maximum.y)
    }
    if floors.contains(where: { floor in polygon.allSatisfy { contains(floor, $0) } }) {
      return true
    }
    let minimum = polygon.reduce(polygon[0], simd_min)
    let maximum = polygon.reduce(polygon[0], simd_max)
    func cuts(_ axis: Int) -> [Double] {
      let boundaries = floors.flatMap { [Double($0.minimum[axis]), Double($0.maximum[axis])] }
      return Array(
        Set(
          [minimum[axis], maximum[axis]]
            + boundaries.filter {
              $0 > minimum[axis] && $0 < maximum[axis]
            })
      ).sorted()
    }
    let xs = cuts(0)
    let ys = cuts(1)
    for x in 0..<(xs.count - 1) {
      for y in 0..<(ys.count - 1) {
        let low = Vector(xs[x], ys[y])
        let high = Vector(xs[x + 1], ys[y + 1])
        let middle = (low + high) / 2
        if floors.contains(where: { contains($0, middle) }) { continue }
        let corners = [low, Vector(high.x, low.y), high, Vector(low.x, high.y)]
        var axes: [Vector] = [[1, 0], [0, 1]]
        for index in polygon.indices {
          let edge = polygon[(index + 1) % polygon.count] - polygon[index]
          axes.append([-edge.y, edge.x])
        }
        let separated = axes.contains { axis in
          let a = polygon.map { simd_dot($0, axis) }
          let b = corners.map { simd_dot($0, axis) }
          return a.max()! <= b.min()! || b.max()! <= a.min()!
        }
        if !separated { return false }
      }
    }
    return true
  }

  private static func separationSquared(_ polygon: [Vector], from box: PartyMotion.Box) -> Double {
    let minimum = Vector(Double(box.minimum.x), Double(box.minimum.y))
    let maximum = Vector(Double(box.maximum.x), Double(box.maximum.y))
    let corners = [minimum, Vector(maximum.x, minimum.y), maximum, Vector(minimum.x, maximum.y)]
    if polygon.contains(where: { point in
      point.x >= minimum.x && point.x <= maximum.x && point.y >= minimum.y && point.y <= maximum.y
    }) {
      return 0
    }
    if corners.contains(where: { point in
      polygon.indices.allSatisfy {
        cross(polygon[($0 + 1) % polygon.count] - polygon[$0], point - polygon[$0]) >= 0
      }
    }) {
      return 0
    }
    var distance = Double.infinity
    for index in polygon.indices {
      let a = polygon[index]
      let b = polygon[(index + 1) % polygon.count]
      for side in corners.indices {
        let c = corners[side]
        let d = corners[(side + 1) % corners.count]
        let ab = b - a
        let cd = d - c
        let denominator = cross(ab, cd)
        if denominator != 0 {
          let t = cross(c - a, cd) / denominator
          let u = cross(c - a, ab) / denominator
          if t >= 0 && t <= 1 && u >= 0 && u <= 1 { return 0 }
        }
        distance = min(
          distance, pointSeparationSquared(a, c, d), pointSeparationSquared(b, c, d),
          pointSeparationSquared(c, a, b), pointSeparationSquared(d, a, b))
      }
    }
    return distance
  }

  private static func pointSeparationSquared(_ point: Vector, _ a: Vector, _ b: Vector) -> Double {
    let delta = b - a
    let length = simd_length_squared(delta)
    let fraction = length > 0 ? min(1, max(0, simd_dot(point - a, delta) / length)) : 0
    return simd_length_squared(point - (a + delta * fraction))
  }
}
