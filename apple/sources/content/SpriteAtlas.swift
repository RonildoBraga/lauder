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
      let shieldHoldPosition: [Float]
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
  struct Box: Codable, Sendable {
    let name: String
    let position: [Float]
    let rotation: [Float]
    let size: [Float]
    let colour: [Float]
  }
  struct Frame: Decodable, Sendable {
    let id: String
    let clip: String
    let direction: Int
    let sample: Int
    let yawDegrees: Float
    let page: Int
    let rect: [Int]
    let crop: [Int]
    let pivot: [Float]
    let alphaBounds: [Int]
    let poseTime: Float
    let cycle: Float?
    let phase: String?
    let phaseProgress: Float?
    let boxes: [Box]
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

  static let clipSamples = ["idle": 1, "run": 12, "slash": 13, "walk": 12, "guard": 1, "dodge": 13]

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
    func finite(_ values: [Float], count: Int) -> Bool {
      values.count == count && values.allSatisfy(\.isFinite)
    }
    try require(version == 2 && !mipmaps, "schema/mipmap policy")
    try require(camera.pitchDegrees == 35 && camera.yawDegrees == 45, "capture camera")
    try require(pixelsPerMetre.isFinite && pixelsPerMetre > 0, "capture scale")
    try require(directionsDegrees == [-135, -90, -45, 0, 45, 90, 135, 180], "directions")
    try require(Set(clips.keys) == Set(Self.clipSamples.keys), "clip scope")
    try require(!pages.isEmpty && pages.count <= 8 && frames.count == 416, "bounded capture scope")
    try require(finite(assembly.equipment.shieldHoldPosition, count: 3), "guard shield target")
    var bytes = 0
    for (index, page) in pages.enumerated() {
      try require(page.file == "mannequin-atlas-\(index).png", "page identity")
      try require(
        page.size.count == 2 && page.size.allSatisfy { 0 < $0 && $0 <= 2048 }, "page dimensions")
      try require(
        page.sha256.count == 64 && page.sha256.allSatisfy(\.isHexDigit), "page digest")
      bytes += page.size[0] * page.size[1] * 4
    }
    try require(bytes == rgba8BaseBytes && bytes <= 32 * 1024 * 1024, "logical RGBA budget")
    try require(Set(frames.map(\.id)).count == frames.count, "duplicate frames")
    let expectedNames = Set(
      MannequinLibrary.shared.proxies.map(\.name) + ["blade", "crossguard", "grip", "shield"])
    for (name, clip) in clips {
      try require(
        clip.samples == Self.clipSamples[name] && clip.canvases.count == 8, "clip samples")
      try require(
        clip.duration.isFinite && clip.duration > 0 && clip.nominalSpeed.isFinite, "clip timing")
      for canvas in clip.canvases {
        try require(
          canvas.size.count == 2 && canvas.size.allSatisfy { $0 > 0 && $0 <= 2048 }
            && finite(canvas.pivot, count: 2), "capture canvas")
      }
    }
    for frame in frames {
      try require(
        (0..<8).contains(frame.direction) && pages.indices.contains(frame.page), "frame identity")
      guard let clip = clips[frame.clip] else { throw Failure.invalid("frame clip") }
      try require((0..<clip.samples).contains(frame.sample), "frame sample")
      try require(
        frame.rect.count == 4 && frame.crop.count == 4 && finite(frame.pivot, count: 2)
          && frame.alphaBounds.count == 4, "frame shape")
      let r = frame.rect
      let c = frame.crop
      let canvas = clip.canvases[frame.direction]
      try require(
        r[0] >= 0 && r[1] >= 0 && r[2] > 0 && r[3] > 0
          && r[0] + r[2] <= pages[frame.page].size[0]
          && r[1] + r[3] <= pages[frame.page].size[1], "frame rectangle")
      try require(
        c[0] >= 0 && c[1] >= 0 && c[2] == r[2] && c[3] == r[3]
          && c[0] + c[2] <= canvas.size[0] && c[1] + c[3] <= canvas.size[1], "lossless crop")
      try require(
        abs(frame.pivot[0] - (canvas.pivot[0] - Float(c[0]))) < 0.0001
          && abs(frame.pivot[1] - (canvas.pivot[1] - Float(c[1]))) < 0.0001, "crop pivot")
      try require(frame.poseTime.isFinite, "finite pose time")
      try require(frame.id == "\(frame.clip).d\(frame.direction).s\(frame.sample)", "frame key")
      try require(frame.yawDegrees == directionsDegrees[frame.direction], "frame heading")
      try require(
        frame.boxes.count == 21 && Set(frame.boxes.map(\.name)) == expectedNames,
        "depth geometry membership")
      for box in frame.boxes {
        try require(
          finite(box.position, count: 3) && finite(box.rotation, count: 4)
            && finite(box.size, count: 3) && box.size.allSatisfy { $0 > 0 }
            && finite(box.colour, count: 3) && box.colour.allSatisfy { 0...1 ~= $0 },
          "depth geometry shape")
        let length = box.rotation.reduce(Float(0)) { $0 + $1 * $1 }
        try require(abs(length - 1) < 0.0002, "depth geometry rotation")
      }
    }
    for name in ["slash", "dodge"] {
      for phase in ["windup", "active", "recovery"] {
        guard let samples = clips[name]?.phases?[phase] else {
          throw Failure.invalid("phase aliases")
        }
        try require(samples.first?.progress == 0 && samples.last?.progress == 1, "phase endpoints")
        try require(
          samples.allSatisfy {
            $0.progress.isFinite && (0..<clips[name]!.samples).contains($0.sample)
          }, "phase sample")
      }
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
    if fighter.guarding && requested != "idle" && requested != "guard" {
      reasons.append("moving-guard")
    }
    if fighter.stagger > 0 { reasons.append("stagger") }
    if fighter.hitFlash > 0 { reasons.append("layered-reaction") }
    if clips[requested] == nil { reasons.append(requested) }
    let action = fighter.action
    let actionClip = action.map { String(describing: $0.kind) }
    let acceptedClip = actionClip.flatMap { ["slash", "dodge"].contains($0) ? $0 : nil }
    if let actionClip, acceptedClip == nil { reasons.append(actionClip) }
    let chosen =
      acceptedClip
      ?? (action != nil
        ? "idle"
        : fighter.guarding
          ? "guard"
          : clips[requested] != nil
            ? requested
            : ["jog", "backward", "strafe_left", "strafe_right"].contains(requested)
              ? "walk" : "idle")
    let clip = clips[chosen]!
    var selectedPhase: String?
    var selectedProgress: Float?
    let sample: Int
    if let action, acceptedClip != nil {
      let phase = String(describing: action.phase)
      let entry = clip.phases![phase]!.min {
        abs($0.progress - action.phaseProgress) < abs($1.progress - action.phaseProgress)
      }!
      sample = entry.sample
      selectedPhase = phase
      selectedProgress = entry.progress
    } else if clip.loop {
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
