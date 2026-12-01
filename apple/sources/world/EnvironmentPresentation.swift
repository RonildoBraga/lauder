import RealityKit
import UIKit
import simd

/// One small, fully resident greybox. Every entity here is visual; collision stays in shared rules.
@MainActor
final class EnvironmentPresentation {
  let root = Entity()
  #if DEBUG || LAUDER_HOUSE_LIGHTING_PREVIEW
    private(set) var lightingOwners: [String: Entity] = [:]
    private(set) var houseLightingEnabled = false
    func reserveHouseLighting() throws {
      try EnvironmentSprites.require(
        !spritesEnabled && spriteTask == nil && !houseTexturesEnabled && textureTask == nil,
        "native house lighting is exclusive with baked sprites/textures")
      houseLightingEnabled = true
    }
  #endif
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
  private var authoredSprites: [EnvironmentSprites.Binding] = []
  private var spriteBindings: [EnvironmentSprites.Binding] { authoredSprites + spriteExtras }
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
    #if DEBUG || LAUDER_HOUSE_LIGHTING_PREVIEW
      try EnvironmentSprites.require(!houseLightingEnabled, "native house lighting already active")
    #endif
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
    #if DEBUG || LAUDER_HOUSE_LIGHTING_PREVIEW
      try EnvironmentSprites.require(!houseLightingEnabled, "native house lighting already active")
    #endif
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
    let data = WorldPresentationDefinition.shared.environment
    let models = WorldModels(
      nodes: data.nodes, in: root, replacing: [data.roof: roof, data.cellarContext: cellarContext])
    #if DEBUG || LAUDER_HOUSE_LIGHTING_PREVIEW
      lightingOwners = models.entities
    #endif
    for group in data.floors {
      floorGroups[DungeonLayout.Level(rawValue: group.level)!] = models.entity(group.node)
    }
    for group in data.walls {
      wallGroups[DungeonLayout.Level(rawValue: group.level)!] = models.entity(group.node)
    }
    for group in data.stairs { stairGroups[group.id] = models.entity(group.node) }
    sitePieces = data.site.map(models.entity)
    contextStrips = data.contexts.map {
      (
        models.entity($0.node), WorldPresentationDefinition.Bounds.vector($0.minimum),
        WorldPresentationDefinition.Bounds.vector($0.maximum)
      )
    }
    wallTops = data.wallTops.map {
      (
        models.entity($0.node), WorldPresentationDefinition.Bounds.vector($0.minimum),
        WorldPresentationDefinition.Bounds.vector($0.maximum), $0.building, $0.exterior,
        $0.cut.runtime
      )
    }
    for node in data.nodes {
      guard let box = node.box else { continue }
      let model = models.model(node.id)
      if data.tracked.contains(node.id) {
        textureBoxes.append(
          .init(
            entity: model, size: WorldPresentationDefinition.Bounds.vector(box.size),
            colour: WorldPresentationDefinition.Bounds.vector(box.colour)))
      }
      if let id = node.spriteID {
        authoredSprites.append(
          EnvironmentSprites.binding(
            model, size: WorldPresentationDefinition.Bounds.vector(box.size),
            colour: WorldPresentationDefinition.Bounds.vector(box.colour), relativeTo: root, id: id,
            unlit: box.unlit))
      }
    }
    let definition = data.section
    let rgb = definition.capColour
    let controller = SealedSectionPresentation(
      id: definition.id, definition: definition.definition.runtime, in: root,
      capColour: UIColor(
        red: CGFloat(rgb[0]), green: CGFloat(rgb[1]), blue: CGFloat(rgb[2]), alpha: 1))
    for piece in definition.pieces {
      let value = SealedSectionPresentation.Piece(
        entity: models.entity(piece.node),
        role: SealedSectionPresentation.Role(rawValue: piece.role)!,
        minimum: WorldPresentationDefinition.Bounds.vector(piece.minimum),
        maximum: WorldPresentationDefinition.Bounds.vector(piece.maximum), storey: piece.storey)
      sectionPieces.append(value)
      controller.register(
        entity: value.entity, role: value.role, minimum: value.minimum, maximum: value.maximum,
        storey: value.storey)
    }
    section = controller
    spriteExtras.append(
      EnvironmentSprites.binding(
        controller.cap, size: controller.capSize, colour: controller.capRGB, relativeTo: root))
    openingFloors = data.openings.map { (models.entity($0.shroud), models.model($0.floor)) }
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

}
