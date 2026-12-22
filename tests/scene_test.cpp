#include "scene.hpp"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdlib>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <iterator>
#include <regex>
#include <stdexcept>
#include <string>

#include "mesh_data.hpp"

namespace {
using namespace lauder;
namespace fs = std::filesystem;

void expect(bool condition, const std::string& message) {
  if (!condition) throw std::runtime_error(message);
}
float distance(Vec2 a, Vec2 b) { return std::hypot(a.x - b.x, a.z - b.z); }
Vec2 direction(Vec2 from, Vec2 to) {
  const float span = distance(from, to);
  return span > 0.001f ? Vec2{(to.x - from.x) / span, (to.z - from.z) / span} : Vec2{};
}

void authoredGeometry(const Package& package) {
  const auto& scene = package.scene;
  expect(circleClear(scene, {0, 3.5f}),
         "actual doorway must admit the complete actor body under its lintel");
  expect(!circleClear(scene, {0.9f, 3.5f}),
         "door jamb must reject a body whose center fits but radius does not");
  expect(!circleClear(scene, {2, 3.5f}), "actual front wall must obstruct the body");
  const Vec2 passed = moveCircle(scene, {0, 5.5f}, {0, -3});
  expect(passed.z < 2.6f, "exported doorway must permit actual movement into the room");
  const Vec2 blocked = moveCircle(scene, {2, 5.5f}, {0, -3});
  expect(blocked.z > 3.9f, "the adjacent wall must stop the same movement");

  const auto path = findPath(scene, scene.enemySpawn, scene.heroSpawn);
  expect(!path.empty(), "authored enemy must have a path from the room into the yard");
  Vec2 position = scene.enemySpawn;
  bool doorway = false;
  for (Vec2 target : path) {
    for (int step = 0; step < 1000 && distance(position, target) > 0.005f; ++step) {
      const Vec2 heading = direction(position, target);
      const float span = std::min(0.03f, distance(position, target));
      const Vec2 next = moveCircle(scene, position, {heading.x * span, heading.z * span});
      expect(distance(next, position) > 0.001f,
             "navigation path must remain executable by collision movement");
      expect(circleClear(scene, next), "every path sample must preserve body clearance");
      if (next.z >= 3.3f && next.z <= 3.8f) {
        expect(std::abs(next.x) <= 0.78f,
               "enemy route must pass through the opening, never a jamb or wall");
        doorway = true;
      }
      position = next;
    }
    expect(distance(position, target) <= 0.005f, "authored waypoint must be reached");
  }
  expect(doorway && distance(position, scene.heroSpawn) < 0.01f,
         "exported route must cross the doorway and reach the yard");
}

Input replayInput(const Simulation& simulation) {
  Input input;
  const auto& hero = simulation.hero();
  const auto& enemy = simulation.enemy();
  if (enemy.health > 0) {
    if (distance(hero.position, enemy.position) < 1.27f) {
      input.movement = direction(hero.position, enemy.position);
      input.attackPressed = hero.action == Action::Idle;
    }
  } else {
    const Vec2 target = simulation.carryingPackage() ? simulation.scene().exitPosition
                                                     : simulation.scene().packagePosition;
    const auto path = findPath(simulation.scene(), hero.position, target);
    if (!path.empty()) input.movement = direction(hero.position, path.front());
  }
  return input;
}

void completeMission(const Package& package) {
  Simulation simulation(package.scene);
  bool crossedDoor = false;
  bool recoveredInside = false;
  int frames = 0;
  while (frames < 3600 && simulation.outcome() == Outcome::Playing) {
    simulation.update(replayInput(simulation), 1.0f / 60);
    crossedDoor |= simulation.enemy().position.z > 3.9f;
    if (simulation.carryingPackage()) {
      const auto hero = simulation.hero().position;
      recoveredInside |= hero.x > package.roomBounds.min.x && hero.x < package.roomBounds.max.x &&
                         hero.z > package.roomBounds.min.z && hero.z < package.roomBounds.max.z;
    }
    expect(circleClear(package.scene, simulation.hero().position),
           "hero cannot penetrate authored scenery");
    expect(circleClear(package.scene, simulation.enemy().position),
           "pursuer cannot penetrate authored scenery");
    ++frames;
  }
  expect(crossedDoor, "ordinary enemy pursuit must cross into the yard before the fight");
  expect(simulation.enemy().health == 0 && simulation.hero().health > 0,
         "ordinary attack commands must produce a survivable completed fight");
  expect(recoveredInside && simulation.carryingPackage() && simulation.outcome() == Outcome::Won,
         "ordinary movement must recover the package inside and return for a real mission win");
  std::cout << "Exported mission: " << frames
            << " frames, doorway pursuit, enemy defeated, package returned, health "
            << simulation.hero().health << '\n';
}

struct ScratchPackage {
  fs::path root;
  explicit ScratchPackage(const fs::path& source) {
    const auto nonce = std::chrono::steady_clock::now().time_since_epoch().count();
    for (int attempt = 0; attempt < 100; ++attempt) {
      auto candidate = fs::temp_directory_path() / ("lauder-scene-test-" + std::to_string(nonce) +
                                                    "-" + std::to_string(attempt));
      if (fs::create_directory(candidate)) {
        root = std::move(candidate);
        break;
      }
    }
    if (root.empty()) throw std::runtime_error("Cannot create a private scene-test directory");
    try {
      for (const auto& entry : fs::recursive_directory_iterator(source)) {
        const auto relative = entry.path().lexically_relative(source);
        const auto destination = root / relative;
        if (entry.is_directory())
          fs::create_directories(destination);
        else if (relative == "level.json")
          fs::copy_file(entry.path(), destination);
        else if (entry.is_regular_file())
          fs::create_symlink(entry.path(), destination);
      }
    } catch (...) {
      fs::remove_all(root);
      throw;
    }
  }
  ~ScratchPackage() {
    // remove_all removes these individual symlinks, never their source targets.
    std::error_code error;
    fs::remove_all(root, error);
  }
};

std::string read(const fs::path& path) {
  std::ifstream stream(path);
  return {std::istreambuf_iterator<char>(stream), std::istreambuf_iterator<char>()};
}
void write(const fs::path& path, const std::string& contents) {
  std::ofstream stream(path, std::ios::trunc);
  stream << contents;
  if (!stream) throw std::runtime_error("Cannot write temporary manifest fixture");
}
void rejects(const fs::path& root, const std::string& reason) {
  try {
    (void)loadPackage(root);
  } catch (const std::exception&) {
    return;
  }
  throw std::runtime_error("Loader accepted " + reason);
}

void invalidPackages(const fs::path& source, const Package& package) {
  const std::string original = read(source / "level.json");
  ScratchPackage scratch(source);
  const auto isolated = loadPackage(scratch.root);
  expect(isolated.heroFrames.size() == 9 && isolated.enemyFrames.size() == 9 &&
             original.find("\"texture\"") == std::string::npos &&
             original.find("\"heading\"") == std::string::npos,
         "a playable full-3D package needs nine local poses and no sprites or capture headings");
  const auto missing = package.heroFrames.front().mesh.lexically_relative(source);
  expect(fs::is_symlink(scratch.root / missing),
         "missing-mesh fixture must only remove its own symlink");
  fs::remove(scratch.root / missing);
  rejects(scratch.root, "a missing actor pose mesh");
  fs::create_symlink(source / missing, scratch.root / missing);

  write(scratch.root / "level.json", "{ broken JSON");
  rejects(scratch.root, "a corrupt JSON manifest");

  const std::regex sample("\"sample\"\\s*:\\s*1([,\\s])");
  const auto sparse = std::regex_replace(original, sample, "\"sample\": 99$1",
                                         std::regex_constants::format_first_only);
  expect(sparse != original, "sparse-frame fixture must mutate an actual nonzero animation sample");
  write(scratch.root / "level.json", sparse);
  rejects(scratch.root, "sparse animation samples that would hide the actor during playback");

  const auto duplicate = std::regex_replace(original, sample, "\"sample\": 0$1",
                                            std::regex_constants::format_first_only);
  write(scratch.root / "level.json", duplicate);
  rejects(scratch.root, "duplicate actor clip/sample pairs");

  auto missingPose = original;
  const auto clip = missingPose.find("\"clip\"");
  expect(clip != std::string::npos, "missing-pose fixture must find an authored pose");
  const auto start = missingPose.rfind('{', clip);
  const auto end = missingPose.find('}', clip);
  const auto comma = missingPose.find_first_not_of(" \n\r\t", end + 1);
  expect(start != std::string::npos && end != std::string::npos && comma != std::string::npos &&
             missingPose[comma] == ',',
         "missing-pose fixture must remove one complete frame object");
  missingPose.erase(start, comma - start + 1);
  write(scratch.root / "level.json", missingPose);
  rejects(scratch.root, "incomplete actor pose coverage");

  const std::regex version("\"version\"\\s*:\\s*2([,\\s])");
  const auto oldVersion = std::regex_replace(original, version, "\"version\": 1$1",
                                             std::regex_constants::format_first_only);
  expect(oldVersion != original, "version fixture must find the actual schema version");
  write(scratch.root / "level.json", oldVersion);
  rejects(scratch.root, "a retired sprite package version");

  auto capturedPose = original;
  capturedPose.insert(capturedPose.find("\"clip\""), "\"heading\":0,");
  write(scratch.root / "level.json", capturedPose);
  rejects(scratch.root, "sprite heading metadata relabelled as a full-3D pose");

  write(scratch.root / "level.json", original);
  const auto mesh = package.visuals.front().mesh.lexically_relative(source);
  const auto meshPath = scratch.root / mesh;
  const auto originalMesh = read(source / mesh);
  expect(fs::is_symlink(meshPath), "corrupt-mesh fixture must only replace its own symlink");
  fs::remove(meshPath);
  const std::string vertices = "v 0 0 0 1 0 0\nv 1 0 0 0.25 0.5 1\nv 0 0 1 0 1 0\n";
  const std::string normal = "vn 0 1 0\n";
  const std::string face = "f 1//1 2//1 3//1\n";
  write(meshPath, vertices + normal + face);
  const auto validTriangle = readMesh(meshPath);
  expect(validTriangle.vertices.size() == 3 && validTriangle.vertices[1].position.x == 1 &&
             validTriangle.vertices[1].color.x == 0.25f &&
             validTriangle.vertices[1].color.y == 0.5f && validTriangle.vertices[1].color.z == 1 &&
             validTriangle.vertices[0].normal.y == 1,
         "bounded mesh reader must preserve positions, linear colours and normal references");
  expect(loadPackage(scratch.root).heroFrames.size() == 9,
         "coloured meshes without UVs or image assets must form a playable package");
  for (const auto& corrupt : {
           vertices + "f 1//1 2//1 3//1\n",
           vertices + normal + "f 1/1/1 2/2/1 3/3/1\n",
           vertices + normal + "f 1//1 2//1 999999//1\n",
           vertices + normal + "f 1//1 2//1 3//1 1//1\n",
           vertices + "vn 0 0.5 0\n" + face,
           vertices + "vn 0 nan 0\n" + face,
           std::string("v nan 0 0 1 1 1\n") + vertices + normal + face,
           std::string("v 0 0 0\n") + vertices + normal + face,
           std::string("v 0 0 0 1.01 0 0\n") + vertices + normal + face,
           std::string("v 0 0 0 0 -0.01 0\n") + vertices + normal + face,
           std::string("v 0 0 0 0 0 nan\n") + vertices + normal + face,
           vertices + normal + face + "vt 0 0\n",
           vertices + normal + face + "mtllib arbitrary.mtl\n",
       }) {
    write(meshPath, corrupt);
    rejects(scratch.root, "malformed mesh geometry or material colours before graphics startup");
  }
  write(meshPath, "# oversized mesh fixture\n");
  fs::resize_file(meshPath, 8 * 1024 * 1024 + 1);
  rejects(scratch.root, "a mesh larger than the explicit 8 MiB limit");
  fs::remove(meshPath);
  fs::create_symlink(source / mesh, meshPath);
  expect(loadPackage(source).heroFrames.size() == package.heroFrames.size() &&
             read(source / "level.json") == original && read(source / mesh) == originalMesh,
         "negative fixtures must leave the actual exported package untouched");
}
}  // namespace

int main(int argc, char** argv) {
  try {
    if (argc != 2) throw std::runtime_error("Usage: scene_test ASSET_DIRECTORY");
    const fs::path source = fs::canonical(argv[1]);
    const Package package = loadPackage(source);
    authoredGeometry(package);
    completeMission(package);
    invalidPackages(source, package);
    std::cout
        << "Exported scene: geometry, ordinary-input mission and invalid-package tests passed\n";
    return EXIT_SUCCESS;
  } catch (const std::exception& error) {
    std::cerr << "Exported scene test failed: " << error.what() << '\n';
    return EXIT_FAILURE;
  }
}
