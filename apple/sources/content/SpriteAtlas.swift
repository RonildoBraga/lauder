#if DEBUG
  import Foundation
  import simd

  /// Checked capture data. It selects pictures; fighter state remains authoritative.
  struct SpriteAtlas: Decodable, Sendable {
    struct Page: Decodable, Sendable {
      let file: String
      let sha256: String
      let size: [Int]
    }
    struct Camera: Decodable, Sendable {
      let pitchDegrees: Float
      let yawDegrees: Float
    }
    struct Assembly: Decodable, Sendable {
      struct Equipment: Decodable, Sendable {
        let bladeSize: [Float]
        let crossguardSize: [Float]
        let gripSize: [Float]
        let shieldSize: [Float]
        let weaponHeight: Float
        let hiltDistance: Float
        let gripOffset: Float
      }
      let palette: [String: [Float]]
      let equipment: Equipment
      let roughness: Float
      let metallic: Float
    }
    struct Canvas: Decodable, Sendable {
      let pivot: [Float]
      let size: [Int]
    }
    struct PhaseSample: Decodable, Sendable {
      let progress: Float
      let sample: Int
    }
    struct Clip: Decodable, Sendable {
      let duration: Float
      let loop: Bool
      let nominalSpeed: Float
      let samples: Int
      let canvases: [Canvas]
      let phases: [String: [PhaseSample]]?
    }
    struct Frame: Decodable, Sendable {
      let id: String
      let clip: String
      let direction: Int
      let sample: Int
      let yawDegrees: Float
      let page: Int
      let rect: [Int]
      let pivot: [Float]
      let alphaBounds: [Int]
      let poseTime: Float
      let cycle: Float?
      let phase: String?
      let phaseProgress: Float?
      let landmarks: [String: [Float]]
      let projectedLandmarks: [String: [Float]]
    }
    struct Selection: Sendable {
      let frame: Frame
      let requestedClip: String
      let sourcePoseTime: Float
      let phase: String?
      let phaseProgress: Float?
      let reasons: [String]
      var supported: Bool { reasons.isEmpty }
    }
    enum Failure: Error, CustomStringConvertible {
      case invalid(String)
      var description: String {
        switch self {
        case .invalid(let reason): return "Invalid sprite pilot: \(reason)"
        }
      }
    }

    let version: Int
    let pages: [Page]
    let clips: [String: Clip]
    let frames: [Frame]
    let directionsDegrees: [Float]
    let camera: Camera
    let pixelsPerMetre: Float
    let mipmaps: Bool
    let rgba8BaseBytes: Int
    let maximumRightGripGap: Float
    let assembly: Assembly

    static func load(bundle: Bundle = .main) throws -> Self {
      guard let url = bundle.url(forResource: "mannequin-atlas", withExtension: "json") else {
        throw Failure.invalid("missing manifest")
      }
      let result = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
      try result.validate()
      return result
    }

    func validate() throws {
      func require(_ condition: Bool, _ reason: String) throws {
        if !condition { throw Failure.invalid(reason) }
      }
      try require(version == 1 && !mipmaps, "schema/mipmap policy")
      try require(camera.pitchDegrees == 35 && camera.yawDegrees == 45, "capture camera")
      try require(pixelsPerMetre.isFinite && pixelsPerMetre > 0, "capture scale")
      try require(directionsDegrees == [-135, -90, -45, 0, 45, 90, 135, 180], "directions")
      try require(Set(clips.keys) == ["idle", "run", "slash"], "clip scope")
      try require(pages.count == 2 && frames.count == 208, "bounded pilot scope")
      var bytes = 0
      for (index, page) in pages.enumerated() {
        try require(page.file == "mannequin-atlas-\(index).png", "page identity")
        try require(
          page.size.count == 2 && page.size.allSatisfy { 0 < $0 && $0 <= 2048 }, "page dimensions")
        try require(page.sha256.count == 64, "page digest")
        bytes += page.size[0] * page.size[1] * 4
      }
      try require(bytes == rgba8BaseBytes && bytes <= 32 * 1024 * 1024, "logical RGBA budget")
      try require(Set(frames.map(\.id)).count == frames.count, "duplicate frames")
      for frame in frames {
        try require(
          (0..<8).contains(frame.direction) && pages.indices.contains(frame.page), "frame identity")
        guard let clip = clips[frame.clip] else { throw Failure.invalid("frame clip") }
        try require(
          clip.canvases.count == 8 && (0..<clip.samples).contains(frame.sample), "frame sample")
        try require(
          frame.rect.count == 4 && frame.pivot.count == 2 && frame.alphaBounds.count == 4,
          "frame shape")
        let r = frame.rect
        try require(
          r[0] >= 0 && r[1] >= 0 && r[2] > 0 && r[3] > 0
            && r[0] + r[2] <= pages[frame.page].size[0]
            && r[1] + r[3] <= pages[frame.page].size[1], "frame rectangle")
        try require(frame.pivot.allSatisfy(\.isFinite) && frame.poseTime.isFinite, "finite frame")
        try require(frame.id == "\(frame.clip).d\(frame.direction).s\(frame.sample)", "frame key")
      }
      for phase in ["windup", "active", "recovery"] {
        guard let samples = clips["slash"]?.phases?[phase] else {
          throw Failure.invalid("phase aliases")
        }
        try require(samples.first?.progress == 0 && samples.last?.progress == 1, "phase endpoints")
      }
    }

    func frame(clip: String, direction: Int, sample: Int) -> Frame {
      let id = "\(clip).d\(direction).s\(sample)"
      guard let frame = frames.first(where: { $0.id == id }) else {
        preconditionFailure("Checked sprite frame is missing: \(id)")
      }
      return frame
    }

    func direction(for yaw: Float) -> Int {
      let snapped = MannequinStyle.stepped.drawnYaw(for: yaw)
      return directionsDegrees.indices.min {
        abs(Self.angle(snapped - directionsDegrees[$0] * .pi / 180))
          < abs(Self.angle(snapped - directionsDegrees[$1] * .pi / 180))
      }!
    }

    func select(
      fighter: DuelFighter, clip requested: String, time: Float,
      sourceDuration: Float? = nil
    ) -> Selection {
      var reasons: [String] = []
      if fighter.health <= 0 { reasons.append("death") }
      if fighter.guarding {
        reasons.append(requested == "idle" || requested == "guard" ? "guard" : "moving-guard")
      }
      if fighter.stagger > 0 { reasons.append("stagger") }
      if fighter.hitFlash > 0 { reasons.append("layered-reaction") }
      if clips[requested] == nil { reasons.append(requested) }
      let action = fighter.action
      if let action, action.kind != .slash { reasons.append(String(describing: action.kind)) }
      let chosen =
        clips[requested] != nil
        ? requested
        : action != nil
          ? "slash"
          : ["walk", "jog", "backward", "strafe_left", "strafe_right"].contains(requested)
            ? "run" : "idle"
      let clip = clips[chosen]!
      var selectedPhase: String?
      var selectedProgress: Float?
      let sample: Int
      if chosen == "slash", let action {
        let phase = String(describing: action.phase)
        let entry = clip.phases![phase]!.min {
          abs($0.progress - action.phaseProgress) < abs($1.progress - action.phaseProgress)
        }!
        sample = entry.sample
        selectedPhase = phase
        selectedProgress = entry.progress
      } else if chosen == "run" {
        let duration = max(0.0001, sourceDuration ?? clip.duration)
        let cycle = max(0, time).truncatingRemainder(dividingBy: duration) / duration
        sample = Int((cycle * Float(clip.samples)).rounded()) % clip.samples
      } else {
        sample = 0
      }
      return Selection(
        frame: frame(clip: chosen, direction: direction(for: fighter.yaw), sample: sample),
        requestedClip: requested, sourcePoseTime: time, phase: selectedPhase,
        phaseProgress: selectedProgress, reasons: Array(Set(reasons)).sorted())
    }

    static func angle(_ radians: Float) -> Float { atan2(sin(radians), cos(radians)) }
  }

  /// Two degrees of visual-only retention suppresses demonstrated sector-edge input noise.
  struct SpriteHeading: Sendable {
    private(set) var direction: Int?
    static let retentionDegrees: Float = 2

    mutating func select(yaw: Float, atlas: SpriteAtlas) -> Int {
      let nearest = atlas.direction(for: yaw)
      if let direction,
        abs(SpriteAtlas.angle(yaw - atlas.directionsDegrees[direction] * .pi / 180))
          <= (22.5 + Self.retentionDegrees) * .pi / 180
      {
        return direction
      }
      direction = nearest
      return nearest
    }
  }
#endif
