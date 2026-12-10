#include <raylib.h>

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <filesystem>
#include <iostream>
#include <numeric>
#include <stdexcept>
#include <string>
#include <vector>

#include "renderer.hpp"
#include "scene.hpp"
#include "simulation.hpp"

namespace {
using namespace lauder;
float distance(Vec2 a, Vec2 b) { return std::hypot(a.x - b.x, a.z - b.z); }
Vec2 direction(Vec2 a, Vec2 b) {
  float length = distance(a, b);
  return length > .001f ? Vec2{(b.x - a.x) / length, (b.z - a.z) / length} : Vec2{};
}
bool padPressed(int button) { return IsGamepadAvailable(0) && IsGamepadButtonPressed(0, button); }
void capture(const std::filesystem::path& path) {
  if (!path.parent_path().empty()) std::filesystem::create_directories(path.parent_path());
  Image image = LoadImageFromScreen();
  bool saved = ExportImage(image, path.c_str());
  UnloadImage(image);
  if (!saved) throw std::runtime_error("Cannot save rendered capture: " + path.string());
}
bool padDown(int button) { return IsGamepadAvailable(0) && IsGamepadButtonDown(0, button); }
float axis(int axis) {
  float value = IsGamepadAvailable(0) ? GetGamepadAxisMovement(0, axis) : 0;
  return std::abs(value) < .18f ? 0 : value;
}
Sound tone(float frequency, float seconds) {
  constexpr int rate = 22050;
  std::vector<std::int16_t> samples(int(rate * seconds));
  for (std::size_t i = 0; i < samples.size(); ++i) {
    float envelope = 1.0f - float(i) / samples.size();
    samples[i] = std::int16_t(std::sin(2 * PI * frequency * i / rate) * envelope * envelope * 6500);
  }
  Wave wave{static_cast<unsigned>(samples.size()), rate, 16, 1, samples.data()};
  return LoadSoundFromWave(wave);
}
struct Options {
  std::filesystem::path assets;
  std::filesystem::path capture;
  bool smoke = false;
  bool replay = false;
  bool inputCheck = false;
  bool debug = false;
  std::string lighting;
  int benchmark = 0;
};
Options options(int argc, char** argv) {
  Options result;
  for (int i = 1; i < argc; ++i) {
    std::string arg = argv[i];
    if (arg == "--assets" && i + 1 < argc)
      result.assets = argv[++i];
    else if (arg == "--capture" && i + 1 < argc)
      result.capture = argv[++i];
    else if (arg == "--lighting" && i + 1 < argc)
      result.lighting = argv[++i];
    else if (arg == "--benchmark" && i + 1 < argc) {
      std::string count = argv[++i];
      std::size_t used = 0;
      result.benchmark = std::stoi(count, &used);
      if (used != count.size() || result.benchmark < 120 || result.benchmark > 36000)
        throw std::runtime_error("Benchmark frame count must be 120..36000");
    } else if (arg == "--smoke")
      result.smoke = true;
    else if (arg == "--replay")
      result.replay = true;
    else if (arg == "--input-check")
      result.inputCheck = true;
    else if (arg == "--debug")
      result.debug = true;
    else if (arg == "--help") {
      std::cout << "Lauder [--assets DIRECTORY] [--smoke|--replay|--input-check|--benchmark "
                   "FRAMES] [--capture PNG] "
                   "[--debug] [--lighting PRESET]\n"
                   "WASD/arrows move; F attack; Q guard; Space dodge; Esc pause; R retry; F1 "
                   "geometry; M mute.\n";
      std::exit(0);
    } else
      throw std::runtime_error("Unknown or incomplete argument: " + arg);
  }
  if (int(result.smoke) + int(result.replay) + int(result.inputCheck) + int(result.benchmark > 0) >
      1)
    throw std::runtime_error("Choose one automated check");
  if (result.assets.empty()) {
    auto executable = std::filesystem::canonical("/proc/self/exe");
    auto installed = executable.parent_path() / "../share/lauder/prototype";
    result.assets = std::filesystem::exists(installed / "level.json")
                        ? installed
                        : executable.parent_path() / "../assets/prototype";
  }
  return result;
}
Input replayInput(const Simulation& simulation) {
  Input input;
  const auto& hero = simulation.hero();
  const auto& enemy = simulation.enemy();
  // Wait in the yard so pursuit must actually cross the doorway. Then fight
  // through ordinary commands and navigate to the package and return marker.
  if (enemy.health > 0) {
    if (distance(hero.position, enemy.position) < 1.27f) {
      input.movement = direction(hero.position, enemy.position);
      input.attackPressed = hero.action == Action::Idle;
    }
  } else {
    auto target = simulation.carryingPackage() ? simulation.scene().exitPosition
                                               : simulation.scene().packagePosition;
    auto path = findPath(simulation.scene(), hero.position, target);
    if (!path.empty()) input.movement = direction(hero.position, path.front());
  }
  return input;
}
void inputCheckEvents(int frame) {
  // raylib 5.5 automation event IDs. Feed its real keyboard state, then exercise
  // exactly the normal input polling, pause and release-gate path below.
  auto key = [](int code, bool down) { PlayAutomationEvent({0, down ? 2u : 1u, {code, 0, 0, 0}}); };
  if (frame == 3) key(KEY_W, true);
  if (frame == 33) key(KEY_W, false);
  if (frame == 35 || frame == 45 || frame == 70 || frame == 75) key(KEY_ESCAPE, true);
  if (frame == 36 || frame == 46 || frame == 71 || frame == 76) key(KEY_ESCAPE, false);
  if (frame == 40 || frame == 53) key(KEY_F, true);
  if (frame == 50 || frame == 54) key(KEY_F, false);
  if (frame == 60) key(KEY_R, true);
  if (frame == 61) key(KEY_R, false);
  if (frame == 73) {
    key(KEY_A, true);
    key(KEY_D, true);
  }
  if (frame == 78) key(KEY_D, false);
  if (frame == 85 || frame == 92) key(KEY_A, false);
  if (frame == 88) key(KEY_A, true);
}
}  // namespace

int main(int argc, char** argv) {
  try {
    Options config = options(argc, argv);
    Package package = loadPackage(config.assets);
    Simulation simulation(package.scene);
    bool automated = config.smoke || config.replay || config.inputCheck || config.benchmark > 0;
    SetTraceLogLevel(LOG_WARNING);
    SetConfigFlags(FLAG_WINDOW_RESIZABLE | FLAG_MSAA_4X_HINT |
                   (automated && !config.benchmark ? FLAG_WINDOW_HIDDEN : 0));
    InitWindow(1280, 800, "Lauder | The Doorway");
    if (!IsWindowReady()) throw std::runtime_error("OpenGL window creation failed");
    SetWindowMinSize(960, 640);
    SetExitKey(KEY_NULL);
    SetTargetFPS(automated ? 0 : 60);
    bool audio = false;
    Sound hit{}, warning{}, pickup{};
    if (!automated) {
      InitAudioDevice();
      audio = IsAudioDeviceReady();
      if (audio) {
        hit = tone(140, .12f);
        warning = tone(520, .11f);
        pickup = tone(780, .2f);
      }
    }
    int result = 0;
    {
      auto loadingStart = std::chrono::steady_clock::now();
      Renderer renderer(package, config.lighting);
      double loadSeconds =
          std::chrono::duration<double>(std::chrono::steady_clock::now() - loadingStart).count();
      std::vector<double> frameTimes, gpuTimes;
      frameTimes.reserve(config.benchmark);
      gpuTimes.reserve(config.benchmark);
      bool debug = config.debug, muted = false, releaseGate = true;
      bool hadPad = IsGamepadAvailable(0), enemyCrossed = false, capturedPackage = false;
      bool capturedDoorway = false;
      int frames = 0;
      float pausedTime = 0;
      while (!WindowShouldClose()) {
        auto frameStart = std::chrono::steady_clock::now();
        if (config.inputCheck) inputCheckEvents(frames);
        bool hasPad = IsGamepadAvailable(0);
        if (hasPad != hadPad) {
          releaseGate = true;
          hadPad = hasPad;
        }
        if (!automated && !IsWindowFocused() && !simulation.paused()) {
          simulation.setPaused(true);
          releaseGate = true;
        }
        if (IsKeyPressed(KEY_F1)) debug = !debug;
        if (IsKeyPressed(KEY_M)) muted = !muted;
        if (IsKeyPressed(KEY_ESCAPE) || padPressed(GAMEPAD_BUTTON_MIDDLE_RIGHT)) {
          simulation.setPaused(!simulation.paused());
          releaseGate = true;
        }
        if (IsKeyPressed(KEY_R) ||
            ((simulation.paused() || simulation.outcome() != Outcome::Playing) &&
             padPressed(GAMEPAD_BUTTON_RIGHT_FACE_DOWN))) {
          simulation.retry();
          releaseGate = true;
        }
        if ((simulation.paused() || simulation.outcome() != Outcome::Playing) &&
            IsKeyPressed(KEY_X))
          break;
        float right = float(IsKeyDown(KEY_D) || IsKeyDown(KEY_RIGHT)) -
                      float(IsKeyDown(KEY_A) || IsKeyDown(KEY_LEFT)) + axis(GAMEPAD_AXIS_LEFT_X);
        float forward = float(IsKeyDown(KEY_W) || IsKeyDown(KEY_UP)) -
                        float(IsKeyDown(KEY_S) || IsKeyDown(KEY_DOWN)) - axis(GAMEPAD_AXIS_LEFT_Y);
        bool movementHeld = IsKeyDown(KEY_W) || IsKeyDown(KEY_A) || IsKeyDown(KEY_S) ||
                            IsKeyDown(KEY_D) || IsKeyDown(KEY_UP) || IsKeyDown(KEY_LEFT) ||
                            IsKeyDown(KEY_DOWN) || IsKeyDown(KEY_RIGHT) ||
                            axis(GAMEPAD_AXIS_LEFT_X) != 0 || axis(GAMEPAD_AXIS_LEFT_Y) != 0;
        bool held = movementHeld || IsKeyDown(KEY_F) || IsKeyDown(KEY_Q) || IsKeyDown(KEY_SPACE) ||
                    padDown(GAMEPAD_BUTTON_LEFT_TRIGGER_1) ||
                    padDown(GAMEPAD_BUTTON_RIGHT_TRIGGER_1) ||
                    padDown(GAMEPAD_BUTTON_RIGHT_FACE_RIGHT);
        if (!held) releaseGate = false;
        Input input;
        if (!releaseGate) {
          input.movement = renderer.movement(right, forward);
          input.attackPressed = IsKeyPressed(KEY_F) || padPressed(GAMEPAD_BUTTON_RIGHT_TRIGGER_1);
          input.guardHeld = IsKeyDown(KEY_Q) || padDown(GAMEPAD_BUTTON_LEFT_TRIGGER_1);
          input.dodgePressed =
              IsKeyPressed(KEY_SPACE) || padPressed(GAMEPAD_BUTTON_RIGHT_FACE_RIGHT);
        }
        if (config.replay) input = replayInput(simulation);
        float beforeHealth = simulation.hero().health + simulation.enemy().health;
        bool beforePackage = simulation.carryingPackage();
        auto beforeAction = simulation.enemy().action;
        if (!config.smoke && !config.benchmark)
          simulation.update(input, automated ? 1.0f / 60 : GetFrameTime());
        if (config.inputCheck) {
          auto require = [](bool condition, const char* reason) {
            if (!condition) throw std::runtime_error(std::string("Input check failed: ") + reason);
          };
          if (frames == 34)
            require(distance(simulation.hero().position, package.scene.heroSpawn) > 1.0f,
                    "keyboard movement did not arrive");
          if (frames == 35) {
            require(simulation.paused(), "Escape did not pause");
            pausedTime = simulation.elapsed();
          }
          if (frames == 44)
            require(simulation.elapsed() == pausedTime, "Pause advanced simulation");
          if (frames == 46)
            require(!simulation.paused() && simulation.hero().action == Action::Idle,
                    "held attack replayed on resume");
          if (frames == 53)
            require(simulation.hero().action == Action::AttackWindup, "fresh attack missing");
          if (frames == 61)
            require(distance(simulation.hero().position, package.scene.heroSpawn) < .001f &&
                        simulation.hero().health == 100 && !simulation.carryingPackage(),
                    "Retry did not reset");
          if (frames == 80)
            require(distance(simulation.hero().position, package.scene.heroSpawn) < .001f,
                    "opposing held keys cleared the neutral gate");
          if (frames == 91)
            require(distance(simulation.hero().position, package.scene.heroSpawn) > .1f,
                    "fresh movement after neutral release missing");
        }
        if (audio && !muted) {
          if (simulation.hero().health + simulation.enemy().health < beforeHealth) PlaySound(hit);
          if (simulation.enemy().action == Action::AttackWindup &&
              beforeAction != Action::AttackWindup)
            PlaySound(warning);
          if (!beforePackage && simulation.carryingPackage()) PlaySound(pickup);
        }
        double gpuTime = renderer.draw(simulation, debug, muted, config.benchmark > 0);
        if (config.benchmark && frames >= 60) {
          gpuTimes.push_back(gpuTime);
          frameTimes.push_back(std::chrono::duration<double, std::milli>(
                                   std::chrono::steady_clock::now() - frameStart)
                                   .count());
        }
        ++frames;
        if (config.replay && !config.capture.empty() && !capturedDoorway &&
            simulation.enemy().position.z > 3.4f) {
          capture(config.capture.parent_path() / "doorway.png");
          capturedDoorway = true;
        }
        enemyCrossed |= simulation.enemy().position.z > 3.9f;
        if (!config.capture.empty() && config.replay && !capturedPackage &&
            simulation.carryingPackage()) {
          if (!config.capture.parent_path().empty())
            std::filesystem::create_directories(config.capture.parent_path());
          auto path = config.capture.parent_path() / "package.png";
          capture(path);
          capturedPackage = true;
        }
        bool finished =
            config.benchmark ? frames >= config.benchmark + 60
            : config.smoke   ? frames >= 3
            : config.inputCheck
                ? frames >= 95
                : config.replay && (simulation.outcome() != Outcome::Playing || frames >= 3600);
        if (finished) {
          if (!config.capture.empty()) {
            if (!config.capture.parent_path().empty())
              std::filesystem::create_directories(config.capture.parent_path());
            capture(config.capture);
          }
          if (config.benchmark) {
            std::sort(frameTimes.begin(), frameTimes.end());
            std::sort(gpuTimes.begin(), gpuTimes.end());
            double gpuMean =
                std::accumulate(gpuTimes.begin(), gpuTimes.end(), 0.0) / gpuTimes.size();
            double mean =
                std::accumulate(frameTimes.begin(), frameTimes.end(), 0.0) / frameTimes.size();
            std::cout << "Benchmark static startup: frames=" << frameTimes.size()
                      << " warmup=60 resolution=" << GetRenderWidth() << 'x' << GetRenderHeight()
                      << " mean_ms=" << mean << " p50_ms=" << frameTimes[frameTimes.size() / 2]
                      << " p95_ms=" << frameTimes[frameTimes.size() * 95 / 100]
                      << " fps=" << 1000 / mean << " renderer_load_s=" << loadSeconds
                      << " loaded_triangles=" << renderer.triangleCount()
                      << " estimated_texture_bytes=" << renderer.textureBytes() << " lighting="
                      << (config.lighting.empty() ? package.defaultLighting : config.lighting)
                      << " visible=true gpu_mean_ms=" << gpuMean
                      << " gpu_p50_ms=" << gpuTimes[gpuTimes.size() / 2]
                      << " gpu_p95_ms=" << gpuTimes[gpuTimes.size() * 95 / 100]
                      << " gpu_renderer=\"" << renderer.gpuDescription() << "\""
                      << " timing=CPU_wall_including_present_and_GPU_wait "
                         "GPU_timing=GL_TIME_ELAPSED_shadow_scene_HUD\n";
          } else if (config.replay) {
            bool passed = simulation.outcome() == Outcome::Won && enemyCrossed &&
                          simulation.enemy().health <= 0;
            std::cout << "Replay " << (passed ? "PASS" : "FAIL") << ": frames=" << frames
                      << " doorway_pursuit=" << enemyCrossed
                      << " package=" << simulation.carryingPackage()
                      << " hero_health=" << simulation.hero().health
                      << " enemy_health=" << simulation.enemy().health << '\n';
            result = passed ? 0 : 1;
          } else if (config.inputCheck)
            std::cout << "Keyboard input PASS: move, pause, held-input gate, fresh attack, retry\n";
          else
            std::cout << "Rendered startup PASS: " << package.visuals.size() << " visual owners\n";
          break;
        }
      }
    }
    if (audio) {
      UnloadSound(hit);
      UnloadSound(warning);
      UnloadSound(pickup);
      CloseAudioDevice();
    }
    CloseWindow();
    return result;
  } catch (const std::exception& exception) {
    std::cerr << "Lauder: " << exception.what() << '\n';
    return 1;
  }
}
