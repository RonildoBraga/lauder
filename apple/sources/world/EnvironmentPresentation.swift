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
  private var wallTops:
    [(
      entity: Entity, minimum: SIMD3<Float>, maximum: SIMD3<Float>, building: Bool, exterior: Bool,
      cut: SectionCutaway.Section
    )] = []
  private var appearances: [ObjectIdentifier: Appearance] = [:]
  private var visibility = EnvironmentVisibility()
  private var section: SealedSectionPresentation?
  private var sectionPieces: [SealedSectionPresentation.Piece] = []
  private var sitePieces: [Entity] = []
  private var openingFloors: [(shroud: Entity, floor: ModelEntity)] = []
  private var wallStates: [ObjectIdentifier: SectionCutaway] = [:]
  private var presented = false
  private(set) var cutWallCount = 0
  var roofVisible: Bool { roof.isEnabled }
  var interiorVisible: Bool { visibility.insideBuilding }
  var cutawayLevels: [String: Float] {
    section?.height.map { ["house": $0] } ?? [:]
  }
  private var textureBoxes: [HouseTexturePilot.Tracked] = []
  private var textureTask: Task<Void, Error>?
  private(set) var houseTexturesEnabled = false
  private var spriteExtras: [EnvironmentSprites.Binding] = []
  private var spriteTask: Task<Void, Error>?
  private(set) var spriteRGBABytes = 0
  private(set) var spritePieceCount = 0
  private(set) var spritesEnabled = false
  private var spriteBindings: [EnvironmentSprites.Binding] {
    textureBoxes.filter { source in !sitePieces.contains { $0 === source.entity } }.map { source in
      let id: String
      if source.entity.name.isEmpty {
        guard let owner = source.entity.parent, !owner.name.isEmpty,
          let index = owner.children.enumerated().first(where: { $0.element === source.entity })?
            .offset
        else { preconditionFailure("An unnamed house surface needs a stable named owner") }
        id = owner.name + ".surface\(index)"
      } else {
        id = source.entity.name
      }
      return EnvironmentSprites.binding(
        source.entity, size: source.size, colour: source.colour,
        relativeTo: root, id: id)
    } + spriteExtras
  }
  #if DEBUG
    var houseTextureSnapshot: HouseTexturePilot.Snapshot {
      HouseTexturePilot.snapshot(textureBoxes)
    }

    var spriteSnapshot: EnvironmentSprites.Snapshot { EnvironmentSprites.snapshot(spriteBindings) }

    func exportSpriteSnapshot(to url: URL) throws {
      let encoder = JSONEncoder()
      encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
      try encoder.encode(spriteSnapshot).write(to: url, options: .atomic)
    }

  #endif
  func enableHouseTextures() async throws {
    try EnvironmentSprites.require(
      !spritesEnabled && spriteTask == nil, "sprite and face-texture renderers are exclusive")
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

  func enableSprites() async throws {
    if let spriteTask {
      try await spriteTask.value
      return
    }
    try EnvironmentSprites.require(
      !houseTexturesEnabled && textureTask == nil, "sprite and face-texture renderers are exclusive"
    )
    let bindings = spriteBindings
    let task = Task {
      let resources = try await EnvironmentSprites.shared()
      try resources.apply(to: bindings)
      spriteRGBABytes = resources.atlas.rgba8BaseBytes
      spritePieceCount = bindings.count
      spritesEnabled = true
    }
    spriteTask = task
    do { try await task.value } catch {
      spriteTask = nil
      throw error
    }
  }

  /// Groups retain their existing visibility owner; only primitive appearance is captured.
  func registerSpriteGroup(_ entity: Entity) {
    spriteExtras += EnvironmentSprites.bindings(in: entity, relativeTo: root)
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
            if !outside {
              record(slab, role: .interior, storey: storey.elevation)
            } else {
              sitePieces.append(slab)
            }
          }
        } else {
          let model = slab(patch, elevation: storey.elevation, outside: false)
          floors.addChild(model)
          record(model, role: .interior, storey: storey.elevation)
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
        let outside = wall.role == .perimeter
        let owner = outside ? root : walls
        owner.addChild(base)
        let role: SealedSectionPresentation.Role =
          storey.id == .cellar || wall.role == .partition ? .interior : .exterior
        if !outside {
          record(base, role: role, storey: storey.elevation)
        } else {
          sitePieces.append(base)
        }
        let topHeight = wall.height - baseHeight
        guard topHeight > 0 else { continue }
        let top = box(
          size: [size.x, topHeight, size.y],
          position: [centre.x, storey.elevation + baseHeight + topHeight / 2, centre.y],
          color: UIColor(red: 0.58, green: 0.55, blue: 0.46, alpha: 1))
        top.name = "environment.wall-top.\(storey.id).\(index)"
        owner.addChild(top)
        if !outside {
          record(top, role: role, storey: storey.elevation)
        } else {
          sitePieces.append(top)
        }
        wallTops.append(
          (
            top,
            [wall.bounds.minimum.x, storey.elevation + baseHeight, wall.bounds.minimum.y],
            [wall.bounds.maximum.x, storey.elevation + wall.height, wall.bounds.maximum.y],
            !outside, !outside && role == .exterior,
            SectionCutaway.Section(
              minimum: [wall.bounds.minimum.x, storey.elevation, wall.bounds.minimum.y],
              maximum: [
                wall.bounds.maximum.x, storey.elevation + wall.height, wall.bounds.maximum.y,
              ],
              levels: [storey.elevation + baseHeight])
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
      record(model, role: .interior, storey: 0)
    }
    prepareSection()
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
    wallStates.removeAll(keepingCapacity: true)
    section?.reset()
    for opening in openingFloors { opening.floor.isEnabled = false }
  }

  private func record(_ entity: Entity, role: SealedSectionPresentation.Role, storey: Float) {
    let bounds = entity.visualBounds(relativeTo: root)
    sectionPieces.append(
      .init(entity: entity, role: role, minimum: bounds.min, maximum: bounds.max, storey: storey))
  }

  private func prepareSection() {
    let bounds = DungeonLayout.buildingBounds
    let full = SectionCutaway.Section(
      minimum: [bounds.minimum.x - 0.3, 0, bounds.minimum.y - 0.3],
      maximum: [
        bounds.maximum.x + 0.3, DungeonLayout.level(.upper).elevation + 3, bounds.maximum.y + 0.3,
      ],
      levels: [0.28, DungeonLayout.level(.upper).elevation],
      occluders: sectionPieces.filter { $0.role == .exterior }.map {
        .init(minimum: $0.minimum, maximum: $0.maximum)
      })
    let controller = SealedSectionPresentation(id: "house", definition: full, in: root)
    for piece in sectionPieces {
      controller.register(
        entity: piece.entity, role: piece.role, minimum: piece.minimum, maximum: piece.maximum,
        storey: piece.storey)
    }
    section = controller
    spriteExtras.append(
      EnvironmentSprites.binding(
        controller.cap,
        size: controller.capSize, colour: controller.capRGB, relativeTo: root))
    // Opaque dark openings conceal rooms without adding a collider or closing a route.
    for doorway in DungeonLayout.doorways where doorway.spaces.contains("outdoors") {
      let size: SIMD3<Float> =
        doorway.alongX ? [doorway.width, 2.8, 0.04] : [0.04, 2.8, doorway.width]
      let model = ModelEntity(
        mesh: .generateBox(size: size),
        materials: [
          SimpleMaterial(
            color: UIColor(red: 0.055, green: 0.065, blue: 0.065, alpha: 1), roughness: 1,
            isMetallic: false)
        ])
      model.name = "environment.section.house.opening.\(doorway.name)"
      let parent = Entity()
      parent.name = model.name + ".parent"
      model.position = [doorway.centre.x, 1.4, doorway.centre.y]
      parent.addChild(model)
      root.addChild(parent)
      spriteExtras.append(
        EnvironmentSprites.binding(
          model, size: size,
          colour: [0.055, 0.065, 0.065], relativeTo: root))
      controller.register(
        entity: parent, role: .opening, minimum: model.position - size / 2,
        maximum: model.position + size / 2, storey: 0)
      sectionPieces.append(
        .init(
          entity: parent, role: .opening, minimum: model.position - size / 2,
          maximum: model.position + size / 2, storey: 0))
      // An exposed doorway threat needs footing, without enabling the room's floor/props.
      // These generated opening helpers follow their shroud, not the canonical texture bake.
      let centre = (bounds.minimum + bounds.maximum) / 2
      let inward: SIMD2<Float> =
        doorway.alongX
        ? [0, centre.y > doorway.centre.y ? 1 : -1]
        : [centre.x > doorway.centre.x ? 1 : -1, 0]
      let depth =
        2 * DuelArena.radius + PartyMotion.skin + 0.12 + DuelSimulation.doorwayExposureClearance
      let floorSize: SIMD3<Float> =
        doorway.alongX
        ? [doorway.width, 0.006, depth] : [depth, 0.006, doorway.width]
      let floor = ModelEntity(
        mesh: .generateBox(size: floorSize),
        materials: [
          SimpleMaterial(
            color: UIColor(white: 0.12, alpha: 1), roughness: 1,
            isMetallic: false)
        ])
      floor.name = "environment.doorstep.\(doorway.name)"
      floor.position = [
        doorway.centre.x + inward.x * depth / 2, 0.003,
        doorway.centre.y + inward.y * depth / 2,
      ]
      floor.isEnabled = false
      root.addChild(floor)
      spriteExtras.append(
        EnvironmentSprites.binding(
          floor, size: floorSize,
          colour: [0.12, 0.12, 0.12], relativeTo: root))
      openingFloors.append((parent, floor))
    }
  }

  func registerCrossing(_ entity: Entity) {
    registerSpriteGroup(entity)
    // The gate is a presentation-owned group outside the environment, in the same root frame.
    let bounds = entity.visualBounds(relativeTo: entity.parent)
    section?.register(
      entity: entity, role: .crossing, minimum: bounds.min, maximum: bounds.max, storey: 0)
    sectionPieces.append(
      .init(entity: entity, role: .crossing, minimum: bounds.min, maximum: bounds.max, storey: 0))
  }

  #if DEBUG
    var sectionValidationErrors: [String] {
      var errors = section?.validationErrors ?? ["Missing house section"]
      let expected = textureBoxes.map(\.entity).filter { model in
        !sitePieces.contains { $0 === model }
      }
      errors += SealedSectionPresentation.ownershipErrors(
        expected: expected, sections: section.map { [$0] } ?? [])
      let registered = section?.registeredEntities ?? []
      for piece in sectionPieces where registered.filter({ $0 === piece.entity }).count != 1 {
        errors.append("Missing or duplicate section piece: \(piece.entity.name)")
      }
      return errors
    }

    /// Immutable, labelled fixture. Visibility does not advance a gameplay clock.
    func presentCalibration(
      fighter: DuelFighter, projection: CameraProjection,
      forceFullExterior: Bool = false, threats: [SectionCutaway.Body] = []
    ) {
      reset()
      presentContext(
        position: fighter.position, level: fighter.location.level,
        insideBuilding: InteriorMembership(
          position: fighter.position, level: fighter.location.level
        ).inside,
        elevation: fighter.location.elevation(at: fighter.position), bodies: threats,
        projection: projection, deltaTime: 0, forceFullExterior: forceFullExterior)
    }
  #endif

  func present(_ run: DungeonRun, projection: CameraProjection, deltaTime: Float) {
    let bodies = run.visibleEnemies.map {
      SectionCutaway.Body(at: [
        $0.fighter.position.x, $0.fighter.location.elevation(at: $0.fighter.position),
        $0.fighter.position.y,
      ])
    }
    presentContext(
      position: run.hero.position, level: run.visibilityLevel,
      insideBuilding: run.heroInsideBuilding, elevation: run.heroElevation,
      bodies: bodies, projection: projection, deltaTime: deltaTime, run: run)
  }

  private func presentContext(
    position: SIMD2<Float>, level: DungeonLayout.Level, insideBuilding: Bool, elevation: Float,
    bodies threats: [SectionCutaway.Body], projection: CameraProjection, deltaTime: Float,
    forceFullExterior: Bool = false, run: DungeonRun? = nil
  ) {
    visibility.update(level: level, insideBuilding: insideBuilding)
    let inside = visibility.insideBuilding
    let hero = SIMD3<Float>(position.x, elevation, position.y)
    let bodies = [SectionCutaway.Body(at: hero)] + threats
    // Shrouds cover the same retention band as authoritative guard exposure. This extra
    // margin never expands the actual actor boxes used to select architectural cutaways.
    let portalMargin =
      DuelArena.radius + PartyMotion.skin - DuelArena.radius / sqrt(Float(2))
      + DuelSimulation.doorwayExposureClearance
    let openingBodies = threats.map {
      SectionCutaway.Body(
        minimum: $0.minimum - [portalMargin, 0, portalMargin],
        maximum: $0.maximum + [portalMargin, 0, portalMargin])
    }
    section?.present(
      bodies: bodies, projection: projection, deltaTime: deltaTime,
      interiorEligible: inside, forceFull: forceFullExterior, openingBodies: openingBodies)
    for opening in openingFloors {
      opening.floor.isEnabled = !inside && level == .ground && !opening.shroud.isEnabled
    }
    let reduced = section?.height != nil
    apply(
      roof, hidden: inside || reduced, deltaTime: 0, immediateHide: true, immediateRestore: true)
    apply(
      cellarContext, hidden: level != .cellar, deltaTime: 0, immediateHide: true,
      immediateRestore: true)
    for strip in contextStrips {
      let blocked = bodies.contains {
        Self.contextOverlapsBody(
          minimum: strip.minimum, maximum: strip.maximum,
          body: $0.minimum + [DuelArena.radius / sqrt(2), 0, DuelArena.radius / sqrt(2)],
          projection: projection)
      }
      apply(
        strip.entity, hidden: blocked, deltaTime: deltaTime, delayRestore: true, immediateHide: true
      )
    }
    let threatFloors = Set(
      run?.visibleEnemies.filter { opponent in
        run?.enemies.contains(where: { $0.id == opponent.id }) == true
          && opponent.fighter.location.stair == nil
      }.map { $0.fighter.location.level } ?? [])
    for (floor, group) in floorGroups {
      let supportsThreat =
        run?.hero.location.stair.map { id in
          let stair = DungeonLayout.stairs[id]
          return (floor == stair.from || floor == stair.to) && threatFloors.contains(floor)
        } ?? false
      let aboveHero = DungeonLayout.level(floor).elevation > elevation + 0.02
      apply(
        group, hidden: visibility.hidesStorey(floor) && !supportsThreat,
        deltaTime: deltaTime, visibleOpacity: supportsThreat && aboveHero ? 0.22 : 1,
        immediateRestore: !inside)
    }
    for (floor, group) in wallGroups {
      apply(
        group, hidden: visibility.hidesStorey(floor), deltaTime: deltaTime,
        immediateRestore: !inside)
    }
    for stair in DungeonLayout.stairs {
      if let group = stairGroups[stair.id] {
        apply(
          group, hidden: !inside || visibility.hidesStair(stair), deltaTime: 0, immediateHide: true,
          immediateRestore: true)
      }
    }
    cutWallCount = 0
    if inside {
      for wall in wallTops where wall.building {
        var state = wallStates[ObjectIdentifier(wall.entity)] ?? SectionCutaway()
        state.update(
          section: wall.cut, bodies: bodies, projection: projection, deltaTime: deltaTime)
        wallStates[ObjectIdentifier(wall.entity)] = state
        let cut = state.height != nil
        apply(wall.entity, hidden: cut, deltaTime: deltaTime, immediateHide: true)
        if cut { cutWallCount += 1 }
      }
    } else {
      cutWallCount = wallTops.filter { $0.exterior && !$0.entity.isEnabledInHierarchy }.count
    }
    presented = true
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
    for (index, pair) in partition(patch, at: upperBounds).enumerated() {
      let (piece, groundRoof) = pair
      let size = piece.maximum - piece.minimum
      let centre = (piece.maximum + piece.minimum) / 2
      let elevation: Float = groundRoof ? 2.9 : DungeonLayout.level(.upper).elevation + 2.9
      let top = box(
        size: [size.x, 0.2, size.y], position: [centre.x, elevation, centre.y],
        color: UIColor(red: 0.2, green: 0.28, blue: 0.29, alpha: 1))
      top.name = "environment.roof.part\(index)"
      roof.addChild(top)
      record(top, role: .exterior, storey: elevation < 4 ? 0 : 3)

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
      spriteExtras.append(
        EnvironmentSprites.binding(
          line, size: size,
          colour: [0.18, 0.23, 0.22], relativeTo: root, unlit: true))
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
      record(group, role: .interior, storey: min(from, to))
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
