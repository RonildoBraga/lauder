import Foundation
import Testing

@testable import Lauder

struct MannequinStyleTests {
  @Test func drawnFacingUsesEightWorldHeadingsAndWrapsWithoutChangingControlYaw() {
    let sector: Float = .pi / 4
    for index in -16...16 {
      let centre = Float(index) * sector
      for offset: Float in [-0.49, 0, 0.49] {
        let yaw = centre + offset * sector
        #expect(MannequinStyle.continuous.drawnYaw(for: yaw) == yaw)
        #expect(MannequinStyle.held.drawnYaw(for: yaw) == yaw)
        #expect(angleGap(MannequinStyle.stepped.drawnYaw(for: yaw), centre) < 0.00001)
      }
      let boundary = centre + sector / 2
      #expect(
        angleGap(MannequinStyle.stepped.drawnYaw(for: boundary - 0.0001), centre) < 0.00001)
      #expect(
        angleGap(MannequinStyle.stepped.drawnYaw(for: boundary + 0.0001), centre + sector)
          < 0.00001)
    }
    #expect(angleGap(MannequinStyle.stepped.drawnYaw(for: -.pi), .pi) < 0.00001)
    #expect(MannequinStyle.poseInterval == Float(1) / 12)
  }

  private func angleGap(_ a: Float, _ b: Float) -> Float { abs(atan2(sin(a - b), cos(a - b))) }
}
