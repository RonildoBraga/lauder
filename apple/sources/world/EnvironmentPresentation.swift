import RealityKit
import UIKit
import simd

/// One small, fully resident greybox. Every entity here is visual; collision stays in shared rules.
@MainActor
final class EnvironmentPresentation {
  let root = Entity()
  private let roof = Entity()
  private let cellarContext = Entity()
  private var contextStrips: [(entity: Entity, minimum: SIMD3<Float>, maximum: SIMD3<Float>)] = []
  private var floorGroups: [DungeonLayout.Level: Entity] = [:]
  private var wallGroups: [DungeonLayout.Level: Entity] = [:]
  private var stairGroups: [Int: Entity] = [:]
  private var roofBounds: [(minimum: SIMD3<Float>, maximum: SIMD3<Float>)] = []
  private var wallTops:
    [(entity: Entity, minimum: SIMD3<Float>, maximum: SIMD3<Float>, building: Bool)] = []
  private var appearances: [ObjectIdentifier: Appearance] = [:]
  private var visibility = EnvironmentVisibility()
  private var presented = false
  private(set) var cutWallCount = 0
  private(set) var heroOccludedOutside = false
  var roofVisible: Bool { roof.isEnabled }
  private var textureBoxes: [HouseTexturePilot.Tracked] = []
  private var textureTask: Task<Void, Error>?
  private(set) var houseTexturesEnabled = false
  #if DEBUG
    var houseTextureSnapshot: HouseTexturePilot.Snapshot {
      HouseTexturePilot.snapshot(textureBoxes)
    }

  #endif
  func enableHouseTextures() async throws {
    if let textureTask {
      try await textureTask.value
      return
    }
    let task = Task {
      try await HouseTexturePilot.apply(textureBoxes)
      houseTexturesEnabled = true
    }
    textureTask = task
    do { try await task.value } catch {
      textureTask = nil
      throw error
    }
  }

  struct Appearance {
    var opacity: Float = 1
    var clearTime: Float = 0

    mutating func update(
      hidden: Bool, deltaTime: Float, immediate: Bool, delayRestore: Bool,
      visibleOpacity: Float = 1
    ) {
      let dt = deltaTime.isFinite ? max(0, min(deltaTime, 0.1)) : 0
      if hidden { clearTime = 0 } else { clearTime += dt }
      let target: Float =
        hidden || (delayRestore && clearTime < 0.18 && opacity < visibleOpacity)
        ? 0 : visibleOpacity
      if immediate || (target > 0 && target < 1 && opacity > target) {
        opacity = target
      } else {
        let step = dt / 0.15
        opacity = target < opacity ? max(target, opacity - step) : min(target, opacity + step)
      }
    }
  }

  init() {
    root.name = "environment"
    roof.name = "environment.roof"
    root.addChild(roof)
    for storey in DungeonLayout.levels {
      let floors = Entity()
      floors.name = "environment.floor.\(storey.id)"
      floorGroups[storey.id] = floors
      root.addChild(floors)
      let walls = Entity()
      walls.name = "environment.walls.\(storey.id)"
      wallGroups[storey.id] = walls
      root.addChild(walls)
      for (index, patch) in storey.floors.enumerated() {
        if storey.id == .ground {
          for (piece, outside) in partition(patch, at: DungeonLayout.buildingBounds) {
            let slab = slab(piece, elevation: storey.elevation, outside: outside)
            slab.name = "environment.ground.\(index).\(outside ? "outside" : "inside")"
            (outside ? root : floors).addChild(slab)
          }
        } else {
          floors.addChild(slab(patch, elevation: storey.elevation, outside: false))
        }
      }
      for (index, wall) in storey.walls.enumerated() {
        let size = wall.bounds.maximum - wall.bounds.minimum
        let centre = (wall.bounds.minimum + wall.bounds.maximum) / 2
        let baseHeight = min(wall.height, 0.28)
        let base = box(
          size: [size.x, baseHeight, size.y],
          position: [centre.x, storey.elevation + baseHeight / 2, centre.y],
          color: UIColor(red: 0.34, green: 0.32, blue: 0.28, alpha: 1))
        base.name = "environment.wall-base.\(storey.id).\(index)"
        let building = DungeonLayout.buildingBounds
        let shellBounds = PartyMotion.Box(
          minimum: building.minimum - SIMD2(repeating: 0.35),
          maximum: building.maximum + SIMD2(repeating: 0.35))
        let outside = storey.id == .ground && intersection(wall.bounds, shellBounds) == nil
        let owner = outside ? root : walls
        owner.addChild(base)
        let topHeight = wall.height - baseHeight
        guard topHeight > 0 else { continue }
        let top = box(
          size: [size.x, topHeight, size.y],
          position: [centre.x, storey.elevation + baseHeight + topHeight / 2, centre.y],
          color: UIColor(red: 0.58, green: 0.55, blue: 0.46, alpha: 1))
        top.name = "environment.wall-top.\(storey.id).\(index)"
        owner.addChild(top)
        wallTops.append(
          (
            top,
            [wall.bounds.minimum.x, storey.elevation + baseHeight, wall.bounds.minimum.y],
            [wall.bounds.maximum.x, storey.elevation + wall.height, wall.bounds.maximum.y],
            !outside
          ))
      }
    }
    addRoof(over: DungeonLayout.buildingBounds)
    buildStairs()
    buildCellarContext()
    // Flat painted areas communicate the house's living/work rooms without noncolliding furniture.
    let roomMarks: [(SIMD2<Float>, SIMD2<Float>, UIColor)] = [
      ([-2, -1.5], [4, 3], UIColor(red: 0.39, green: 0.32, blue: 0.23, alpha: 1)),
      ([-12.3, -4.5], [1.5, 2], UIColor(red: 0.28, green: 0.34, blue: 0.31, alpha: 1)),
    ]
    for (index, mark) in roomMarks.enumerated() {
      let (point, size, color) = mark
      let model = box(
        size: [size.x, 0.005, size.y], position: [point.x, 0.004, point.y], color: color)
      model.name = index == 0 ? "environment.workshop-mark" : "environment.service-mark"
      floorGroups[.ground]?.addChild(model)
    }
    #if DEBUG
      if UserDefaults.standard.bool(forKey: "LauderHouseExport") {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
          .appendingPathComponent("house-pilot-geometry.json")
        do {
          let encoder = JSONEncoder()
          encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
          try encoder.encode(houseTextureSnapshot).write(to: url, options: .atomic)
        } catch { assertionFailure("Cannot export house presentation: \(error)") }
      }
    #endif
  }

  func reset() {
    presented = false
    visibility = EnvironmentVisibility()
    appearances.removeAll(keepingCapacity: true)
    heroOccludedOutside = false
  }

  #if DEBUG
    /// Static house context for labelled calibration roots; not a simulated floor transition.
    func presentCalibration(
      fighter: DuelFighter, projection: CameraProjection,
      points: [SIMD3<Float>]
    ) {
      reset()
      visibility.update(position: fighter.position, level: fighter.location.level)
      let outside = !visibility.insideBuilding
      let hero = SIMD3<Float>(
        fighter.position.x, fighter.location.elevation(at: fighter.position), fighter.position.y)
      let protected = visibility.cutawayPoints(at: hero, sprite: points)
      let silhouette =
        visibility.insideBuilding
        ? EnvironmentVisibility.Silhouette(points: points, projection: projection) : nil
      apply(roof, hidden: visibility.hidesRoof, deltaTime: 0, immediateRestore: outside)
      for (level, group) in floorGroups {
        apply(group, hidden: visibility.hidesStorey(level), deltaTime: 0, immediateHide: true)
      }
      for (level, group) in wallGroups {
        apply(group, hidden: visibility.hidesStorey(level), deltaTime: 0, immediateHide: true)
      }
      for stair in DungeonLayout.stairs {
        if let group = stairGroups[stair.id] {
          apply(group, hidden: visibility.hidesStair(stair), deltaTime: 0, immediateHide: true)
        }
      }
      apply(
        cellarContext, hidden: fighter.location.level != .cellar,
        deltaTime: 0, immediateHide: true)
      for strip in contextStrips {
        let blocked =
          Self.contextOverlapsBody(
            minimum: strip.minimum, maximum: strip.maximum,
            body: [
              fighter.position.x, fighter.location.elevation(at: fighter.position),
              fighter.position.y,
            ],
            projection: projection)
          || (silhouette?.obstructs(minimum: strip.minimum, maximum: strip.maximum) ?? false)
        apply(strip.entity, hidden: blocked, deltaTime: 0, immediateHide: true)
      }
      for wall in wallTops {
        let blocked =
          visibility.insideBuilding && wall.building
          && (EnvironmentVisibility.obstructs(
            minimum: wall.minimum, maximum: wall.maximum, points: protected, projection: projection)
            || (silhouette?.obstructs(minimum: wall.minimum, maximum: wall.maximum) ?? false))
        apply(wall.entity, hidden: blocked, deltaTime: 0, immediateHide: true)
      }
      heroOccludedOutside = outside && exteriorObstructs(hero: hero, projection: projection)
      presented = true
    }
  #endif

  func present(
    _ run: DungeonRun, projection: CameraProjection, deltaTime: Float,
    heroVisualPoints: [SIMD3<Float>]? = nil
  ) {
    visibility.update(position: run.hero.position, level: run.visibilityLevel)
    let outside = !visibility.insideBuilding
    let hero: SIMD3<Float> = [run.hero.position.x, run.heroElevation, run.hero.position.y]
    var protected = visibility.cutawayPoints(at: hero, sprite: heroVisualPoints)
    let silhouette =
      visibility.insideBuilding
      ? heroVisualPoints.flatMap {
        EnvironmentVisibility.Silhouette(points: $0, projection: projection)
      }
      : nil
    var bodies = [hero]
    for opponent in run.visibleEnemies {
      let enemy = opponent.fighter
      let elevation = enemy.location.elevation(at: enemy.position)
      bodies.append([enemy.position.x, elevation, enemy.position.y])
      if visibility.insideBuilding {
        protected += [
          [enemy.position.x, elevation + 0.15, enemy.position.y],
          [enemy.position.x, elevation + 0.95, enemy.position.y],
          [enemy.position.x, elevation + 1.7, enemy.position.y],
        ]
      }
    }
    func obstructs(_ minimum: SIMD3<Float>, _ maximum: SIMD3<Float>) -> Bool {
      EnvironmentVisibility.obstructs(
        minimum: minimum, maximum: maximum,
        points: protected, projection: projection)
        || (silhouette?.obstructs(minimum: minimum, maximum: maximum) ?? false)
    }
    apply(
      cellarContext, hidden: visibility.level != .cellar, deltaTime: deltaTime,
      immediateHide: outside)
    for strip in contextStrips {
      let blocked =
        bodies.contains { body in
          Self.contextOverlapsBody(
            minimum: strip.minimum, maximum: strip.maximum, body: body, projection: projection)
        }
        || (silhouette?.obstructs(minimum: strip.minimum, maximum: strip.maximum) ?? false)
      // A thin overhead contour can pass between sparse point rays. Protect the whole projected
      // body, and remove a newly overlapping strip immediately rather than fading across a face.
      apply(
        strip.entity, hidden: blocked, deltaTime: deltaTime, delayRestore: true,
        immediateHide: true)
    }
    apply(
      roof, hidden: visibility.hidesRoof, deltaTime: deltaTime, delayRestore: true,
      immediateRestore: outside)
    let alertedIDs = Set(run.enemies.map(\.id))
    let threatFloors = Set(
      run.visibleEnemies.compactMap { opponent in
        alertedIDs.contains(opponent.id) && opponent.fighter.location.stair == nil
          ? opponent.fighter.location.level : nil
      })
    for (level, group) in floorGroups {
      let supportsThreat =
        run.hero.location.stair.map { id in
          let stair = DungeonLayout.stairs[id]
          return (level == stair.from || level == stair.to) && threatFloors.contains(level)
        } ?? false
      let aboveHero = DungeonLayout.level(level).elevation > run.heroElevation + 0.02
      // Keep an alerted landing opponent grounded without putting an opaque slab over the hero.
      let hidden = visibility.hidesStorey(level)
      apply(
        group, hidden: hidden && !supportsThreat, deltaTime: deltaTime,
        visibleOpacity: supportsThreat && aboveHero ? 0.22 : 1, immediateRestore: outside)
    }
    for (level, group) in wallGroups {
      apply(
        group, hidden: visibility.hidesStorey(level), deltaTime: deltaTime,
        immediateRestore: outside)
    }
    for stair in DungeonLayout.stairs {
      if let group = stairGroups[stair.id] {
        apply(group, hidden: visibility.hidesStair(stair), deltaTime: deltaTime)
      }
    }
    cutWallCount = 0
    for wall in wallTops {
      let nearby = bodies.contains { body in
        let position = SIMD2(body.x, body.z)
        let nearest = simd_clamp(
          position, SIMD2(wall.minimum.x, wall.minimum.z),
          SIMD2(wall.maximum.x, wall.maximum.z))
        return simd_distance(nearest, position) < 14
      }
      let obstructed =
        visibility.insideBuilding && wall.building && nearby
        && obstructs(wall.minimum, wall.maximum)
      apply(
        wall.entity, hidden: obstructed, deltaTime: deltaTime, delayRestore: true,
        immediateRestore: outside)
      if !wall.entity.isEnabled { cutWallCount += 1 }
    }
    heroOccludedOutside = outside && exteriorObstructs(hero: hero, projection: projection)
    presented = true
  }

  /// Report hero occlusion without revealing any other object behind opaque architecture.
  private func exteriorObstructs(hero: SIMD3<Float>, projection: CameraProjection) -> Bool {
    // Fit the far sides inside the collision circle, so pushing a visible wall cannot
    // activate the cue. Its camera-facing reach covers the body and held equipment.
    // A larger release envelope prevents toggling near roof/corner boundaries.
    let far = DuelArena.radius / sqrt(Float(2))
    let near: Float = heroOccludedOutside ? 0.9 : 0.6
    let minimum = hero + [-far, 0, -far]
    let maximum = hero + [near, 2, near]
    let towardCamera = simd_normalize(projection.eye - projection.target)
    func obstructs(_ low: SIMD3<Float>, _ high: SIMD3<Float>) -> Bool {
      EnvironmentVisibility.obstructs(
        minimum: low, maximum: high, bodyMinimum: minimum, bodyMaximum: maximum,
        towardCamera: towardCamera)
    }
    if roof.isEnabledInHierarchy
      && roofBounds.contains(where: { obstructs($0.minimum, $0.maximum) })
    {
      return true
    }
    return wallTops.contains {
      $0.building && $0.entity.isEnabledInHierarchy
        && obstructs($0.minimum, $0.maximum)
    }
  }

  /// Protect the full projected silhouette without treating the empty corners of its rectangle
  /// as occupied pixels. Extra visual cutaways cannot change collision.
  static func visualBoundsObstructed(
    minimum: SIMD3<Float>, maximum: SIMD3<Float>,
    points: [SIMD3<Float>], projection: CameraProjection
  ) -> Bool {
    EnvironmentVisibility.Silhouette(points: points, projection: projection)?
      .obstructs(minimum: minimum, maximum: maximum) ?? false
  }

  private func apply(
    _ entity: Entity, hidden: Bool, deltaTime: Float, delayRestore: Bool = false,
    immediateHide: Bool = false, visibleOpacity: Float = 1, immediateRestore: Bool = false
  ) {
    let key = ObjectIdentifier(entity)
    var state = appearances[key] ?? Appearance()
    state.update(
      hidden: hidden, deltaTime: deltaTime,
      immediate: !presented || (hidden && immediateHide) || (!hidden && immediateRestore),
      delayRestore: delayRestore && !immediateRestore, visibleOpacity: visibleOpacity)
    appearances[key] = state
    entity.isEnabled = state.opacity > 0
    if state.opacity > 0 && state.opacity < 1 {
      entity.components.set(OpacityComponent(opacity: state.opacity))
    } else {
      entity.components.remove(OpacityComponent.self)
    }
  }

  /// Conservative screen rectangles include the silhouette between the old feet/torso/head rays.
  /// False positives merely hide an optional contour; invalid projections also fail closed.
  static func contextOverlapsBody(
    minimum: SIMD3<Float>, maximum: SIMD3<Float>, body: SIMD3<Float>,
    projection: CameraProjection
  ) -> Bool {
    guard let contour = projectedBounds(minimum: minimum, maximum: maximum, projection: projection),
      let silhouette = projectedBounds(
        minimum: body + [-0.4, 0, -0.4], maximum: body + [0.4, 2, 0.4], projection: projection)
    else { return true }
    // The world uses aspect 1 for visibility; viewport readbacks use the real aspect.
    // Scale horizontal padding with it so both protect the same world-space margin.
    let margin = SIMD2<Float>(0.003 / projection.aspect, 0.003)
    return contour.maximum.x >= silhouette.minimum.x - margin.x
      && contour.minimum.x <= silhouette.maximum.x + margin.x
      && contour.maximum.y >= silhouette.minimum.y - margin.y
      && contour.minimum.y <= silhouette.maximum.y + margin.y
  }

  private static func projectedBounds(
    minimum: SIMD3<Float>, maximum: SIMD3<Float>, projection: CameraProjection
  ) -> (minimum: SIMD2<Float>, maximum: SIMD2<Float>)? {
    var low = SIMD2<Float>(repeating: .infinity)
    var high = SIMD2<Float>(repeating: -.infinity)
    for x in [minimum.x, maximum.x] {
      for y in [minimum.y, maximum.y] {
        for z in [minimum.z, maximum.z] {
          guard let point = projection.screen(ofWorld: [x, y, z]) else { return nil }
          low = simd_min(low, point)
          high = simd_max(high, point)
        }
      }
    }
    return (low, high)
  }

  private func addRoof(over patch: PartyMotion.Box) {
    let upper = DungeonLayout.level(.upper).floors
    let upperMinimum = upper.reduce(SIMD2<Float>(repeating: .infinity)) { simd_min($0, $1.minimum) }
    let upperMaximum = upper.reduce(SIMD2<Float>(repeating: -.infinity)) {
      simd_max($0, $1.maximum)
    }
    let upperBounds = PartyMotion.Box(minimum: upperMinimum, maximum: upperMaximum)
    for (piece, groundRoof) in partition(patch, at: upperBounds) {
      let size = piece.maximum - piece.minimum
      let centre = (piece.maximum + piece.minimum) / 2
      let elevation: Float = groundRoof ? 2.9 : DungeonLayout.level(.upper).elevation + 2.9
      let top = box(
        size: [size.x, 0.2, size.y], position: [centre.x, elevation, centre.y],
        color: UIColor(red: 0.2, green: 0.28, blue: 0.29, alpha: 1))
      roof.addChild(top)
      roofBounds.append(
        (
          [piece.minimum.x, elevation - 0.1, piece.minimum.y],
          [piece.maximum.x, elevation + 0.1, piece.maximum.y]
        ))
    }
  }

  /// A faint, opaque floor-plan contour keeps the cellar attached to the house above it.
  /// These narrow visual strips preserve door gaps and room divisions without restoring a slab.
  private func buildCellarContext() {
    cellarContext.name = "environment.cellar-context"
    root.addChild(cellarContext)
    let building = DungeonLayout.buildingBounds
    let shell = PartyMotion.Box(
      minimum: building.minimum - SIMD2(repeating: 0.35),
      maximum: building.maximum + SIMD2(repeating: 0.35))
    var material = UnlitMaterial()
    material.color = .init(tint: UIColor(red: 0.18, green: 0.23, blue: 0.22, alpha: 1))
    for (index, wall) in DungeonLayout.level(.ground).walls.enumerated() {
      guard let bounds = intersection(wall.bounds, shell) else { continue }
      let centre = (bounds.minimum + bounds.maximum) / 2
      let footprint = bounds.maximum - bounds.minimum
      let size = SIMD3<Float>(
        footprint.x > footprint.y ? footprint.x : 0.065, 0.025,
        footprint.y >= footprint.x ? footprint.y : 0.065)
      let position = SIMD3<Float>(centre.x, 0.015, centre.y)
      let line = ModelEntity(mesh: .generateBox(size: size), materials: [material])
      line.position = position
      line.name = "environment.cellar-context.wall.\(index)"
      cellarContext.addChild(line)
      contextStrips.append((line, position - size / 2, position + size / 2))
    }
  }

  private func buildStairs() {
    for stair in DungeonLayout.stairs {
      let group = Entity()
      group.name = "environment.stair-group.\(stair.id)"
      stairGroups[stair.id] = group
      root.addChild(group)
      let from = DungeonLayout.level(stair.from).elevation
      let to = DungeonLayout.level(stair.to).elevation
      let horizontal = stair.end - stair.start
      let length = simd_length(horizontal)
      let slope = to - from
      let middle = (stair.start + stair.end) / 2
      let ramp = box(
        size: [stair.width, 0.12, sqrt(length * length + slope * slope)],
        position: [middle.x, (from + to) / 2 - 0.06, middle.y],
        color: UIColor(red: 0.43, green: 0.39, blue: 0.31, alpha: 1))
      ramp.name = "environment.stairs.\(stair.id)"
      let direction = SIMD3<Float>(horizontal.x, slope, horizontal.y)
      ramp.orientation = simd_quatf(from: [0, 0, 1], to: simd_normalize(direction))
      group.addChild(ramp)
      // Thin crossbars are painted treads over the continuous traversal ramp.
      for index in 0...12 {
        let t = Float(index) / 12
        let point = stair.start + horizontal * t
        let tread = box(
          size: [stair.width, 0.018, 0.035],
          position: [point.x, from + slope * t + 0.012, point.y],
          color: UIColor(red: 0.62, green: 0.56, blue: 0.42, alpha: 1))
        tread.name = "environment.tread.\(stair.id).\(index)"
        group.addChild(tread)
      }
    }
  }

  private func slab(_ patch: PartyMotion.Box, elevation: Float, outside: Bool) -> Entity {
    let centre = (patch.minimum + patch.maximum) / 2
    let size = patch.maximum - patch.minimum
    return box(
      size: [size.x, 0.18, size.y], position: [centre.x, elevation - 0.1, centre.y],
      color: outside
        ? UIColor(red: 0.22, green: 0.3, blue: 0.27, alpha: 1)
        : UIColor(red: 0.47, green: 0.43, blue: 0.34, alpha: 1))
  }

  private func box(size: SIMD3<Float>, position: SIMD3<Float>, color: UIColor) -> ModelEntity {
    let model = ModelEntity(
      mesh: .generateBox(size: size),
      materials: [SimpleMaterial(color: color, roughness: 1, isMetallic: false)])
    model.position = position
    var r: CGFloat = 0
    var g: CGFloat = 0
    var b: CGFloat = 0
    var a: CGFloat = 0
    color.getRed(&r, green: &g, blue: &b, alpha: &a)
    textureBoxes.append(.init(entity: model, size: size, colour: [Float(r), Float(g), Float(b)]))
    return model
  }

  private func intersection(_ a: PartyMotion.Box, _ b: PartyMotion.Box) -> PartyMotion.Box? {
    let low = simd_max(a.minimum, b.minimum)
    let high = simd_min(a.maximum, b.maximum)
    return high.x > low.x && high.y > low.y ? .init(minimum: low, maximum: high) : nil
  }

  /// Nonoverlapping rectangles distinguish outdoor ground from the floor above the cellar.
  private func partition(_ a: PartyMotion.Box, at b: PartyMotion.Box) -> [(PartyMotion.Box, Bool)] {
    guard let overlap = intersection(a, b) else { return [(a, true)] }
    var result: [(PartyMotion.Box, Bool)] = [(overlap, false)]
    let regions = [
      PartyMotion.Box(minimum: a.minimum, maximum: [overlap.minimum.x, a.maximum.y]),
      PartyMotion.Box(minimum: [overlap.maximum.x, a.minimum.y], maximum: a.maximum),
      PartyMotion.Box(
        minimum: [overlap.minimum.x, a.minimum.y], maximum: [overlap.maximum.x, overlap.minimum.y]),
      PartyMotion.Box(
        minimum: [overlap.minimum.x, overlap.maximum.y], maximum: [overlap.maximum.x, a.maximum.y]),
    ]
    result += regions.filter { $0.maximum.x > $0.minimum.x && $0.maximum.y > $0.minimum.y }.map {
      ($0, true)
    }
    return result
  }
}
