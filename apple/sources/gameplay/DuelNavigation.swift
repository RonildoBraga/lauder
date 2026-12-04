import simd

/// Each actor owns its occupied floor and any continuous ramp traversal.
struct DuelLocation: Equatable, Sendable {
  var level: DungeonLayout.Level = .ground
  var stair: Int?

  /// A ramp is the visible connection between both endpoint floors, in either direction.
  var connectedLevels: Set<DungeonLayout.Level> {
    guard let stair else { return [level] }
    return [DungeonLayout.stairs[stair].from, DungeonLayout.stairs[stair].to]
  }

  func elevation(at position: SIMD2<Float>) -> Float {
    stair.map { DungeonLayout.stairs[$0].elevation(at: position) }
      ?? DungeonLayout.level(level).elevation
  }
}

/// Shared movement, contact clearance and a small authored doorway/stair visibility graph.
enum DuelSpace: Sendable {
  case flat([PartyMotion.Box])
  case house(shortcutOpen: Bool)

  struct WarningPatch: Sendable {
    let bounds: PartyMotion.Box
    let location: DuelLocation
    let obstacles: [PartyMotion.Box]

    func elevation(at point: SIMD2<Float>) -> Float { location.elevation(at: point) }
  }

  struct WarningSurface: Sendable {
    let patches: [WarningPatch]
    var floors: [PartyMotion.Box] { patches.map(\.bounds) }
  }

  private struct Node: Sendable {
    let position: SIMD2<Float>
    let level: DungeonLayout.Level
    var portal: Int?
  }
  private struct Graph: Sendable {
    let motions: [DungeonLayout.Level: PartyMotion]
    let nodes: [Node]
    let neighbours: [[Int]]
  }
  private static let closed = makeGraph(shortcutOpen: false)
  private static let open = makeGraph(shortcutOpen: true)
  private static let ramps = DungeonLayout.stairs.map {
    PartyMotion(radius: DuelArena.radius, obstacles: Array($0.collision.prefix(2)))
  }
  private var graph: Graph {
    if case .house(let open) = self { return open ? Self.open : Self.closed }
    preconditionFailure("Flat arenas do not use the house graph")
  }
  private static let landing: Float = DuelArena.radius + PartyMotion.skin + 0.06

  func collision(at location: DuelLocation) -> PartyMotion {
    switch self {
    case .flat(let obstacles): return PartyMotion(radius: DuelArena.radius, obstacles: obstacles)
    case .house:
      return location.stair.map { Self.ramps[$0] } ?? graph.motions[location.level]!
    }
  }

  func move(
    from position: SIMD2<Float>, location: inout DuelLocation, delta: SIMD2<Float>,
    sliding: Bool = true
  ) -> SIMD2<Float> {
    guard delta.x.isFinite, delta.y.isFinite, simd_length_squared(delta) > 0 else {
      return position
    }
    if case .flat = self {
      let motion = collision(at: location)
      return sliding
        ? motion.resolve(start: position, delta: delta)
        : motion.resolveStraight(start: position, delta: delta)
    }
    // Small spatial steps cannot skip a landing even for a committed displacement.
    let count = max(1, Int(min(512, ceil(simd_length(delta) / 0.08))))
    let part = delta / Float(count)
    var point = position
    for _ in 0..<count {
      if location.stair == nil,
        let stair = DungeonLayout.stairs.first(where: {
          $0.entry(from: location.level, at: point, movement: simd_normalize(part))
        })
      {
        location.stair = stair.id
      }
      var travel = part
      if let id = location.stair {
        let stair = DungeonLayout.stairs[id]
        let rise =
          DungeonLayout.level(stair.to).elevation - DungeonLayout.level(stair.from).elevation
        let slope = stair.length / sqrt(stair.length * stair.length + rise * rise)
        travel = stair.direction * simd_dot(part, stair.direction) * slope
      }
      let motion = collision(at: location)
      point =
        sliding
        ? motion.resolve(start: point, delta: travel)
        : motion.resolveStraight(start: point, delta: travel)
      if let id = location.stair {
        let stair = DungeonLayout.stairs[id]
        let progress = stair.progress(at: point)
        let clearance = (DuelArena.radius + PartyMotion.skin + 0.01) / stair.length
        if progress <= -clearance, simd_dot(part, stair.direction) < 0 {
          location = DuelLocation(level: stair.from)
        } else if progress >= 1 + clearance, simd_dot(part, stair.direction) > 0 {
          location = DuelLocation(level: stair.to)
        }
      }
    }
    return point
  }

  func sameSurface(
    _ a: DuelLocation, at first: SIMD2<Float>, _ b: DuelLocation, at second: SIMD2<Float>
  ) -> Bool {
    guard abs(a.elevation(at: first) - b.elevation(at: second)) < 1.4 else { return false }
    if a.stair == nil && b.stair == nil { return a.level == b.level }
    if let stair = a.stair, let other = b.stair { return stair == other }
    let stair = DungeonLayout.stairs[(a.stair ?? b.stair)!]
    let floor = a.stair == nil ? a.level : b.level
    return floor == stair.from || floor == stair.to
  }

  func canContact(from actor: DuelFighter, to target: DuelFighter) -> Bool {
    guard sameSurface(actor.location, at: actor.position, target.location, at: target.position),
      abs(
        actor.location.elevation(at: actor.position)
          - target.location.elevation(at: target.position))
        <= 0.8
    else { return false }
    switch self {
    case .flat:
      return collision(at: actor.location).canTraverse(from: actor.position, to: target.position)
    case .house:
      if let ramp = actor.location.stair, target.location.stair == ramp {
        return Self.ramps[ramp].canTraverse(from: actor.position, to: target.position)
      }
      let floor = actor.location.stair == nil ? actor.location.level : target.location.level
      guard let ramp = actor.location.stair ?? target.location.stair else {
        // A shared planar elevation does not bridge a physical stair opening.
        return graph.motions[floor]!.canTraverse(
          from: actor.position, to: target.position)
      }
      return PartyMotion(
        radius: DuelArena.radius, obstacles: contactObstacles(on: floor, ramp: ramp)
      )
      .canTraverse(from: actor.position, to: target.position)
    }
  }

  /// Separate planar/ramp patches prevent interpolation across a hinge or stacked storeys.
  /// The presentation clips each patch to the accepted attack's possible height interval.
  func warningSurface(at location: DuelLocation) -> WarningSurface {
    switch self {
    case .flat(let obstacles):
      return WarningSurface(patches: [
        WarningPatch(
          bounds: .init(
            minimum: [-DuelArena.halfWidth, -DuelArena.halfDepth],
            maximum: [DuelArena.halfWidth, DuelArena.halfDepth]),
          location: location, obstacles: obstacles)
      ])
    case .house:
      var patches: [WarningPatch] = []
      func addFloor(_ level: DungeonLayout.Level, ramp: Int? = nil) {
        let obstacles =
          ramp.map { contactObstacles(on: level, ramp: $0) }
          ?? DungeonLayout.obstacles(shortcutOpen: shortcutOpen, level: level)
        for bounds in Self.floorPatches(on: level) {
          patches.append(
            WarningPatch(
              bounds: bounds, location: DuelLocation(level: level),
              obstacles: obstacles))
        }
      }
      if let id = location.stair {
        let stair = DungeonLayout.stairs[id]
        // Real endpoint floors provide the full reachable fan once a ray clears the rails;
        // attack geometry, walls and its height interval bound the actual warning extent.
        addFloor(stair.from, ramp: id)
        addFloor(stair.to, ramp: id)
        patches.append(
          WarningPatch(
            bounds: stair.corridor, location: location,
            obstacles: Array(stair.collision.prefix(2))))
      } else {
        addFloor(location.level)
        for stair in DungeonLayout.stairs
        where stair.from == location.level || stair.to == location.level {
          // A committed lunge can enter the ramp. Keep its full sloped patch here; the
          // renderer's start/end height interval admits only the potentially hittable band.
          patches.append(
            WarningPatch(
              bounds: stair.corridor,
              location: DuelLocation(level: location.level, stair: stair.id),
              obstacles: contactObstacles(on: location.level, ramp: stair.id)))
        }
      }
      return WarningSurface(patches: patches)
    }
  }

  private var shortcutOpen: Bool {
    if case .house(let open) = self { return open }
    return false
  }

  private func contactObstacles(on level: DungeonLayout.Level, ramp: Int) -> [PartyMotion.Box] {
    var result = DungeonLayout.level(level).walls.map(\.bounds)
    if level == .ground && !shortcutOpen { result.append(DungeonLayout.shortcutGate.bounds) }
    for stair in DungeonLayout.stairs
    where (stair.from == level || stair.to == level) && stair.id != ramp {
      result.append(stair.corridor)
    }
    // Side rails are physical clearance; the old end caps are not real landing barriers.
    return result + DungeonLayout.stairs[ramp].collision.prefix(2)
  }

  private static func floorPatches(on level: DungeonLayout.Level) -> [PartyMotion.Box] {
    var result = DungeonLayout.level(level).floors
    for stair in DungeonLayout.stairs where stair.from == level || stair.to == level {
      result = result.flatMap { subtract(stair.corridor, from: $0) }
    }
    return result
  }

  private static func subtract(_ hole: PartyMotion.Box, from floor: PartyMotion.Box)
    -> [PartyMotion.Box]
  {
    let low = simd_max(floor.minimum, hole.minimum)
    let high = simd_min(floor.maximum, hole.maximum)
    guard low.x < high.x && low.y < high.y else { return [floor] }
    return [
      PartyMotion.Box(minimum: floor.minimum, maximum: [low.x, floor.maximum.y]),
      PartyMotion.Box(minimum: [high.x, floor.minimum.y], maximum: floor.maximum),
      PartyMotion.Box(minimum: [low.x, floor.minimum.y], maximum: [high.x, low.y]),
      PartyMotion.Box(minimum: [low.x, high.y], maximum: [high.x, floor.maximum.y]),
    ].filter { $0.minimum.x < $0.maximum.x && $0.minimum.y < $0.maximum.y }
  }

  func waypoint(from actor: DuelFighter, to target: DuelFighter) -> SIMD2<Float>? {
    if case .flat = self {
      return collision(at: actor.location).canTraverse(from: actor.position, to: target.position)
        ? target.position : nil
    }
    if actor.location.stair == target.location.stair,
      actor.location.stair != nil || actor.location.level == target.location.level,
      collision(at: actor.location).canTraverse(from: actor.position, to: target.position)
    {
      return target.position
    }
    let graph = graph
    let count = graph.nodes.count
    var distances = Array(repeating: Float.infinity, count: count)
    var previous = Array(repeating: -1, count: count)
    var visited = Array(repeating: false, count: count)
    func connects(_ actor: DuelFighter, _ node: Node) -> Bool {
      if let stair = actor.location.stair { return node.portal == stair }
      return actor.location.level == node.level
        && graph.motions[node.level]!.canTraverse(
          from: actor.position, to: node.position)
    }
    func distance(_ actor: DuelFighter, _ node: Node) -> Float {
      let rise =
        actor.location.elevation(at: actor.position) - DungeonLayout.level(node.level).elevation
      return sqrt(simd_distance_squared(actor.position, node.position) + rise * rise)
    }
    for index in 0..<count where connects(actor, graph.nodes[index]) {
      distances[index] = distance(actor, graph.nodes[index])
    }
    for _ in 0..<count {
      guard
        let index = (0..<count).filter({ !visited[$0] }).min(by: { distances[$0] < distances[$1] }),
        distances[index].isFinite
      else { break }
      visited[index] = true
      for next in graph.neighbours[index] {
        let a = graph.nodes[index]
        let b = graph.nodes[next]
        let rise = DungeonLayout.level(a.level).elevation - DungeonLayout.level(b.level).elevation
        let candidate =
          distances[index] + sqrt(simd_distance_squared(a.position, b.position) + rise * rise)
        if candidate < distances[next] {
          distances[next] = candidate
          previous[next] = index
        }
      }
    }
    guard
      let end = (0..<count).filter({ connects(target, graph.nodes[$0]) && distances[$0].isFinite })
        .min(by: {
          distances[$0] + distance(target, graph.nodes[$0]) < distances[$1]
            + distance(target, graph.nodes[$1])
        })
    else { return nil }
    var route = [end]
    while let last = route.last, previous[last] >= 0 { route.append(previous[last]) }
    for index in route.reversed() {
      let node = graph.nodes[index]
      var point = node.position
      // Keep separate clear approach lanes instead of funnelling actors onto one stair point.
      if actor.location.stair == nil, actor.location.level == node.level, let id = node.portal {
        let stair = DungeonLayout.stairs[id]
        let side = SIMD2<Float>(-stair.direction.y, stair.direction.x)
        // Stay 1 cm inside Stair.entry's side margin, including Float rounding at a landing.
        let halfWidth = max(0, stair.width / 2 - DuelArena.radius - 0.035)
        let offset = min(halfWidth, max(-halfWidth, simd_dot(actor.position - point, side)))
        let lane = point + side * offset
        if graph.motions[node.level]!.canTraverse(from: actor.position, to: lane) {
          point = lane
        }
      }
      if simd_distance(actor.position, point) > 0.06 { return point }
    }
    return target.position
  }

  private static func makeGraph(shortcutOpen: Bool) -> Graph {
    let motions = Dictionary(
      uniqueKeysWithValues: DungeonLayout.levels.map { floor in
        (
          floor.id,
          PartyMotion(
            radius: DuelArena.radius,
            obstacles: DungeonLayout.obstacles(shortcutOpen: shortcutOpen, level: floor.id))
        )
      })
    var nodes: [Node] = []
    func add(_ point: SIMD2<Float>, level: DungeonLayout.Level, portal: Int? = nil) {
      guard motions[level]!.canTraverse(from: point, to: point) else { return }
      nodes.append(Node(position: point, level: level, portal: portal))
    }
    for door in DungeonLayout.doorways {
      let offset: SIMD2<Float> = door.alongX ? [0, 0.8] : [0.8, 0]
      add(door.centre - offset, level: .ground)
      add(door.centre + offset, level: .ground)
    }
    let building = DungeonLayout.buildingBounds
    for x in [building.minimum.x - 0.8, building.maximum.x + 0.8] {
      for y in [building.minimum.y - 0.8, building.maximum.y + 0.8] { add([x, y], level: .ground) }
    }
    for stair in DungeonLayout.stairs {
      add(stair.start - stair.direction * landing, level: stair.from, portal: stair.id)
      add(stair.end + stair.direction * landing, level: stair.to, portal: stair.id)
      for level in [stair.from, stair.to] {
        for x in [stair.corridor.minimum.x - 0.5, stair.corridor.maximum.x + 0.5] {
          for y in [stair.corridor.minimum.y - 0.5, stair.corridor.maximum.y + 0.5] {
            add([x, y], level: level)
          }
        }
      }
    }
    var neighbours = Array(repeating: [Int](), count: nodes.count)
    for i in nodes.indices {
      for j in nodes.indices where j > i {
        let a = nodes[i]
        let b = nodes[j]
        let joined =
          a.level == b.level
          ? motions[a.level]!.canTraverse(from: a.position, to: b.position)
          : a.portal != nil && a.portal == b.portal
        if joined {
          neighbours[i].append(j)
          neighbours[j].append(i)
        }
      }
    }
    return Graph(motions: motions, nodes: nodes, neighbours: neighbours)
  }
}
