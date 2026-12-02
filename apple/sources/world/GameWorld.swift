import Foundation
import Observation
import RealityKit
import simd

/// Samples shared input once, advances fixed rules, then presents their resolved state.
@MainActor
@Observable
final class GameWorld {
  let root = Entity()
  let controls = GameControls()
  let session = GameSession()
  private(set) var run = DungeonRun()
  var simulation: DuelSimulation { run.simulation }
  private(set) var observation = "Recover the cellar supplies and bring them outside."
  private(set) var retries = 0
  private(set) var hasReceivedInput = false

  @ObservationIgnored private let camera: WorldCamera
  @ObservationIgnored private let stage: DuelStage
  #if DEBUG && targetEnvironment(simulator)
    @ObservationIgnored private var audioComparison: AudioComparison?
    @ObservationIgnored private var audioReportFolder: URL?
    @ObservationIgnored private var audioReportWritten = false
  #endif
  @ObservationIgnored private var subscription: EventSubscription?
  @ObservationIgnored private var applicationActive = false
  @ObservationIgnored private var presented = false
  @ObservationIgnored private var accumulated: Float = 0
  @ObservationIgnored private var pendingAttack = false
  @ObservationIgnored private var pendingDodge = false
  @ObservationIgnored private var pendingFocus = false
  @ObservationIgnored private var lastGeneration = 0
  @ObservationIgnored private var wasReady = false
  @ObservationIgnored private var spriteLoading = false
  private(set) var spriteFailure: String?
  var spriteEnabled: Bool { stage.spriteEnabled }
  var spriteUnsupported: [String] { stage.spriteUnsupported }
  private(set) var houseTexturesEnabled = false
  private(set) var sceneSpritesEnabled = false
  private(set) var houseLightingEnabled = false
  #if DEBUG
    var houseLightingSnapshot: [String: Any] { stage.houseLightingSnapshot }
    var houseLightingValidationErrors: [String] { stage.houseLightingValidationErrors }
  #endif
  private static func wantsHouseLighting(_ defaults: UserDefaults) -> Bool {
    #if DEBUG
      return defaults.bool(forKey: "LauderHouseLighting")
    #else
      return true
    #endif
  }
  #if DEBUG
    @ObservationIgnored private(set) var playtest: PlaytestRunner?
    @ObservationIgnored private(set) var spriteProbe: SpriteProbe?
    @ObservationIgnored private var spriteViewport: [Float] = [0, 0, 0, 0]
    @ObservationIgnored private var spriteDisplayScale: Float = 1
    @ObservationIgnored private var houseComparison: HouseTextureComparison?
    @ObservationIgnored private var candleComparison: CandleLightingPilot?
    private var roomComparison: RoomLightingComparison?
    @ObservationIgnored private var houseLightingCapture: HouseLightingCapture?
    var lightingComparisonLabel: String? {
      roomComparison?.label ?? candleComparison?.label
        ?? (houseLightingEnabled && houseComparison != nil
          ? "House lighting comparison · movement disabled" : nil)
    }
    var spritePresentation: SpritePresentation? { stage.spritePresentation }
    var sceneSpritePieceCount: Int { stage.sceneSpritePieceCount }
    var sceneSpriteRGBABytes: Int { stage.sceneSpriteRGBABytes }
    var visibleEnemySpritesValid: Bool {
      stage.visibleEnemySpritesValid(for: run.visibleEnemies)
    }
    var sentryResourceFamilyCount: Int { stage.sentryResourceFamilyCount }
    var isSpriteCapture: Bool {
      (houseLightingEnabled && houseComparison != nil)
        || spriteProbe != nil || houseComparison != nil || candleComparison != nil
        || roomComparison != nil
    }

    func setSpriteViewport(rect: CGRect, displayScale: CGFloat) {
      spriteViewport = [Float(rect.minX), Float(rect.minY), Float(rect.width), Float(rect.height)]
      spriteDisplayScale = Float(displayScale)
    }

    func recordSpriteTrace(folder: URL, seconds: Float) throws {
      try stage.spritePilot?.recordTrace(
        folder: folder, seconds: seconds,
        projection: camera.projection(
          aspect: spriteViewport[3] > 0 ? spriteViewport[2] / spriteViewport[3] : 1),
        viewport: spriteViewport, displayScale: spriteDisplayScale)
    }

  #endif

  func prepareSpritePilot(
    load: (@MainActor () async throws -> Void)? = nil, defaults: UserDefaults = .standard
  ) async {
    #if DEBUG
      let name = defaults.string(forKey: "LauderSpriteProbe")
      let candleView =
        defaults.bool(forKey: "LauderCandlePilot")
        ? defaults.string(forKey: "LauderCandleView") ?? "inside" : nil
      let roomView = defaults.string(forKey: "LauderRoomLightingView")
      let wantsHouseLighting = Self.wantsHouseLighting(defaults)
      guard
        load != nil || defaults.bool(forKey: "LauderSpritePilot") || name != nil
          || candleView != nil || roomView != nil || wantsHouseLighting
      else {
        return
      }
    #endif
    spriteLoading = true
    controls.setActive(false)
    cancelPending()
    defer {
      spriteLoading = false
      controls.setActive(isActive)
      controls.requireNeutralInput()
    }
    do {
      if let load {
        try await load()
      } else {
        #if DEBUG
          // Frozen hero/room calibration controls remain separate from ordinary candidate play.
          if wantsHouseLighting {
            try await stage.enableHouseLighting()
            camera.setExposure(stage.houseLightingExposure)
            stage.setHouseLightingControls(
              sun: !defaults.bool(forKey: "LauderHouseSunOff"),
              candles: !defaults.bool(forKey: "LauderHouseCandlesOff"),
              blockers: !defaults.bool(forKey: "LauderHouseBlockersOff"))
          } else if let roomView {
            if session.mode != .paused { session.togglePause() }
            cancelPending()
            roomComparison = try await RoomLightingComparison(
              view: roomView,
              token: defaults.string(forKey: "LauderRoomCaptureToken") ?? "",
              stage: stage, camera: camera, owner: root)
          } else if let candleView {
            if session.mode != .paused { session.togglePause() }
            cancelPending()
            candleComparison = try await CandleLightingPilot(
              view: candleView,
              token: defaults.string(forKey: "LauderCandleCaptureToken") ?? "",
              stage: stage, camera: camera, owner: root, ruleClock: simulation.elapsed)
          } else if name != nil || defaults.string(forKey: "LauderHouseView") != nil
            || (defaults.bool(forKey: "LauderHouseTextures")
              && !defaults.bool(forKey: "LauderSceneSprites"))
          {
            if defaults.bool(forKey: "LauderSceneSprites") {
              try await stage.enableSceneSprites()
            } else {
              try await stage.enableSpritePilot()
              if defaults.bool(forKey: "LauderHouseTextures") {
                try await stage.enableHouseTextures()
              }
            }
          } else {
            try await stage.enableSceneSprites()
          }
        #else
          try await stage.enableHouseLighting()
          camera.setExposure(stage.houseLightingExposure)
        #endif
      }
      sceneSpritesEnabled = stage.sceneSpritesEnabled
      houseTexturesEnabled = stage.houseTexturesEnabled
      spriteFailure = nil
      #if DEBUG
        if wantsHouseLighting {
          if let view = defaults.string(forKey: "LauderHouseView") {
            if session.mode != .paused { session.togglePause() }
            cancelPending()
            houseComparison = try HouseTextureComparison(
              view: view, stage: stage, camera: camera, ruleClock: simulation.elapsed)
          } else {
            stage.present(run, deltaTime: 0, projection: camera.projection(aspect: 1))
          }
          houseLightingCapture = HouseLightingCapture(
            view: defaults.string(forKey: "LauderHouseView") ?? "gameplay",
            token: defaults.string(forKey: "LauderHouseLightingToken") ?? "",
            initialClock: simulation.elapsed, isStatic: houseComparison != nil)
          houseLightingEnabled = true
        } else if candleComparison != nil || roomComparison != nil {
          // The lighting proof owns only render fixtures; its tick never advances the run.
        } else if let name {
          if session.mode != .paused { session.togglePause() }
          cancelPending()
          spriteProbe = try SpriteProbe(
            name: name,
            documents: FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0],
            stage: stage, camera: camera, owner: root, ruleClock: simulation.elapsed)
        } else if let view = defaults.string(forKey: "LauderHouseView") {
          if session.mode != .paused { session.togglePause() }
          cancelPending()
          houseComparison = try HouseTextureComparison(
            view: view, stage: stage, camera: camera,
            ruleClock: simulation.elapsed)
        } else {
          stage.present(run, deltaTime: 0, projection: camera.projection(aspect: 1))
        }
      #else
        stage.present(run, deltaTime: 0, projection: camera.projection(aspect: 1))
        houseLightingEnabled = stage.houseLightingEnabled
      #endif
    } catch {
      spriteFailure = Game.assetFailureMessage
      #if DEBUG
        if Self.wantsHouseLighting(defaults) {
          spriteFailure = "House lighting preview failed: \(error)"
        } else if defaults.string(forKey: "LauderRoomLightingView") != nil {
          spriteFailure = "Room lighting comparison failed: \(error)"
        } else if defaults.bool(forKey: "LauderHouseTextures") {
          spriteFailure = "House texture comparison failed: \(error)"
        }
      #endif
      // A failed sprite preview must neither silently fall back nor run an invisible hero.
      stage.hideHeroForInvalidSpritePilot()
      cancelPending()
    }
  }

  var isActive: Bool { applicationActive && presented && !spriteLoading && spriteFailure == nil }
  var isPaused: Bool { session.mode == .paused }
  var visualStyle: MannequinStyle { stage.visualStyle }

  init(style: MannequinStyle = .current) {
    if Self.wantsHouseLighting(.standard) {
      camera = WorldCamera(
        orthographicHeight: WorldCamera.orthographicHeight(forPitch: 35),
        offset: WorldCamera.offset(forPitch: 35))
    } else {
      #if DEBUG
        if UserDefaults.standard.string(forKey: "LauderRoomLightingView") != nil {
          camera = WorldCamera(orthographicHeight: 9, offset: WorldCamera.offset(forPitch: 35))
        } else {
          camera = WorldCamera()
        }
      #else
        camera = WorldCamera()
      #endif
    }
    #if DEBUG && targetEnvironment(simulator)
      let requestedAudio = UserDefaults.standard.string(forKey: "LauderAudioComparison")
      let audioMode = requestedAudio.flatMap(AudioComparison.Mode.init(rawValue:))
      precondition(requestedAudio == nil || audioMode != nil, "Unknown audio comparison")
      let preparedStage = DuelStage(
        style: style, prepareSounds: audioMode == nil || audioMode == .baseline)
      stage = preparedStage
      if let audioMode {
        let library = UserDefaults.standard.string(forKey: "LauderAudioLibrary")
          .map { URL(fileURLWithPath: $0, isDirectory: true) }
        do {
          audioComparison = try AudioComparison(
            mode: audioMode, library: library,
            baselinePlayback: { preparedStage.play($0) })
          audioReportFolder = FileManager.default.urls(
            for: .documentDirectory, in: .userDomainMask)[0]
            .appending(path: "audio-comparison")
            .appending(path: String(Int64(Date().timeIntervalSince1970 * 1_000_000)))
        } catch {
          preconditionFailure("Audio comparison setup failed: \(error)")
        }
      }
    #else
      stage = DuelStage(style: style)
    #endif

    root.name = "dungeon"
    root.addChild(stage.root)
    camera.attach(to: root)
    camera.reset(
      hero: run.hero.position, enemy: run.enemy?.position ?? run.hero.position,
      isFocused: run.isFocused, heroElevation: run.heroElevation,
      enemyElevation: run.enemyElevation)
    stage.present(run, deltaTime: 0, projection: camera.projection(aspect: 1))
    #if DEBUG
      if UserDefaults.standard.bool(forKey: "LauderSceneSpriteExport") {
        let file = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
          .appending(path: "house-sprite-geometry.json")
        do { try stage.exportHouseSpriteSnapshot(to: file) } catch {
          spriteFailure = "Scene sprite geometry export failed: \(error)"
        }
      }
    #endif
  }

  func projection(aspect: Float) -> CameraProjection { camera.projection(aspect: aspect) }

  func attach(_ subscription: EventSubscription) {
    self.subscription?.cancel()
    self.subscription = subscription
    presented = true
    controls.setActive(isActive)
    cancelPending()
  }

  func setActive(_ active: Bool) {
    guard active != applicationActive else { return }
    applicationActive = active
    #if DEBUG
      if !active {
        spriteProbe?.cancel(reason: "application became inactive", ruleClock: simulation.elapsed)
      }
    #endif
    controls.setActive(isActive)
    cancelPending()
  }

  func stop() {
    presented = false
    subscription?.cancel()
    subscription = nil
    controls.setActive(false)
    cancelPending()
  }

  func retry() {
    run.retry()
    resetPresentation(message: "Supplies reset. An opened service entrance stays open.")
  }

  func restart() {
    run.restart()
    resetPresentation(
      message: "Fresh mission. Supplies and medical reserve restored; service door closed.")
  }

  private func resetPresentation(message: String) {
    session.restart()
    retries += 1
    observation = message
    cancelPending()
    controls.requireNeutralInput()
    stage.resetMotion()
    camera.reset(
      hero: run.hero.position, enemy: run.enemy?.position ?? run.hero.position,
      isFocused: run.isFocused, heroElevation: run.heroElevation,
      enemyElevation: run.enemyElevation)
    stage.present(run, deltaTime: 0, projection: camera.projection(aspect: 1))
  }

  private func cancelPending() {
    accumulated = 0
    pendingAttack = false
    pendingDodge = false
    pendingFocus = false
    wasReady = false
    run.interrupt()
    _ = run.takeEvents()
    stage.stopFeedback()
    #if DEBUG && targetEnvironment(simulator)
      audioComparison?.stop()
      writeAudioComparisonReport()
    #endif
  }

  private func playFeedback(_ events: [DungeonEvent]) {
    #if DEBUG && targetEnvironment(simulator)
      if let audioComparison {
        audioComparison.play(events)
        return
      }
    #endif
    stage.play(
      events.compactMap { event in
        if case .combat(let combat) = event { combat } else { nil }
      })
  }

  #if DEBUG && targetEnvironment(simulator)
    private func writeAudioComparisonReport() {
      guard let audioComparison, let folder = audioReportFolder else { return }
      do {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try audioComparison.writeReport(to: folder.appending(path: "audio.json"))
        let context: [String: Any] = [
          "baselineSoundPreparationNanoseconds": stage.soundPreparationNanoseconds,
          "nativeHouseLighting": houseLightingEnabled,
          "ruleClock": simulation.elapsed,
          "playtestFinished": playtest?.isFinished == true,
        ]
        try JSONSerialization.data(withJSONObject: context, options: [.sortedKeys])
          .write(to: folder.appending(path: "context.json"), options: .atomic)
      } catch {
        observation = "Audio comparison report failed."
      }
    }
  #endif

  func step(deltaTime: TimeInterval) {
    guard isActive else { return }
    #if DEBUG
      if let roomComparison {
        roomComparison.tick(
          viewport: spriteViewport, displayScale: spriteDisplayScale, ruleClock: simulation.elapsed)
        return
      }
      if let candleComparison {
        candleComparison.tick(
          camera: camera, ruleClock: simulation.elapsed,
          viewport: spriteViewport, displayScale: spriteDisplayScale)
        return
      }
      if let houseComparison {
        houseComparison.tick(
          stage: stage, camera: camera,
          aspect: spriteViewport[3] > 0 ? spriteViewport[2] / spriteViewport[3] : 1,
          ruleClock: simulation.elapsed)
        houseLightingCapture?.tick(
          snapshot: { stage.houseLightingSnapshot }, viewport: spriteViewport,
          displayScale: spriteDisplayScale, ruleClock: simulation.elapsed)
        return
      }
      if let spriteProbe {
        spriteProbe.tick(
          ruleClock: simulation.elapsed, viewport: spriteViewport,
          displayScale: spriteDisplayScale)
        return
      }
      if let runner = playtest, !runner.isFinished {
        controls.scriptedRaw = runner.input(world: self)
      }
    #endif
    let started = DispatchTime.now().uptimeNanoseconds
    let before = controls.touchGeneration
    let mode = session.mode
    let input = controls.sample(mode: mode)
    if before != controls.touchGeneration { cancelPending() }
    update(with: input, sampledIn: mode, deltaTime: Float(deltaTime))
    #if DEBUG
      recordPlaytest(
        deltaTime: Float(deltaTime),
        milliseconds: Double(DispatchTime.now().uptimeNanoseconds - started) / 1_000_000)
    #endif
  }

  /// Headless tests and the rendered runner use the same resolver and frame transaction.
  func update(raw: InputRules.Raw, deltaTime: Float) {
    let mode = session.mode
    let input = controls.resolve(raw, mode: mode)
    update(with: input, sampledIn: mode, deltaTime: deltaTime)
  }

  func update(
    with input: InputRules.Input, sampledIn mode: GameSession.Mode, deltaTime: Float
  ) {
    #if DEBUG
      guard roomComparison == nil && !(houseLightingEnabled && houseComparison != nil) else {
        return
      }
    #endif
    guard !spriteLoading, spriteFailure == nil else { return }
    guard deltaTime.isFinite, deltaTime > 0 else { return }
    if lastGeneration != controls.touchGeneration {
      cancelPending()
      lastGeneration = controls.touchGeneration
    }
    if input.pausePressed {
      session.togglePause()
      controls.requireNeutralInput()
      cancelPending()
      return
    }
    if mode == .paused {
      if input.restartPressed {
        restart()
      } else if input.actionPressed {
        if session.pauseChoice == .restart {
          restart()
        } else {
          session.togglePause()
          controls.requireNeutralInput()
          cancelPending()
        }
      } else {
        session.movePauseChoice(by: input.menuMove)
      }
      return
    }
    if input.restartPressed {
      restart()
      return
    }
    if run.outcome != .fighting && input.actionPressed {
      if run.outcome == .won { restart() } else { retry() }
      return
    }
    let ready = !controls.needsNeutralInput && session.mode == .exploring
    guard ready, run.outcome == .fighting else {
      if wasReady { cancelPending() }
      return
    }
    wasReady = true
    if input.focusPressed {
      pendingFocus = true
      pendingAttack = false
      pendingDodge = false
    }
    if !pendingFocus {
      pendingAttack = pendingAttack || input.attackPressed
      pendingDodge = pendingDodge || input.dodgePressed
    }
    let direction = Movement.direction(for: input.movement, cameraOffset: WorldCamera.offset)
    if !hasReceivedInput,
      simd_length_squared(direction) > 0.0001 || input.attackPressed || input.dodgePressed
        || input.focusPressed || input.guardHeld || input.sprintHeld
    {
      hasReceivedInput = true
    }
    accumulated += min(deltaTime, 1 / 15)
    while accumulated >= DuelSimulation.fixedStep && run.outcome == .fighting {
      accumulated -= DuelSimulation.fixedStep
      run.step(
        DuelCommand(
          movement: [direction.x, direction.z], attackPressed: pendingAttack,
          guardHeld: input.guardHeld, sprintHeld: input.sprintHeld, dodgePressed: pendingDodge,
          focusPressed: pendingFocus),
        deltaTime: DuelSimulation.fixedStep)
      pendingAttack = false
      pendingDodge = false
      pendingFocus = false
    }
    let events = run.takeEvents()
    camera.update(
      hero: run.hero.position, enemy: run.enemy?.position ?? run.hero.position,
      isFocused: run.isFocused, heroElevation: run.heroElevation,
      enemyElevation: run.enemyElevation, deltaTime: min(deltaTime, 1 / 15))
    stage.present(
      run, deltaTime: min(deltaTime, 1 / 15), projection: camera.projection(aspect: 1))
    #if DEBUG
      houseLightingCapture?.tick(
        snapshot: { stage.houseLightingSnapshot }, viewport: spriteViewport,
        displayScale: spriteDisplayScale, ruleClock: simulation.elapsed)
    #endif
    if isActive {
      playFeedback(events)
    }
    for event in events {
      switch event {
      case .combat(.blocked):
        observation = "Blocked. Keep stamina for the answer."
      case .combat(.evaded):
        observation = "Evaded. The enemy is committed."
      case .combat(.guardBroken): observation = "Guard broken. Release guard and regain space."
      case .combat(.hit(.hero)): observation = "Hit. Watch the pose before the next attack."
      case .combat(.hit(.enemy)):
        observation = "An opening earned."
      case .encounterStarted:
        observation =
          run.enemies.count > 1
          ? "More enemies alerted. Keep space and an escape route."
          : "Enemy alerted. It can follow through rooms and stairs."
      case .encounterCleared: observation = "Passage clear. Explore before moving on."
      case .healed: observation = "Medical reserve used. Health recovered for this attempt."
      case .suppliesRecovered:
        observation = "Cellar supplies secured. Return to the southwest street exit."
      case .shortcutOpened:
        observation = "West service door opened. The rear route reaches the cellar."
      case .finished(.won): observation = "Supplies brought safely outside. Mission complete."
      case .finished(.lost): observation = "Return to the checkpoint and try another approach."
      default: break
      }
    }
  }

  #if DEBUG
    var heroPresentation: MannequinPresentation { stage.heroPresentation }
    var enemyPresentation: MannequinPresentation { stage.enemyPresentation }
    var enemyPresentations: [(id: Int, presentation: MannequinPresentation)] {
      stage.enemyPresentations
    }
    var warningIDs: Set<Int> { stage.warningIDs }
    var warningTriangleCount: Int { stage.warningTriangleCount }
    var environmentRoofVisible: Bool { stage.environmentRoofVisible }
    var environmentCutWallCount: Int { stage.environmentCutWallCount }
    var cutawayLevels: [String: Float] { stage.cutawayLevels }
    var interiorVisible: Bool { stage.interiorVisible }
    var sectionValidationErrors: [String] { stage.sectionValidationErrors }

    func startPlaytest(_ name: String) {
      guard let runner = PlaytestRunner(scenario: name, recording: true) else {
        observation = "Unknown playtest: \(name)"
        return
      }
      playtest = runner
      #if targetEnvironment(simulator)
        audioReportWritten = false
      #endif
      controls.scriptedRaw = .init()
    }

    private func recordPlaytest(deltaTime: Float, milliseconds: Double) {
      guard playtest != nil else { return }
      playtest?.record(world: self, deltaTime: deltaTime, milliseconds: milliseconds)
      #if targetEnvironment(simulator)
        if playtest?.isFinished == true, !audioReportWritten {
          writeAudioComparisonReport()
          audioReportWritten = true
        }
      #endif
      if let status = playtest?.status {
        observation = "\(status) · \(heroPresentation.style.rawValue)"
      }
    }
  #endif
}
