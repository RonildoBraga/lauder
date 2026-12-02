import GameController
import RealityKit
import SwiftUI

@MainActor
struct GameView: View {
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.displayScale) private var displayScale
  let world: GameWorld

  var body: some View {
    ZStack {
      Color(red: 0.08, green: 0.10, blue: 0.12).ignoresSafeArea()
      RealityView { [world] content in
        content.camera = .virtual
        await world.prepareSpritePilot()
        content.add(world.root)
        world.attach(
          content.subscribe(to: SceneEvents.Update.self) { [weak world] event in
            world?.step(deltaTime: event.deltaTime)
          })
      }
      .realityViewCameraControls(.none)
      .ignoresSafeArea()
      .spriteViewport(world: world, displayScale: displayScale)

      ZStack {
        VStack(spacing: 10) {
          topBar
          Spacer(minLength: 0)
          if !world.isPaused && world.run.outcome == .fighting {
            Text(world.observation)
              .font(.caption.weight(.medium))
              .multilineTextAlignment(.center)
              .padding(.horizontal, 12)
              .padding(.vertical, 8)
              .frostedPanel()
              .frame(maxWidth: 300)
              .allowsHitTesting(false)
          }
        }
        .padding(16)

        if world.isPaused {
          Color.black.opacity(0.3).ignoresSafeArea().allowsHitTesting(false)
          pauseMenu
        } else if world.run.outcome != .fighting {
          outcomePanel
        }

        if world.controls.needsNeutralInput {
          Text("Release all controls to continue")
            .font(.caption.weight(.semibold))
            .padding(10)
            .frostedPanel()
            .frame(maxHeight: .infinity, alignment: .top)
            .padding(.top, 112)
            .allowsHitTesting(false)
        }

        if world.controls.touchControlsEnabled {
          // Never unmount on Pause: every captured finger must lift to clear the neutral gate.
          TouchControls(
            controls: world.controls, generation: world.controls.touchGeneration,
            mode: world.session.mode, isFocused: world.simulation.isFocused
          )
          .ignoresSafeArea()
        }
      }
      .opacity(spriteCapture || world.spriteFailure != nil ? 0 : 1)
      if let failure = world.spriteFailure {
        SceneAssetFailureView(message: failure)
      } else if !world.spriteUnsupported.isEmpty {
        Text("Preview pose: \(world.spriteUnsupported.joined(separator: ", "))")
          .font(.caption2).foregroundStyle(.black).padding(6).background(.orange)
          .frame(maxHeight: .infinity, alignment: .bottom).allowsHitTesting(false)
          .opacity(spriteCapture ? 0 : 1)
      }
      #if DEBUG
        if let label = world.lightingComparisonLabel {
          Text(label)
            .font(.caption.weight(.semibold))
            .padding(10)
            .frostedPanel()
            .frame(maxHeight: .infinity, alignment: .bottom)
            .padding(.bottom, 16)
            .allowsHitTesting(false)
        }
      #endif
    }
    .handlesGameControllerEvents(matching: .gamepad)
    .onChange(of: scenePhase, initial: true) { _, phase in
      world.setActive(phase == .active)
    }
    .onDisappear { world.stop() }
  }

  private var spriteCapture: Bool {
    #if DEBUG
      world.isSpriteCapture
    #else
      false
    #endif
  }

  private var topBar: some View {
    HStack(alignment: .top, spacing: 12) {
      VStack(alignment: .leading, spacing: 4) {
        if world.spriteEnabled {
          Text(
            world.sceneSpritesEnabled
              ? "Sprite characters · sprite house · 3D terrain"
              : world.houseTexturesEnabled
                ? "Hero sprites · baked workshop · 3D enemies"
                : "Hero sprites · 3D enemies and world"
          ).font(.caption2)
        }
        HStack(spacing: 10) {
          meter(
            "Health", value: world.simulation.hero.health,
            maximum: DuelSimulation.heroMaxHealth, tint: HUDStyle.threat)
          meter(
            "Stamina", value: world.simulation.hero.stamina,
            maximum: DuelSimulation.maxStamina, tint: HUDStyle.stamina)
        }
        if let enemy = world.run.visibleEnemy {
          meter(
            world.run.enemies.count > 1 ? "Enemy · \(world.run.enemies.count) alerted" : "Enemy",
            value: enemy.health,
            maximum: DuelSimulation.enemyMaxHealth, tint: HUDStyle.ink)
          Text(enemyIntent).font(.caption2.weight(.semibold)).lineLimit(1)
        }
        Text(world.run.objective)
          .font(.caption2.weight(.semibold))
          .lineLimit(1)
          .truncationMode(.tail)
      }
      .frame(width: 238, alignment: .leading)
      .padding(8)
      .frostedPanel()
      .allowsHitTesting(false)
      Spacer(minLength: 0)
      if !world.hasReceivedInput || world.controls.hasController {
        VStack(alignment: .trailing, spacing: 6) {
          if !world.hasReceivedInput {
            Text(world.controls.sourceName).font(.caption2)
            if world.controls.touchControlsEnabled {
              Text("Move with the stick · tap Run to sprint")
                .font(.caption2)
            } else {
              Text(
                "\(world.controls.sprintButtonName) Run · \(world.controls.focusButtonName) Focus\n"
                  + "\(world.controls.pauseButtonName) Pause for controls"
              )
              .font(.caption2)
              .multilineTextAlignment(.trailing)
            }
            Text(
              "Keyboard: WASD · Shift Run\nF Attack · Q Guard · Space Dodge\nTab Focus · Escape Pause"
            )
            .font(.caption2)
            .multilineTextAlignment(.trailing)
          }
          if world.controls.hasController {
            Button {
              if world.controls.touchControlsEnabled {
                world.controls.useController()
              } else {
                world.controls.useTouchControls()
              }
            } label: {
              Text(world.controls.touchControlsEnabled ? "Use controller" : "Use touch controls")
                .font(.caption2.weight(.medium))
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .frostedPanel()
            }
            .buttonStyle(.plain)
          }
        }
        .padding(8)
        .frostedPanel()
        // Source selection remains available even after dismissing the introductory legend.
        .padding(.trailing, world.controls.touchControlsEnabled ? 110 : 0)
      }
    }
  }

  private func meter(_ name: String, value: Float, maximum: Float, tint: Color) -> some View {
    HStack(spacing: 4) {
      Text(name).fixedSize()
      ProgressView(value: Double(min(1, max(0, value / maximum))))
        .tint(tint)
        .frame(minWidth: 24)
      Text("\(Int(max(0, value).rounded(.up)))")
        .monospacedDigit()
        .frame(minWidth: 20, alignment: .trailing)
    }
    .font(.caption2)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(name)
    .accessibilityValue("\(Int(max(0, value))) of \(Int(maximum))")
  }

  private var enemyIntent: String {
    guard let enemy = world.run.visibleEnemy else { return "Passage clear" }
    guard let action = enemy.action else {
      return "Watch the enemy's weapon"
    }
    let name = action.kind == .thrust ? "Thrust" : "Sweep"
    switch action.phase {
    case .windup: return "\(name) · preparing"
    case .active: return "\(name) · striking"
    case .recovery: return "Recovering · your opening"
    }
  }

  private var pauseMenu: some View {
    VStack(spacing: 10) {
      Text("Paused").font(.title3.bold())
      if world.controls.touchControlsEnabled {
        Text("Use Resume or Restart at the top right.").font(.caption)
      } else {
        ForEach(world.session.availablePauseChoices, id: \.self) { choice in
          Text(choice == .resume ? "Resume" : "Restart")
            .font(.headline)
            .frame(width: 190, height: 36)
            .background(
              world.session.pauseChoice == choice ? HUDStyle.ink.opacity(0.1) : .clear,
              in: RoundedRectangle(cornerRadius: 8))
        }
        Label("Confirm · Up/Down chooses", systemImage: world.controls.actionSymbol ?? "a.circle")
          .font(.caption)
      }
      Text(world.run.objective)
        .font(.caption.weight(.semibold))
        .multilineTextAlignment(.center)
      Text("Release Guard to turn freely and regain stamina.")
        .font(.caption2)
      Text(
        "\(world.controls.attackButtonName) Attack · \(world.controls.guardButtonName) Guard\n"
          + "\(world.controls.dodgeButtonName) Dodge · \(world.controls.focusButtonName) Focus\n"
          + "\(world.controls.sprintButtonName) Run · running uses stamina\n"
          + "Keyboard: WASD · Shift Run · F Attack · Q Guard · Space Dodge · Tab Focus"
      )
      .font(.caption2)
      .multilineTextAlignment(.center)
      Text("Lauder \(AppVersion.current)")
        .font(.caption2)
        .foregroundStyle(.secondary)
      Text(
        world.visualStyle == .held
          ? "Motion preview: stepped travel, smooth actions"
          : (world.visualStyle == .continuous
            ? "Motion preview: continuous" : "Motion preview: eight headings")
      )
      .font(.caption2)
      .foregroundStyle(.secondary)
    }
    .padding(18)
    .frostedPanel(cornerRadius: 14)
    .allowsHitTesting(false)
  }

  private var outcomePanel: some View {
    VStack(spacing: 12) {
      Text(world.run.outcome == .won ? "Mission complete" : "Try another approach")
        .font(.title3.bold())
      Text(
        world.run.outcome == .won
          ? "Supplies delivered. Start again to try a different approach."
          : "Return to the checkpoint. An opened shortcut stays open."
      )
      .font(.caption)
      Button {
        if world.run.outcome == .won { world.restart() } else { world.retry() }
      } label: {
        Text(world.run.outcome == .won ? "Run again" : "Return to checkpoint")
          .foregroundStyle(HUDStyle.prominentText)
      }
      .font(.headline)
      .buttonStyle(.borderedProminent)
      .tint(HUDStyle.ink)
      .frame(minHeight: 44)
      if !world.controls.touchControlsEnabled {
        Label("Retry", systemImage: world.controls.actionSymbol ?? "a.circle")
          .font(.caption)
      }
    }
    .padding(20)
    .frostedPanel(cornerRadius: 14)
  }
}

/// Shared guidance for definition failures before construction and image failures afterward.
struct SceneAssetFailureView: View {
  let message: String
  var body: some View {
    Text(message).foregroundStyle(.white).padding()
      .background(.red).allowsHitTesting(false)
  }
}

extension View {
  @ViewBuilder fileprivate func spriteViewport(world: GameWorld, displayScale: CGFloat) -> some View
  {
    #if DEBUG
      self.overlay {
        // RealityView draws beyond its safe-area layout when it ignoresSafeArea. Measure
        // a reader that independently occupies that same drawing area, not the layout box.
        GeometryReader { proxy in
          Color.clear.onChange(of: proxy.frame(in: .global), initial: true) { _, rect in
            world.setSpriteViewport(rect: rect, displayScale: displayScale)
          }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
      }
    #else
      self
    #endif
  }
}
