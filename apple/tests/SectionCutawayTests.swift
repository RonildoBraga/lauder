import Testing
import simd

@testable import Lauder

struct SectionCutawayTests {
  private let view = CameraProjection(
    eye: [10, 10, 10], target: .zero, fieldOfView: 24, aspect: 2, orthographicHeight: 20)
  private let section = SectionCutaway.Section(
    minimum: .zero, maximum: [4, 9, 4], levels: [6, 0.28, 3, 3])

  @Test func reductionRetainsTheHighestClearStoreyAndUsesEveryRelevantBody() {
    #expect(section.levels == [0.28, 3, 6])
    for (distance, expected): (Float, Float?) in [(1, 0.28), (4, 3), (7, 6), (10, nil)] {
      let body = SectionCutaway.Body(at: [-distance, 0, -distance])
      let height = SectionCutaway.desiredHeight(section: section, bodies: [body], projection: view)
      #expect(height == expected)
      if let height {
        #expect(
          !SectionCutaway.obstructs(
            minimum: section.minimum, maximum: [4, height, 4], body: body, projection: view))
      }
    }
    let hero = SectionCutaway.Body(at: [-7, 0, -7])
    let threat = SectionCutaway.Body(at: [-1, 0, -1])
    #expect(
      SectionCutaway.desiredHeight(section: section, bodies: [hero, threat], projection: view)
        == 0.28)
  }

  @Test func actualTerracedPiecesDoNotBecomeOneFictitiousTallRoof() {
    let terrace = SectionCutaway.Section(
      minimum: .zero, maximum: [4, 9, 4], levels: [0.28, 3, 6],
      occluders: [
        .init(minimum: .zero, maximum: [4, 3, 4]),
        .init(minimum: [3, 3, 0], maximum: [4, 9, 1]),
      ])
    let body = SectionCutaway.Body(at: [-4, 0, -4])
    #expect(SectionCutaway.desiredHeight(section: section, bodies: [body], projection: view) == 3)
    #expect(SectionCutaway.desiredHeight(section: terrace, bodies: [body], projection: view) == nil)
    #expect(SectionCutaway.desiredHeight(section: terrace, bodies: [], projection: view) == nil)
  }

  @Test func visibleSideContactNeverCutsAnyGroundWall() {
    let clearance = DuelArena.radius + PartyMotion.skin
    for wall in DungeonLayout.groundWalls {
      let low = SIMD3<Float>(wall.bounds.minimum.x, 0.28, wall.bounds.minimum.y)
      let high = SIMD3<Float>(wall.bounds.maximum.x, wall.height, wall.bounds.maximum.y)
      let vertical = high.z - low.z > high.x - low.x
      for fraction: Float in [0, 0.25, 0.5, 0.75, 1] {
        let body = SectionCutaway.Body(
          at: vertical
            ? [high.x + clearance, 0, low.z + (high.z - low.z) * fraction]
            : [low.x + (high.x - low.x) * fraction, 0, high.z + clearance])
        #expect(
          !SectionCutaway.obstructs(minimum: low, maximum: high, body: body, projection: view))
      }
    }
  }

  @Test func restorationWaitsForContinuousClearanceWhileLoweringIsImmediate() {
    var state = SectionCutaway()
    let near = SectionCutaway.Body(at: [-1, 0, -1])
    let distant = SectionCutaway.Body(at: [-10, 0, -10])
    state.update(section: section, bodies: [near], projection: view, deltaTime: 0)
    #expect(state.height == 0.28)
    for _ in 0..<4 {
      state.update(section: section, bodies: [distant], projection: view, deltaTime: 0.1)
      #expect(state.height == 0.28)
    }
    // A new obstruction resets the entire hold rather than letting sparse clear frames accumulate.
    state.update(section: section, bodies: [near], projection: view, deltaTime: 0.1)
    #expect(state.clearTime == 0)
    for _ in 0..<4 {
      state.update(section: section, bodies: [distant], projection: view, deltaTime: 0.1)
      #expect(state.height == 0.28)
    }
    state.update(section: section, bodies: [distant], projection: view, deltaTime: 0.1)
    #expect(state.height == nil)
    state.update(section: section, bodies: [near], projection: view, deltaTime: 1 / 60)
    #expect(state.height == 0.28)
    for _ in 0..<20 {
      state.update(section: section, bodies: [distant], projection: view, deltaTime: 0)
    }
    #expect(state.height == 0.28 && state.clearTime == 0)
    state.reset()
    #expect(state.height == nil && state.clearTime == 0)
  }

  @Test func aMoreAmbitiousRestorationNeedsItsOwnCompleteHold() {
    var state = SectionCutaway()
    let near = SectionCutaway.Body(at: [-1, 0, -1])
    let middle = SectionCutaway.Body(at: [-4, 0, -4])
    let distant = SectionCutaway.Body(at: [-10, 0, -10])
    state.update(section: section, bodies: [near], projection: view, deltaTime: 0)
    for _ in 0..<4 {
      state.update(section: section, bodies: [middle], projection: view, deltaTime: 0.1)
    }
    state.update(section: section, bodies: [distant], projection: view, deltaTime: 0.1)
    #expect(state.height == 0.28 && abs(state.clearTime - 0.1) < 0.0001)
    for _ in 0..<4 {
      state.update(section: section, bodies: [distant], projection: view, deltaTime: 0.1)
    }
    #expect(state.height == nil)
  }

  @Test func thresholdJitterCannotRaiseAndDropTheSectionEveryFewFrames() {
    var state = SectionCutaway()
    var previous: Float?
    var switches = 0
    for tick in 0..<1200 {
      let distance: Float = tick % 12 < 6 ? 8.7 : 9.5
      state.update(
        section: section, bodies: [.init(at: [-distance, 0, -distance])], projection: view,
        deltaTime: 1 / 60)
      if state.height != previous { switches += 1 }
      previous = state.height
    }
    #expect(switches <= 1, "Short clear intervals must never complete the restoration hold")
  }

  @Test func elevatedBodiesUseTheirOwnSurfaceHeightAndUnclearableBasesAreExplicit() {
    let elevated = SectionCutaway.Body(at: [-1, 6, -1])
    #expect(
      SectionCutaway.desiredHeight(section: section, bodies: [elevated], projection: view) == 6)
    let raised = SectionCutaway.Section(
      minimum: [0, 4, 0], maximum: [4, 12, 4], levels: [4.28, 7, 10])
    let lowerStreet = SectionCutaway.Body(at: [-1, 0, -1])
    let retained = SectionCutaway.desiredHeight(
      section: raised, bodies: [lowerStreet], projection: view)
    #expect(retained == 4.28)
    #expect(
      SectionCutaway.obstructs(
        minimum: raised.minimum, maximum: [4, retained!, 4], body: lowerStreet, projection: view),
      "A raised foundation still needs an authored clear route or separate terrain section")
  }

  @Test func slabTestHandlesParallelAxesBehindGeometryAndInvalidInputs() {
    let body = SectionCutaway.Body(minimum: .zero, maximum: [1, 1, 1])
    #expect(
      SectionCutaway.parallelObstructs(
        minimum: [2, 0, 0], maximum: [3, 1, 1], body: body, towardCamera: [1, 0, 0]))
    for (low, high, direction): (SIMD3<Float>, SIMD3<Float>, SIMD3<Float>) in [
      ([-3, 0, 0], [-2, 1, 1], [1, 0, 0]),
      ([2, 2, 0], [3, 3, 1], [1, 0, 0]),
      ([2, 0, 0], [3, 1, 1], .zero),
      ([2, 0, 0], [3, 1, 1], [.nan, 1, 1]),
      ([3, 0, 0], [2, 1, 1], [1, 1, 1]),
    ] {
      #expect(
        !SectionCutaway.parallelObstructs(
          minimum: low, maximum: high, body: body, towardCamera: direction))
    }
  }

  @Test func perspectiveControlRemainsConservativeAndRejectsDisjointScreenSpace() {
    let camera = CameraProjection(
      eye: [0, 5, 10], target: [0, 1, 0], fieldOfView: 44, aspect: 2)
    let body = SectionCutaway.Body(minimum: [-0.25, 0, -0.25], maximum: [0.25, 2, 0.25])
    #expect(
      SectionCutaway.obstructs(
        minimum: [-0.5, 0.5, 3], maximum: [0.5, 3, 4], body: body, projection: camera))
    #expect(
      !SectionCutaway.obstructs(
        minimum: [20, 0, 3], maximum: [21, 3, 4], body: body, projection: camera))
  }
}
