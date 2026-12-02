import SwiftUI
import UIKit

@main
struct LauderApp: App {
  @Environment(\.scenePhase) private var scenePhase
  @State private var game = Game()

  var body: some Scene {
    WindowGroup {
      Group {
        if let world = game.world {
          GameView(world: world)
        } else {
          ZStack {
            Color(red: 0.08, green: 0.10, blue: 0.12).ignoresSafeArea()
            if let failure = game.failure {
              SceneAssetFailureView(message: failure)
            } else {
              ProgressView().tint(.white)
            }
          }
        }
      }
      .task { game.prepare() }
    }
    .onChange(of: scenePhase, initial: true) { _, phase in
      // The foreground game stays awake, Pause included; normal
      // idle locking resumes on leaving it.
      UIApplication.shared.isIdleTimerDisabled = phase == .active
    }
  }
}
