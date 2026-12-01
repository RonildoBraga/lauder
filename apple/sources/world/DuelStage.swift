import AVFAudio
import RealityKit
import UIKit
import simd

enum CombatSound: String, CaseIterable {
  case swordSwing = "sword-swing"
  case strikeBody = "strike-body"
  case strikeBlock = "strike-block"
}

/// Plain geometry and sound consume authoritative phases/events; they never award a hit.
@MainActor
final class DuelStage {
  let root = Entity()

  private struct Figure {
    let body: Entity
    let drawnFacing: Entity
    let mannequin: Mannequin
    let weapon: Entity
    let shield: ModelEntity
    let bladeLength: Float
    let hasShield: Bool
  }

  private let environment = EnvironmentPresentation()
  var environmentRoofVisible: Bool { environment.roofVisible }
  var environmentCutWallCount: Int { environment.cutWallCount }

  private let hero: Figure
  private(set) var spritePilot: SpritePilot?
  private var spriteRejected = false
  private var sentryResources: SpritePilot.Resources?
  private(set) var sceneSpritesEnabled = false
  static let maximumSceneSpriteRGBABytes = 112 * 1024 * 1024
  var sceneSpriteRGBABytes: Int {
    (spritePilot?.resources.atlas.rgba8BaseBytes ?? 0)
      + (sentryResources?.atlas.rgba8BaseBytes ?? 0) + environment.spriteRGBABytes
  }
  var spriteEnabled: Bool { spritePilot?.isEnabled == true }
  var spriteUnsupported: [String] {
    Array(
      Set(
        (spritePilot?.unsupported ?? [])
          + enemies.values.filter {
            $0.figure.body.isEnabledInHierarchy
          }.flatMap { $0.sprite?.unsupported.map { "sentry: " + $0 } ?? [] })
    ).sorted()
  }
  var houseTexturesEnabled: Bool { environment.houseTexturesEnabled }
  func enableHouseTextures() async throws { try await environment.enableHouseTextures() }
  #if DEBUG
    var cutawayLevels: [String: Float] { environment.cutawayLevels }
    var interiorVisible: Bool { environment.interiorVisible }
    var sectionValidationErrors: [String] { environment.sectionValidationErrors }
    private var spriteCaptureVisibility: [(Entity, Bool)]?
    private var spriteReferenceMaterials: [(ModelEntity, [any Material])] = []
    var spritePresentation: SpritePresentation? { spritePilot?.presentation }
    var enemySpritePilots: [Int: SpritePilot] {
      enemies.compactMapValues { $0.sprite }
    }
    var sentryResourceFamilyCount: Int {
      Set(enemies.values.compactMap { $0.sprite }.map { ObjectIdentifier($0.resources) }).count
    }
    func visibleEnemySpritesValid(for opponents: [DuelOpponent]) -> Bool {
      let shown = Set(enemies.filter { $0.value.figure.body.isEnabledInHierarchy }.map(\.key))
      guard sceneSpritesEnabled, shown == Set(opponents.map(\.id)) else { return false }
      return opponents.allSatisfy { opponent in
        guard let visual = enemies[opponent.id], let sprite = visual.sprite else { return false }
        return !visual.figure.drawnFacing.isEnabled && !visual.figure.weapon.isEnabled
          && !visual.figure.shield.isEnabled
          && sprite.validatesPresentation(
            fighter: opponent.fighter, clip: visual.figure.mannequin.selectedClip,
            time: visual.figure.mannequin.sampledPoseTime, relativeTo: root)
      }
    }
    var sceneSpritePieceCount: Int { environment.spritePieceCount }
    var houseSpriteSnapshot: EnvironmentSprites.Snapshot { environment.spriteSnapshot }
    var houseSpritePieceCount: Int { environment.spritePieceCount }
    var houseSpriteRGBABytes: Int { environment.spriteRGBABytes }
    func enableHouseSprites() async throws { try await environment.enableSprites() }
    func exportHouseSpriteSnapshot(to url: URL) throws {
      try environment.exportSpriteSnapshot(to: url)
    }
    func presentHouseTextureComparison(_ fighter: DuelFighter) throws {
      guard let atlas = spritePilot?.resources.atlas,
        let frame = atlas.frames.first(where: { $0.clip == "idle" && $0.direction == 4 })
      else { throw SpriteAtlas.Failure.invalid("house comparison requires hero sprites") }
      setSpriteFixtureVisibility(environmentVisible: true, cardVisible: true)
      presentSpriteFixture(fighter, frame: frame)
    }
  #endif

  func enableSceneSprites() async throws {
    guard !sceneSpritesEnabled else { return }
    let sentries = try await SpritePilot.shared(appearance: .sentry)
    try await enableSpritePilot()
    try await environment.enableSprites()
    guard
      spritePilot!.resources.atlas.rgba8BaseBytes + sentries.atlas.rgba8BaseBytes
        + environment.spriteRGBABytes <= Self.maximumSceneSpriteRGBABytes
    else { throw SpriteAtlas.Failure.invalid("combined scene image budget") }
    sentryResources = sentries
    for (id, visual) in enemies { attachSprite(to: visual, id: id) }
    sceneSpritesEnabled = true
  }

  private func attachSprite(to visual: EnemyVisual, id: Int) {
    guard visual.sprite == nil, let resources = sentryResources else { return }
    let sprite = SpritePilot(resources: resources, name: "sentry.\(id).sprite-pilot")
    visual.figure.body.addChild(sprite.root)
    visual.sprite = sprite
  }

  private func presentEnemySprite(_ visual: EnemyVisual, fighter: DuelFighter) {
    guard let sprite = visual.sprite else { return }
    sprite.present(
      fighter: fighter, clip: visual.figure.mannequin.selectedClip,
      time: visual.figure.mannequin.sampledPoseTime, reference: [:], relativeTo: root)
    visual.figure.drawnFacing.isEnabled = false
    visual.figure.weapon.isEnabled = false
    visual.figure.shield.isEnabled = false
  }

  func enableSpritePilot() async throws {
    guard spritePilot == nil else { return }
    guard WorldCamera.pitchDegrees == 35, WorldCamera.projectionKind == "orthographic" else {
      throw SpriteAtlas.Failure.invalid("the pilot requires the fixed 35° orthographic camera")
    }
    let resources = try await SpritePilot.shared()
    guard spritePilot == nil else { return }
    let pilot = SpritePilot(resources: resources)
    hero.body.addChild(pilot.root)
    spritePilot = pilot
  }

  private func presentSprite(_ fighter: DuelFighter) {
    guard let spritePilot else {
      if spriteRejected { hideHeroForInvalidSpritePilot() }
      return
    }
    #if DEBUG
      let reference = spriteReferenceLandmarks()
    #else
      let reference: [String: SIMD3<Float>] = [:]
    #endif
    spritePilot.present(
      fighter: fighter, clip: hero.mannequin.selectedClip,
      time: hero.mannequin.sampledPoseTime, reference: reference,
      relativeTo: root)
    // The disabled mesh continues sampling only as a reference, never as a visual fallback.
    hero.drawnFacing.isEnabled = false
    hero.weapon.isEnabled = false
    hero.shield.isEnabled = false
  }

  func hideHeroForInvalidSpritePilot() {
    spriteRejected = true
    hero.drawnFacing.isEnabled = false
    hero.weapon.isEnabled = false
    hero.shield.isEnabled = false
  }

  #if DEBUG
    func spriteReferenceLandmarks() -> [String: SIMD3<Float>] {
      var result: [String: SIMD3<Float>] = [
        "ground": hero.body.convert(position: .zero, to: root),
        "hilt": hero.weapon.convert(position: .zero, to: root),
        "bladeTip": hero.weapon.convert(position: [0, 0, -hero.bladeLength], to: root),
        "rightGrip": hero.weapon.convert(position: [0, 0, 0.08], to: root),
        "handR": hero.mannequin.rightHand.position(relativeTo: root),
        "handL": hero.mannequin.leftHand.position(relativeTo: root),
        "shieldGrip": hero.shield.convert(position: [0, 0, 0.08], to: root),
      ]
      for (key, bone) in [("root", "ROOT"), ("footL", "foot.L"), ("footR", "foot.R")] {
        if let entity = hero.mannequin.root.findEntity(named: "hero.bone.\(bone)") {
          result[key] = entity.position(relativeTo: root)
        }
      }
      return result
    }

    /// Immutable calibration samples reuse the actual assembly and accepted phase mapping.
    func presentSpriteFixture(_ fighter: DuelFighter, frame: SpriteAtlas.Frame) {
      guard let spritePilot else { preconditionFailure("Sprite fixture requires loaded pages") }
      spritePilot.overrideFrame = frame
      let sampled = poseSpriteFixture(hero, fighter: fighter, frame: frame)
      presentSprite(sampled)
    }

    func presentSentrySpriteFixture(_ fighter: DuelFighter, frame: SpriteAtlas.Frame, id: Int = 0) {
      let visual = enemyVisual(for: id)
      guard let sprite = visual.sprite else {
        preconditionFailure("Sentry fixture requires loaded scene sprites")
      }
      visual.figure.body.isEnabled = true
      sprite.overrideFrame = frame
      let sampled = poseSpriteFixture(visual.figure, fighter: fighter, frame: frame)
      presentEnemySprite(visual, fighter: sampled)
    }

    private func poseSpriteFixture(_ figure: Figure, fighter: DuelFighter, frame: SpriteAtlas.Frame)
      -> DuelFighter
    {
      figure.mannequin.resetMotion()
      var sampled = fighter
      sampled.action = nil
      sampled.hitFlash = 0
      sampled.stagger = 0
      sampled.guarding = frame.clip == "guard"
      let elevation = fighter.location.elevation(at: fighter.position)
      let actions: [String: DuelAction.Kind] = [
        "slash": .slash, "dodge": .dodge, "sweep": .sweep, "thrust": .thrust,
      ]
      if let kind = actions[frame.clip] {
        var action = DuelAction(kind: kind, direction: Movement.facing(yaw: fighter.yaw))
        let progress = frame.phaseProgress!
        let p = action.profile
        switch frame.phase! {
        case "windup": action.elapsed = progress * p.windup
        case "active": action.elapsed = p.windup + progress * p.active
        default: action.elapsed = p.windup + p.active + progress * p.recovery
        }
        sampled.action = action
        pose(figure, fighter: sampled, deltaTime: 0, elevation: elevation)
      } else if let clip = MannequinLibrary.shared.clips[frame.clip], clip.loop {
        let seconds = frame.poseTime == 0 ? clip.duration : frame.poseTime
        let local: SIMD3<Float> =
          switch frame.clip {
          case "backward": [0, 0, 1]
          case "strafe_left": [-1, 0, 0]
          case "strafe_right": [1, 0, 0]
          default: [0, 0, -1]
          }
        let travel = simd_quatf(angle: sampled.yaw, axis: [0, 1, 0]).act(local)
        var before = sampled
        before.position -= SIMD2(travel.x, travel.z) * clip.nominalSpeed * seconds
        pose(figure, fighter: before, deltaTime: 0, elevation: elevation)
        pose(figure, fighter: sampled, deltaTime: seconds, elevation: elevation)
      } else {
        if frame.clip == "hit" {
          let clip = MannequinLibrary.shared.clips["hit"]!
          let progress = (frame.poseTime - clip.eventStart) / (clip.duration - clip.eventStart)
          sampled.stagger = max(
            Float.leastNonzeroMagnitude,
            DuelSimulation.guardBreakStaggerDuration * (1 - progress))
        }
        pose(figure, fighter: sampled, deltaTime: 0, elevation: elevation)
      }
      return sampled
    }

    func setSpriteFixtureVisibility(environmentVisible: Bool, cardVisible: Bool) {
      if spriteCaptureVisibility == nil {
        spriteCaptureVisibility = root.children.map { ($0, $0.isEnabled) }
      }
      for (entity, enabled) in spriteCaptureVisibility! {
        let authoredLight = entity.components[DirectionalLightComponent.self] != nil
        entity.isEnabled =
          environmentVisible ? enabled : entity === hero.body || (authoredLight && enabled)
      }
      spritePilot?.root.isEnabled = cardVisible
      for visual in enemies.values {
        visual.figure.body.isEnabled = false
        hideWarning(visual)
      }
      focusRing.isEnabled = false
    }

    func presentSpriteFixtureContext(
      _ fighter: DuelFighter, projection: CameraProjection, forceFullExterior: Bool = false,
      opponents: [DuelOpponent] = [], shortcutOpen: Bool = false
    ) {
      // Static doorway comparisons reuse the real guard and the same body bounds as gameplay.
      // Do not re-pose the hero: its selected sprite frame belongs to presentSpriteFixture.
      for visual in enemies.values {
        visual.figure.body.isEnabled = false
        hideWarning(visual)
        visual.key = nil
      }
      let threats = opponents.map { opponent in
        let guardFighter = opponent.fighter
        let visual = enemyVisual(for: opponent.id)
        visual.figure.mannequin.resetMotion()
        visual.figure.body.isEnabled = true
        let elevation = guardFighter.location.elevation(at: guardFighter.position)
        pose(visual.figure, fighter: guardFighter, deltaTime: 0, elevation: elevation)
        presentEnemySprite(visual, fighter: guardFighter)
        return SectionCutaway.Body(
          at: [guardFighter.position.x, elevation, guardFighter.position.y])
      }
      // Match normal gameplay's storey policy; the old calibration restored ground bars
      // over the cellar even though the live game hides them.
      for frame in doorwayFrames { frame.isEnabled = fighter.location.level != .cellar }
      environment.presentCalibration(
        fighter: fighter, projection: projection,
        // Both depth arms use the same pose-independent body and section visibility.
        forceFullExterior: forceFullExterior, threats: threats)
      shortcutDoor.isEnabled = !shortcutOpen && fighter.location.level != .cellar
    }

    func showSpriteFixtureReference(_ visible: Bool) {
      hero.drawnFacing.isEnabled = visible
      hero.weapon.isEnabled = visible
      hero.shield.isEnabled = visible
    }

    func setSpriteFixtureReferenceWhite(_ enabled: Bool) {
      if spriteReferenceMaterials.isEmpty {
        func collect(_ node: Entity) {
          if let model = node as? ModelEntity, let component = model.model {
            spriteReferenceMaterials.append((model, component.materials))
          }
          for child in node.children { collect(child) }
        }
        for entity in [hero.drawnFacing, hero.weapon, hero.shield] { collect(entity) }
      }
      var white = UnlitMaterial(color: .white, applyPostProcessToneMap: false)
      white.readsDepth = true
      white.writesDepth = true
      for (entity, original) in spriteReferenceMaterials {
        entity.model?.materials = enabled ? [white] : original
      }
    }
  #endif
  private var enemies: [Int: EnemyVisual] = [:]
  private var primaryEnemyID = 0
  var visualStyle: MannequinStyle { hero.mannequin.style }
  #if DEBUG
    func presentHeroSnapshot(_ fighter: DuelFighter, deltaTime: Float) {
      pose(
        hero, fighter: fighter, deltaTime: deltaTime,
        elevation: fighter.location.elevation(at: fighter.position))
    }

    var heroPresentation: MannequinPresentation { Self.presentation(hero) }
    var enemyPresentation: MannequinPresentation {
      Self.presentation(enemies[primaryEnemyID]!.figure)
    }
    var enemyPresentations: [(id: Int, presentation: MannequinPresentation)] {
      enemies.keys.sorted().map { ($0, Self.presentation(enemies[$0]!.figure)) }
    }
  #endif
  private let focusRing = Entity()
  private let shortcutDoor = Entity()
  private let suppliesAvailable = Entity()
  private let suppliesRecovered = Entity()
  private let healingAvailable = Entity()
  private let healingSpent = Entity()
  private let upperControl = Entity()
  private let upperControlLocked = Entity()
  private let upperControlOpen = Entity()
  private let exitMarker = Entity()
  private let exitLocked = Entity()
  private let exitReady = Entity()
  private var doorwayFrames: [Entity] = []
  private var clearedMarkers: [(Int, Entity)] = []
  private struct WarningKey: Equatable {
    let kind: DuelAction.Kind
    let origin: SIMD2<Float>
    let direction: SIMD2<Float>
    let shortcutOpen: Bool
    let location: DuelLocation
  }

  @MainActor
  private final class EnemyVisual {
    var sprite: SpritePilot?
    let figure: Figure
    let warning = Entity()
    let sweep: Entity
    let thrust: Entity
    let reachable = Entity()
    var key: WarningKey?
    var triangleCount = 0
    var kind: DuelAction.Kind?

    init(id: Int, style: MannequinStyle) {
      let suffix = id == 0 ? "" : ".\(id)"
      figure = DuelStage.figure(
        name: "enemy\(suffix)", color: UIColor(red: 0.64, green: 0.36, blue: 0.2, alpha: 1),
        shield: false, style: style)
      figure.body.isEnabled = false
      let prefix = "duel.attack-warning\(suffix)"
      warning.name = prefix
      warning.isEnabled = false
      sweep = DuelStage.warning(kind: .sweep, prefix: prefix)
      thrust = DuelStage.warning(kind: .thrust, prefix: prefix)
      warning.addChild(sweep)
      warning.addChild(thrust)
      reachable.name = "\(prefix).reachable"
      reachable.isEnabled = false
      warning.addChild(reachable)
    }
  }

  private(set) var warningGenerationCount = 0
  var warningIDs: Set<Int> {
    Set(enemies.compactMap { id, visual in visual.warning.isEnabled ? id : nil })
  }
  var warningTriangleCount: Int {
    enemies.values.reduce(0) { $0 + ($1.warning.isEnabled ? $1.triangleCount : 0) }
  }
  var visibleWarningKinds: [String] {
    enemies.keys.sorted().compactMap {
      guard let visual = enemies[$0], visual.warning.isEnabled, let kind = visual.kind else {
        return nil
      }
      return kind == .sweep ? "sweep" : "thrust"
    }
  }
  private var players: [CombatSound: AVAudioPlayer] = [:]

  init(style: MannequinStyle = .current) {
    hero = Self.figure(
      name: "hero", color: UIColor(red: 0.22, green: 0.58, blue: 0.61, alpha: 1),
      shield: true, style: style)
    root.name = "duel.stage"
    root.addChild(hero.body)
    _ = enemyVisual(for: 0)
    focusRing.name = "duel.focus-ring"
    focusRing.isEnabled = false
    let segments = 16
    let radius: Float = 0.56
    let mesh = MeshResource.generateBox(
      size: [0.035, 0.018, 2 * radius * sin(.pi / Float(segments))])
    let ringMaterial = SimpleMaterial(
      color: UIColor(red: 0.95, green: 0.82, blue: 0.42, alpha: 1),
      roughness: 1, isMetallic: false)
    for index in 0..<segments {
      let angle = Float(index) * 2 * .pi / Float(segments)
      let segment = ModelEntity(mesh: mesh, materials: [ringMaterial])
      segment.position = [sin(angle) * radius, 0.018, cos(angle) * radius]
      segment.orientation = simd_quatf(angle: angle + .pi / 2, axis: [0, 1, 0])
      focusRing.addChild(segment)
    }
    root.addChild(focusRing)
    buildDungeon()
    let key = DirectionalLight()
    key.light.intensity = 3_400
    key.look(at: .zero, from: [3, 8, 5], relativeTo: nil)
    root.addChild(key)
    let fill = DirectionalLight()
    fill.light.intensity = 1_200
    fill.look(at: .zero, from: [-5, 4, -2], relativeTo: nil)
    root.addChild(fill)
    for sound in CombatSound.allCases {
      guard let url = Bundle.main.url(forResource: sound.rawValue, withExtension: "wav"),
        let player = try? AVAudioPlayer(contentsOf: url)
      else {
        preconditionFailure("A checked combat sound could not load: \(sound.rawValue)")
      }
      player.volume = 0.35
      player.prepareToPlay()
      players[sound] = player
    }
  }

  private func enemyVisual(for id: Int) -> EnemyVisual {
    if let visual = enemies[id] { return visual }
    let visual = EnemyVisual(id: id, style: hero.mannequin.style)
    enemies[id] = visual
    attachSprite(to: visual, id: id)
    root.addChild(visual.figure.body)
    root.addChild(visual.warning)
    return visual
  }

  func present(_ simulation: DuelSimulation, deltaTime: Float) {
    primaryEnemyID = 0
    presentFighters(
      hero: simulation.hero, opponents: [.init(id: 0, fighter: simulation.enemy)],
      deltaTime: deltaTime)
    presentSprite(simulation.hero)
    let visual = enemyVisual(for: 0)
    visual.key = nil
    let fighter = simulation.enemy
    focusRing.position = [
      fighter.position.x, fighter.location.elevation(at: fighter.position), fighter.position.y,
    ]
    focusRing.isEnabled = simulation.isFocused
    presentWarning(fighter, fighting: simulation.outcome == .fighting, visual: visual)
  }

  func present(
    _ run: DungeonRun, deltaTime: Float, projection: CameraProjection? = nil
  ) {
    let view =
      projection
      ?? CameraRig(
        offset: WorldCamera.offset, fieldOfView: WorldCamera.fieldOfView, over: run.hero.position,
        orthographicHeight: WorldCamera.orthographicHeight, elevation: run.heroElevation
      ).projection(aspect: 1)
    let visible = run.visibleEnemies
    primaryEnemyID = run.activeEncounter ?? visible.first?.id ?? 0
    _ = enemyVisual(for: primaryEnemyID)
    presentFighters(hero: run.hero, opponents: visible, deltaTime: deltaTime)
    presentSprite(run.hero)
    environment.present(run, projection: view, deltaTime: deltaTime)
    focusRing.isEnabled = false
    if run.isFocused, let target = visible.first(where: { $0.id == run.activeEncounter }) {
      let fighter = target.fighter
      focusRing.position = [
        fighter.position.x, fighter.location.elevation(at: fighter.position), fighter.position.y,
      ]
      focusRing.isEnabled = true
    }
    for opponent in visible {
      let fighter = opponent.fighter
      let visual = enemyVisual(for: opponent.id)
      presentWarning(fighter, fighting: run.outcome == .fighting, visual: visual)
      if visual.warning.isEnabled, let action = fighter.action {
        let key = WarningKey(
          kind: action.kind, origin: fighter.position, direction: action.direction,
          shortcutOpen: run.shortcutOpen, location: fighter.location)
        if key != visual.key {
          visual.key = key
          prepareReachableWarning(
            action: action, origin: fighter.position, shortcutOpen: run.shortcutOpen,
            location: fighter.location, visual: visual)
        }
        visual.sweep.isEnabled = false
        visual.thrust.isEnabled = false
        // Cached vertices are already in world XZ; ramp heights follow the same authored surface.
        visual.warning.position = [0, 0.004, 0]
        visual.warning.orientation = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
        visual.reachable.isEnabled = visual.triangleCount > 0
        if visual.triangleCount == 0 { hideWarning(visual) }
      } else {
        visual.key = nil
      }
    }
    shortcutDoor.isEnabled = !run.shortcutOpen && run.visibilityLevel != .cellar
    let atHealingLevel = run.currentLevel == DungeonLayout.healingLevel
    suppliesAvailable.isEnabled = !run.suppliesRecovered && atHealingLevel
    suppliesRecovered.isEnabled = run.suppliesRecovered && atHealingLevel
    healingAvailable.isEnabled = !run.healingUsed && atHealingLevel
    healingSpent.isEnabled = run.healingUsed && atHealingLevel
    upperControl.isEnabled = run.currentLevel == .upper
    upperControlLocked.isEnabled = !run.shortcutOpen
    upperControlOpen.isEnabled = run.shortcutOpen
    exitMarker.isEnabled = run.currentLevel == DungeonLayout.exitLevel && !run.isOnStairs
    exitLocked.isEnabled = !run.suppliesRecovered
    exitReady.isEnabled = run.suppliesRecovered
    for frame in doorwayFrames { frame.isEnabled = run.visibilityLevel != .cellar }
    for (id, marker) in clearedMarkers {
      marker.isEnabled = run.clearedEncounters.contains(id) && run.visibilityLevel != .cellar
    }
  }

  func resetMotion() {
    hero.mannequin.resetMotion()
    spritePilot?.reset()
    for visual in enemies.values {
      visual.figure.mannequin.resetMotion()
      visual.sprite?.reset()
      visual.key = nil
      hideWarning(visual)
    }
    environment.reset()
  }

  private func prepareReachableWarning(
    action: DuelAction, origin: SIMD2<Float>, shortcutOpen: Bool, location: DuelLocation,
    visual: EnemyVisual
  ) {
    let space = DuelSpace.house(shortcutOpen: shortcutOpen)
    let surface = space.warningSurface(at: location)
    let floors = surface.floors
    let originElevation = location.elevation(at: origin)
    var endLocation = location
    let end = space.move(
      from: origin, location: &endLocation, delta: action.direction * action.lungeDistance,
      sliding: false)
    let endElevation = endLocation.elevation(at: end)
    let low = min(originElevation, endElevation) - 0.8
    let high = max(originElevation, endElevation) + 0.8
    let reach = action.profile.reach + action.lungeDistance + DuelArena.radius
    var cached: [(location: DuelLocation, triangles: [AttackWarningGeometry.Triangle])] = []
    var positions: [SIMD3<Float>] = []
    for patch in surface.patches {
      // Avoid regenerating a complete envelope for distant or vertically unrelated storeys.
      let nearest = simd_clamp(origin, patch.bounds.minimum, patch.bounds.maximum)
      guard simd_distance_squared(origin, nearest) <= reach * reach else { continue }
      let cornerHeights = [
        patch.bounds.minimum, patch.bounds.maximum,
        SIMD2(patch.bounds.minimum.x, patch.bounds.maximum.y),
        SIMD2(patch.bounds.maximum.x, patch.bounds.minimum.y),
      ].map { patch.elevation(at: $0) }
      guard cornerHeights.min()! <= high, cornerHeights.max()! >= low else { continue }
      let triangles: [AttackWarningGeometry.Triangle]
      if let entry = cached.first(where: { $0.location == patch.location }) {
        triangles = entry.triangles
      } else {
        triangles = AttackWarningGeometry.reachable(
          envelope: Self.envelope(kind: action.kind), origin: origin, direction: action.direction,
          floors: floors, obstacles: patch.obstacles, radius: DuelArena.radius)
        cached.append((patch.location, triangles))
      }
      for triangle in triangles
      where triangle.vertices.allSatisfy({ patch.bounds.contains($0) }) {
        let heights = triangle.vertices.map { patch.elevation(at: $0) }
        // A thrust may climb during its active travel; body obstruction can only shorten it.
        // Keep triangles intersecting the possible height band, including their interior.
        guard heights.min()! <= high, heights.max()! >= low else { continue }
        positions += zip(triangle.vertices, heights).map {
          SIMD3<Float>($0.0.x, $0.1, $0.0.y)
        }
      }
    }
    visual.reachable.children.removeAll()
    visual.triangleCount = positions.count / 3
    warningGenerationCount += 1
    guard !positions.isEmpty else { return }
    visual.reachable.addChild(
      Self.warningMesh(
        name: "\(visual.reachable.name).fill", positions: positions,
        indices: positions.indices.map { UInt32($0) }, opacity: 0.28))
  }

  private func hideWarning(_ visual: EnemyVisual) {
    visual.warning.isEnabled = false
    visual.sweep.isEnabled = false
    visual.thrust.isEnabled = false
    visual.reachable.isEnabled = false
    visual.kind = nil
  }

  private func presentFighters(
    hero fighter: DuelFighter, opponents: [DuelOpponent], deltaTime: Float
  ) {
    pose(
      hero, fighter: fighter, deltaTime: deltaTime,
      elevation: fighter.location.elevation(at: fighter.position))
    let visibleIDs = Set(opponents.map(\.id))
    for (id, visual) in enemies where !visibleIDs.contains(id) {
      visual.figure.body.isEnabled = false
      hideWarning(visual)
      visual.key = nil
    }
    for opponent in opponents {
      let visual = enemyVisual(for: opponent.id)
      let appeared = !visual.figure.body.isEnabled
      visual.figure.body.isEnabled = true
      pose(
        visual.figure, fighter: opponent.fighter, deltaTime: appeared ? 0 : deltaTime,
        elevation: opponent.fighter.location.elevation(at: opponent.fighter.position))
      presentEnemySprite(visual, fighter: opponent.fighter)
    }
  }

  private func buildDungeon() {
    root.addChild(environment.root)
    let void = Self.box(
      size: [100, 0.1, 100], position: [-8, -3.4, 1],
      color: UIColor(red: 0.035, green: 0.043, blue: 0.052, alpha: 1))
    void.name = "environment.void"
    root.addChild(void)
    for doorway in DungeonLayout.doorways {
      addDoorway(
        name: doorway.name, centre: doorway.centre, width: doorway.width, alongX: doorway.alongX)
    }
    let gate = DungeonLayout.shortcutGate
    let centre = (gate.bounds.minimum + gate.bounds.maximum) / 2
    let width = gate.bounds.maximum.y - gate.bounds.minimum.y
    shortcutDoor.name = "dungeon.shortcut.closed"
    for z in stride(from: -width / 2 + 0.16, through: width / 2 - 0.15, by: 0.28) {
      shortcutDoor.addChild(
        Self.box(
          size: [0.08, gate.height, 0.065], position: [centre.x, gate.height / 2, centre.y + z],
          color: UIColor(red: 0.38, green: 0.31, blue: 0.21, alpha: 1)))
    }
    for height: Float in [0.1, gate.height - 0.08] {
      shortcutDoor.addChild(
        Self.box(
          size: [0.1, 0.075, width], position: [centre.x, height, centre.y],
          color: UIColor(red: 0.38, green: 0.31, blue: 0.21, alpha: 1)))
    }
    root.addChild(shortcutDoor)
    environment.registerCrossing(shortcutDoor)
    // Both finds use the same rule-owned proximity area, but separate silhouettes and
    // states keep a full-health mission pickup from looking like a consumed medical reserve.
    let cache = DungeonLayout.healingPosition + SIMD2<Float>(0.34, 0)
    let package = DungeonLayout.healingPosition - SIMD2<Float>(0.34, 0)
    suppliesAvailable.name = "dungeon.supplies.available"
    suppliesRecovered.name = "dungeon.supplies.recovered"
    suppliesAvailable.addChild(
      Self.box(
        size: [0.5, 0.3, 0.48], position: [package.x, 0.15, package.y],
        color: UIColor(red: 0.68, green: 0.51, blue: 0.22, alpha: 1)))
    suppliesAvailable.addChild(
      Self.lamp(
        size: [0.12, 0.025, 0.48], position: [package.x, 0.313, package.y],
        color: UIColor(red: 0.97, green: 0.82, blue: 0.46, alpha: 1)))
    suppliesRecovered.addChild(
      Self.box(
        size: [0.5, 0.035, 0.48], position: [package.x, 0.0175, package.y],
        color: UIColor(red: 0.23, green: 0.22, blue: 0.18, alpha: 1)))
    suppliesAvailable.position.y = DungeonLayout.level(DungeonLayout.healingLevel).elevation
    suppliesRecovered.position.y = suppliesAvailable.position.y
    root.addChild(suppliesAvailable)
    root.addChild(suppliesRecovered)
    healingAvailable.name = "dungeon.healing.available"
    healingSpent.name = "dungeon.healing.spent"
    healingSpent.isEnabled = false
    let supply = Self.box(
      size: [0.5, 0.12, 0.48], position: [cache.x, 0.06, cache.y],
      color: UIColor(red: 0.22, green: 0.46, blue: 0.4, alpha: 1))
    healingAvailable.addChild(supply)
    for size: SIMD3<Float> in [[0.12, 0.035, 0.38], [0.38, 0.035, 0.12]] {
      healingAvailable.addChild(
        Self.lamp(
          size: size, position: [cache.x, 0.14, cache.y],
          color: UIColor(red: 0.73, green: 0.95, blue: 0.8, alpha: 1)))
    }
    healingSpent.addChild(
      Self.box(
        size: [0.5, 0.055, 0.48], position: [cache.x, 0.0275, cache.y],
        color: UIColor(red: 0.12, green: 0.18, blue: 0.17, alpha: 1)))
    healingAvailable.position.y = DungeonLayout.level(DungeonLayout.healingLevel).elevation
    healingSpent.position.y = healingAvailable.position.y
    root.addChild(healingAvailable)
    root.addChild(healingSpent)
    upperControl.name = "environment.upper-door-control"
    upperControl.position = [
      DungeonLayout.upperDiscovery.x, DungeonLayout.level(.upper).elevation,
      DungeonLayout.upperDiscovery.y,
    ]
    upperControl.addChild(
      Self.box(
        size: [0.48, 0.55, 0.38], position: [0, 0.275, 0],
        color: UIColor(red: 0.22, green: 0.24, blue: 0.25, alpha: 1)))
    upperControlLocked.name = "environment.upper-door-control.locked"
    upperControlLocked.addChild(
      Self.lamp(
        size: [0.75, 0.025, 0.75], position: [0, 0.015, 0],
        color: UIColor(red: 0.78, green: 0.7, blue: 0.42, alpha: 1)))
    upperControlOpen.name = "environment.upper-door-control.open"
    upperControlOpen.addChild(
      Self.lamp(
        size: [0.75, 0.025, 0.75], position: [0, 0.015, 0],
        color: UIColor(red: 0.42, green: 0.82, blue: 0.65, alpha: 1)))
    upperControlOpen.addChild(
      Self.lamp(
        size: [0.3, 0.035, 0.2], position: [0, 0.57, 0],
        color: UIColor(red: 0.65, green: 0.95, blue: 0.77, alpha: 1)))
    upperControl.addChild(upperControlLocked)
    upperControl.addChild(upperControlOpen)
    root.addChild(upperControl)
    for group in [
      suppliesAvailable, suppliesRecovered, healingAvailable, healingSpent, upperControl,
    ] {
      environment.registerSpriteGroup(group)
    }
    for encounter in DungeonLayout.encounters {
      let marker = Self.lamp(
        size: [0.42, 0.025, 0.42], position: [encounter.home.x, 0.015, encounter.home.y],
        color: UIColor(red: 0.68, green: 0.58, blue: 0.35, alpha: 1))
      marker.name = "dungeon.cleared.\(encounter.id)"
      marker.isEnabled = false
      root.addChild(marker)
      clearedMarkers.append((encounter.id, marker))
    }
    let entry = DungeonLayout.heroSpawn
    let checkpoint = Self.lamp(
      size: [0.95, 0.025, 0.95], position: [entry.x, 0.016, entry.y],
      color: UIColor(red: 0.66, green: 0.50, blue: 0.25, alpha: 1))
    checkpoint.name = "dungeon.checkpoint"
    root.addChild(checkpoint)
    let exit = DungeonLayout.exitPosition
    exitMarker.name = "dungeon.exit"
    exitLocked.name = "dungeon.exit.locked"
    exitLocked.addChild(
      Self.lamp(
        size: [0.9, 0.025, 0.9], position: [exit.x, 0.016, exit.y],
        color: UIColor(red: 0.28, green: 0.28, blue: 0.24, alpha: 1)))
    exitReady.name = "dungeon.exit.ready"
    exitReady.addChild(
      Self.lamp(
        size: [0.9, 0.025, 0.9], position: [exit.x, 0.016, exit.y],
        color: UIColor(red: 0.45, green: 0.87, blue: 0.68, alpha: 1)))
    exitReady.addChild(
      Self.lamp(
        size: [0.12, 0.04, 0.55], position: [exit.x, 0.045, exit.y],
        color: UIColor(red: 0.85, green: 0.98, blue: 0.86, alpha: 1)))
    exitMarker.addChild(exitLocked)
    exitMarker.addChild(exitReady)
    root.addChild(exitMarker)
  }

  private func addDoorway(name: String, centre: SIMD2<Float>, width: Float, alongX: Bool) {
    let doorway = Entity()
    doorway.name = "dungeon.doorway.\(name)"
    doorway.position = [centre.x, 0, centre.y]
    if !alongX { doorway.orientation = simd_quatf(angle: .pi / 2, axis: [0, 1, 0]) }
    // Door returns are cut away with nearby walls. Tall posts or a floating lintel can
    // obscure the feet/weapon even when the wall itself has already been lowered.
    for sign: Float in [-1, 1] {
      let x = sign * (width / 2 + 0.09)
      doorway.addChild(
        Self.box(
          size: [0.18, 0.22, 0.3], position: [x, 0.11, 0],
          color: UIColor(red: 0.22, green: 0.24, blue: 0.25, alpha: 1)))
      doorway.addChild(
        Self.lamp(
          size: [0.09, 0.08, 0.07], position: [x, 0.21, 0.18],
          color: UIColor(red: 0.95, green: 0.7, blue: 0.33, alpha: 1)))
    }
    doorway.addChild(
      Self.box(
        size: [width, 0.025, 0.15], position: [0, 0.006, 0],
        color: UIColor(red: 0.43, green: 0.35, blue: 0.22, alpha: 1)))
    root.addChild(doorway)
    doorwayFrames.append(doorway)
    environment.registerSpriteGroup(doorway)
  }

  private static func lamp(size: SIMD3<Float>, position: SIMD3<Float>, color: UIColor)
    -> ModelEntity
  {
    var material = UnlitMaterial()
    material.color = .init(tint: color)
    let light = ModelEntity(mesh: .generateBox(size: size), materials: [material])
    light.position = position
    return light
  }

  func play(_ events: [DuelEvent]) {
    for event in events {
      let sound: CombatSound?
      switch event {
      case .swung: sound = .swordSwing
      case .hit: sound = .strikeBody
      case .blocked, .guardBroken: sound = .strikeBlock
      default: sound = nil
      }
      guard let sound, let player = players[sound] else { continue }
      player.currentTime = 0
      player.play()
    }
  }

  func stopFeedback() {
    for visual in enemies.values {
      hideWarning(visual)
      visual.key = nil
    }
    for player in players.values {
      player.stop()
      player.currentTime = 0
    }
  }

  private func presentWarning(_ fighter: DuelFighter, fighting: Bool, visual: EnemyVisual) {
    hideWarning(visual)
    guard fighting, fighter.health > 0,
      let action = fighter.action, action.phase == .windup,
      action.kind == .sweep || action.kind == .thrust
    else { return }
    visual.warning.position = [
      fighter.position.x, fighter.location.elevation(at: fighter.position) + 0.004,
      fighter.position.y,
    ]
    visual.warning.orientation = simd_quatf(
      angle: Movement.yaw(towards: action.direction), axis: [0, 1, 0])
    visual.sweep.isEnabled = action.kind == .sweep
    visual.thrust.isEnabled = action.kind == .thrust
    visual.kind = action.kind
    if visual.key == nil {
      visual.triangleCount = Self.envelope(kind: action.kind).indices.count / 3
    }
    visual.warning.isEnabled = true
  }

  private static let sweepEnvelope = makeEnvelope(kind: .sweep)
  private static let thrustEnvelope = makeEnvelope(kind: .thrust)

  private static func envelope(kind: DuelAction.Kind) -> AttackWarningGeometry.Envelope {
    kind == .sweep ? sweepEnvelope : thrustEnvelope
  }

  private static func makeEnvelope(kind: DuelAction.Kind) -> AttackWarningGeometry.Envelope {
    let action = DuelAction(kind: kind, direction: [0, -1])
    let profile = action.profile
    return AttackWarningGeometry.envelope(
      reach: profile.reach + action.lungeDistance, halfAngle: profile.halfAngle,
      radius: DuelArena.radius,
      segments: kind == .sweep ? 32 : 12)
  }

  private static func warning(kind: DuelAction.Kind, prefix: String) -> Entity {
    // Contact tests a target disc, not a point. Include the same radius/range and angular
    // padding and committed travel in this full-action envelope. A thrust reaches its outer
    // edge only late in the active lunge; scenery or an occupied body can shorten that travel.
    // It is a preparation cue, not a promise of contact: timing and scenery still decide hits.
    // The 0.6m cutout preserves feet and the focus ring, inside normal 0.76m body separation.
    let geometry = envelope(kind: kind)
    let positions = geometry.positions.map { SIMD3<Float>($0.x, 0, $0.y) }
    let boundary = geometry.boundary.map { SIMD3<Float>($0.x, 0, $0.y) }
    var outline: [SIMD3<Float>] = []
    var outlineIndices: [UInt32] = []
    for index in boundary.indices {
      let start = boundary[index]
      let end = boundary[(index + 1) % boundary.count]
      let side = simd_normalize(simd_cross(end - start, [0, 1, 0])) * 0.014
      let base = UInt32(outline.count)
      let lift = SIMD3<Float>(0, 0.002, 0)
      outline += [start - side + lift, start + side + lift, end - side + lift, end + side + lift]
      outlineIndices += [base, base + 1, base + 2, base + 1, base + 3, base + 2]
    }
    let name = "\(prefix).\(kind == .sweep ? "sweep" : "thrust")"
    let entity = Entity()
    entity.name = name
    entity.isEnabled = false
    entity.addChild(
      warningMesh(
        name: "\(name).fill", positions: positions, indices: geometry.indices, opacity: 0.13))
    entity.addChild(
      warningMesh(
        name: "\(name).outline", positions: outline, indices: outlineIndices, opacity: 0.58))
    return entity
  }

  private static func warningMesh(
    name: String, positions: [SIMD3<Float>], indices: [UInt32], opacity: Float
  ) -> ModelEntity {
    var descriptor = MeshDescriptor(name: name)
    descriptor.positions = MeshBuffers.Positions(positions)
    descriptor.normals = MeshBuffers.Normals(Array(repeating: [0, 1, 0], count: positions.count))
    descriptor.primitives = .triangles(indices)
    guard let mesh = try? MeshResource.generate(from: [descriptor]) else {
      preconditionFailure("The primitive attack warning could not be generated: \(name)")
    }
    var material = UnlitMaterial()
    material.color = .init(tint: UIColor(red: 0.95, green: 0.64, blue: 0.2, alpha: 1))
    material.blending = .transparent(opacity: .init(floatLiteral: opacity))
    let entity = ModelEntity(mesh: mesh, materials: [material])
    entity.name = name
    return entity
  }

  private func pose(
    _ figure: Figure, fighter: DuelFighter, deltaTime: Float, elevation: Float = 0
  ) {
    figure.body.position = [fighter.position.x, elevation, fighter.position.y]
    figure.body.orientation = simd_quatf(angle: fighter.yaw, axis: [0, 1, 0])
    let drawnYaw = figure.mannequin.style.drawnYaw(for: fighter.yaw)
    figure.drawnFacing.orientation = simd_quatf(angle: drawnYaw - fighter.yaw, axis: [0, 1, 0])
    let action = fighter.action
    let angle: Float = action?.bladeAngle ?? 0
    let direction = simd_quatf(angle: angle, axis: [0, 1, 0])
    let hilt: Float
    if let action, action.kind == .thrust {
      hilt = action.bladeReach - figure.bladeLength
    } else {
      hilt = 0.35
    }
    figure.weapon.position = SIMD3<Float>(0, 1.08, 0) + direction.act([0, 0, -hilt])
    figure.weapon.orientation = direction
    figure.weapon.isEnabled = fighter.health > 0
    figure.shield.isEnabled = figure.hasShield && fighter.health > 0
    figure.shield.position = [-0.18, 1.05, -0.52]
    figure.shield.orientation = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
    let rightHand = figure.weapon.position + direction.act([0, 0, 0.08])
    let leftHand =
      figure.shield.isEnabled && fighter.guarding
      ? figure.shield.position + figure.shield.orientation.act([0, 0, 0.08]) : nil
    func drawnTarget(_ position: SIMD3<Float>) -> SIMD3<Float> {
      figure.mannequin.style == .stepped
        ? figure.drawnFacing.convert(position: position, from: figure.body) : position
    }
    figure.mannequin.pose(
      fighter: fighter, deltaTime: deltaTime,
      rightHand: fighter.health > 0 ? drawnTarget(rightHand) : nil,
      leftHand: fighter.health > 0 ? leftHand.map(drawnTarget) : nil)
    if !fighter.guarding {
      let hand = figure.mannequin.leftHand
      figure.shield.orientation = hand.orientation(relativeTo: figure.body)
      figure.shield.position =
        hand.position(relativeTo: figure.body) + figure.shield.orientation.act([0, 0, -0.08])
    }
  }

  private static func figure(
    name: String, color: UIColor, shield hasShield: Bool, style: MannequinStyle
  ) -> Figure {
    let body = Entity()
    body.name = "duel.\(name)"
    let mannequin = Mannequin(name: name, color: color, style: style)
    let drawnFacing = Entity()
    drawnFacing.name = "\(name).drawn-facing"
    body.addChild(drawnFacing)
    drawnFacing.addChild(mannequin.root)
    let weapon = Entity()
    weapon.name = "\(name).weapon"
    let length: Float = hasShield ? 1.45 : 1.70
    let blade = box(
      size: [hasShield ? 0.09 : 0.12, 0.075, length],
      position: [0, 0, -length / 2], color: .lightGray)
    blade.name = "\(name).blade"
    weapon.addChild(blade)
    let crossguard = box(size: [0.3, 0.08, 0.08], position: .zero, color: .darkGray)
    crossguard.name = "\(name).crossguard"
    weapon.addChild(crossguard)
    let grip = box(size: [0.07, 0.07, 0.18], position: [0, 0, 0.09], color: .darkGray)
    grip.name = "\(name).grip"
    weapon.addChild(grip)
    body.addChild(weapon)
    let shield = box(
      size: [0.68, 0.72, 0.13], position: [-0.48, 0.95, -0.08],
      color: UIColor(red: 0.7, green: 0.75, blue: 0.73, alpha: 1))
    shield.isEnabled = hasShield
    shield.name = "\(name).shield"
    body.addChild(shield)
    return Figure(
      body: body, drawnFacing: drawnFacing, mannequin: mannequin, weapon: weapon, shield: shield,
      bladeLength: length,
      hasShield: hasShield)
  }

  #if DEBUG
    private static func presentation(_ figure: Figure) -> MannequinPresentation {
      func yaw(_ entity: Entity) -> Float {
        let forward = entity.orientation(relativeTo: figure.body.parent).act([0, 0, -1])
        return atan2(-forward.x, -forward.z)
      }
      return MannequinPresentation(
        style: figure.mannequin.style, drawnYaw: yaw(figure.drawnFacing), bodyYaw: yaw(figure.body),
        weaponYaw: yaw(figure.weapon), selectedClip: figure.mannequin.selectedClip,
        sampledPoseTime: figure.mannequin.sampledPoseTime,
        basePoseRevision: figure.mannequin.basePoseRevision,
        rightGripGap: figure.mannequin.rightGripGap, leftGripGap: figure.mannequin.leftGripGap,
        enabled: figure.body.isEnabledInHierarchy)
    }
  #endif

  private static func box(size: SIMD3<Float>, position: SIMD3<Float>, color: UIColor)
    -> ModelEntity
  {
    let entity = ModelEntity(
      mesh: .generateBox(size: size),
      materials: [SimpleMaterial(color: color, roughness: 0.9, isMetallic: false)])
    entity.position = position
    return entity
  }
}
