#include "scene.hpp"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdlib>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <iterator>
#include <nlohmann/json.hpp>
#include <stdexcept>
#include <string>

#include "camera.hpp"
#include "mesh_data.hpp"

namespace {
using namespace lauder;
using Json = nlohmann::json;
namespace fs = std::filesystem;

void expect(bool condition, const std::string& message) {
  if (!condition) throw std::runtime_error(message);
}
float distance(Vec2 a, Vec2 b) { return std::hypot(a.x - b.x, a.z - b.z); }
Vec2 direction(Vec2 from, Vec2 to) {
  const float span = distance(from, to);
  return span > 0.001f ? Vec2{(to.x - from.x) / span, (to.z - from.z) / span} : Vec2{};
}

void cameraFraming(const Package& package) {
  const auto& scene = package.scene;
  auto opening = gateView(package, scene.heroSpawn, 1280, 720).camera;
  expect(opening.projection == CAMERA_PERSPECTIVE && std::abs(opening.fovy - 43) < .01f &&
             std::abs(package.aspect - 16.f / 9.f) < .001f &&
             std::abs(opening.position.x - 1.8f) < .01f &&
             std::abs(opening.position.y - 13.5f) < .01f &&
             std::abs(opening.position.z - 31.5f) < .01f &&
             std::abs(opening.target.x - 4.55f) < .01f &&
             std::abs(opening.target.y - 4.9f) < .01f && std::abs(opening.target.z) < .01f,
         "the opening perspective must match the Blender camera and lens");

  Vec2 forward = cameraMovement(package, 0, 1);
  Vec2 right = cameraMovement(package, 1, 0);
  expect(std::abs(std::hypot(forward.x, forward.z) - 1) < .0001f &&
             std::abs(std::hypot(right.x, right.z) - 1) < .0001f &&
             std::abs(forward.x * right.x + forward.z * right.z) < .0001f && forward.z < 0 &&
             right.x > 0,
         "controls must use the level camera heading");

  // raylib's projection helper uses only CPU math. Check both objectives and
  // the full character on the route, including the edges of the pass.
  for (auto [width, height] : {std::pair{1280, 720}, {960, 720}, {960, 1280}, {1920, 800}}) {
    for (int row = 0; row < scene.terrain.rows; row += 5)
      for (int col = 0; col < scene.terrain.columns; col += 5) {
        Vec2 hero{scene.terrain.origin.x + col * scene.terrain.step,
                  scene.terrain.origin.z + row * scene.terrain.step};
        if (!circleClear(scene, hero)) continue;
        const auto view = gateView(package, hero, width, height);
        const auto& cam = view.camera;
        expect(view.width <= width && view.height <= height && view.width <= view.height * 2 &&
                   view.width * 3 >= view.height * 4,
               "scene viewport must fit the window and stay within the authored cliff");

        float dx = cam.target.x - cam.position.x, dz = cam.target.z - cam.position.z;
        expect(std::abs(dx * forward.z - dz * forward.x) < .001f &&
                   dx * forward.x + dz * forward.z > 0,
               "tracking must keep its horizontal heading");
        auto visible = [&](Vec2 p, float lift) {
          auto pixel =
              GetWorldToScreenEx({p.x, groundHeight(scene, p) + lift, p.z}, cam, width, height);
          return std::abs(pixel.x - width / 2.f) < view.width * .49f &&
                 std::abs(pixel.y - height / 2.f) < view.height * .49f;
        };
        expect(visible(hero, 0) && visible(hero, 2) && visible(scene.packagePosition, 0) &&
                   visible(scene.exitPosition, 0),
               "the traveller and objectives must stay framed");
      }
  }
  auto vault = gateView(package, scene.packagePosition, 1280, 720).camera;
  expect(vault.position.z < opening.position.z && vault.target.y < opening.target.y &&
             vault.fovy == opening.fovy,
         "the approach should move closer without changing the lens");
}

void authoredGeometry(const Package& package) {
  const auto& scene = package.scene;
  const auto& vault = package.roomBounds;
  expect(distance(scene.heroSpawn, {5.2f, 10.2f}) < .01f &&
             distance(scene.heroSpawn, scene.exitPosition) < .01f,
         "the mission must begin and end on the dune beneath the gate");
  const auto& grid = scene.terrain;
  expect(grid.columns == 161 && grid.rows == 161 && std::abs(grid.step - .1f) < .0001f &&
             distance(grid.origin, {-3, -3}) < .001f,
         "the exported sand must cover the playable square at ten-centimetre intervals");
  // Independent downward rays in Blender hit the sand, worn paving and vault floor.
  expect(std::abs(groundHeight(scene, scene.heroSpawn) - .127f) < .03f &&
             std::abs(groundHeight(scene, {5, 3}) - .052f) < .03f &&
             std::abs(groundHeight(scene, scene.enemySpawn) - .141f) < .03f,
         "terrain must follow the dune and paving along the playable route");
  const float center = (vault.min.x + vault.max.x) * .5f;
  const Vec2 passed = moveCircle(scene, {center, vault.max.z + 2}, {0, -3});
  expect(passed.z < vault.max.z - .9f, "the gate must admit the complete actor under its arch");
  expect(!circleClear(scene, {vault.min.x - 1, passed.z}) &&
             !circleClear(scene, {vault.max.x + 1, passed.z}),
         "the two cliffs must prevent entry beside the gate");
  const Vec2 blocked = moveCircle(scene, passed, {-8, 0});
  expect(blocked.x >= vault.min.x + Simulation::actorRadius - .01f && blocked.x < center - 1,
         "the side of the vault must stop a whole body at the wall");

  const auto path = findPath(scene, scene.enemySpawn, scene.heroSpawn);
  expect(!path.empty(), "the enemy must have a path from the vault onto the sand");
  Vec2 position = scene.enemySpawn;
  bool crossedGate = false;
  for (Vec2 target : path) {
    for (int step = 0; step < 1000 && distance(position, target) > 0.005f; ++step) {
      const Vec2 heading = direction(position, target);
      const float span = std::min(0.03f, distance(position, target));
      const Vec2 next = moveCircle(scene, position, {heading.x * span, heading.z * span});
      expect(distance(next, position) > 0.001f,
             "navigation path must remain executable by collision movement");
      expect(circleClear(scene, next), "every path sample must preserve body clearance");
      if (position.z < vault.max.z && next.z >= vault.max.z) {
        expect(next.x >= vault.min.x + Simulation::actorRadius &&
                   next.x <= vault.max.x - Simulation::actorRadius,
               "the enemy must pass between the two sides of the arch");
        crossedGate = true;
      }
      position = next;
    }
    expect(distance(position, target) <= 0.005f, "authored waypoint must be reached");
  }
  expect(crossedGate && distance(position, scene.heroSpawn) < 0.01f,
         "the enemy route must cross the arch and reach the starting dune");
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
  bool crossedGate = false;
  bool recoveredInside = false;
  int frames = 0;
  while (frames < 3600 && simulation.outcome() == Outcome::Playing) {
    simulation.update(replayInput(simulation), 1.0f / 60);
    crossedGate |=
        simulation.enemy().position.z > package.roomBounds.max.z + Simulation::actorRadius;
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
  expect(crossedGate, "enemy pursuit must cross onto the sand before the fight");
  expect(simulation.enemy().health == 0 && simulation.hero().health > 0,
         "ordinary attack commands must produce a survivable completed fight");
  expect(recoveredInside && simulation.carryingPackage() && simulation.outcome() == Outcome::Won,
         "ordinary movement must recover the package inside and return for a real mission win");
  std::cout << "Exported mission: " << frames
            << " frames, gate pursuit, enemy defeated, package returned, health "
            << simulation.hero().health << '\n';
  simulation.retry();
  expect(distance(simulation.hero().position, package.scene.heroSpawn) == 0 &&
             distance(simulation.hero().facing, {0, -1}) == 0 &&
             distance(simulation.enemy().position, package.scene.enemySpawn) == 0 &&
             !simulation.carryingPackage() && simulation.outcome() == Outcome::Playing,
         "retry must restore the gate approach and its defender");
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

  const auto manifest = Json::parse(original);
  auto rejectChange = [&](const char* reason, auto change) {
    auto data = manifest;
    change(data);
    write(scratch.root / "level.json", data.dump());
    rejects(scratch.root, reason);
  };
  rejectChange("a sparse animation sample",
               [](Json& data) { data["actors"]["hero"]["frames"][0]["sample"] = 99; });
  rejectChange("duplicate actor clip/sample pairs", [](Json& data) {
    auto& frames = data["actors"]["hero"]["frames"];
    frames[1] = frames[0];
  });
  rejectChange("incomplete actor pose coverage",
               [](Json& data) { data["actors"]["hero"]["frames"].erase(0); });
  rejectChange("sprite capture metadata in a pose",
               [](Json& data) { data["actors"]["hero"]["frames"][0]["heading"] = 0; });
  rejectChange("a retired package version", [](Json& data) { data["version"] = 3; });
  rejectChange("an unknown generator", [](Json& data) { data["generator"] = "other"; });
  rejectChange("the old camera", [](Json& data) { data["camera"]["projection"] = "orthographic"; });
  rejectChange("a zero-length camera direction",
               [](Json& data) { data["camera"]["target"] = data["camera"]["position"]; });
  for (int fov : {0, 180})
    rejectChange("an invalid perspective lens",
                 [fov](Json& data) { data["camera"]["vertical_fov"] = fov; });
  rejectChange("a reversed camera track",
               [](Json& data) { data["goal"]["position"] = data["spawns"]["hero"]; });
  rejectChange("a zero camera aspect", [](Json& data) { data["camera"]["aspect"] = 0; });
  rejectChange("missing terrain", [](Json& data) { data.erase("terrain"); });
  rejectChange("a truncated grid", [](Json& data) { data["terrain"]["heights"].erase(0); });
  rejectChange("a non-numeric height", [](Json& data) { data["terrain"]["heights"][1] = true; });
  rejectChange("an unbounded height", [](Json& data) { data["terrain"]["heights"][0] = 1e30; });
  rejectChange("a fractional grid dimension", [](Json& data) { data["terrain"]["rows"] = 161.5; });
  rejectChange("an oversized grid", [](Json& data) { data["terrain"]["columns"] = 4294967457ULL; });
  rejectChange("zero grid spacing", [](Json& data) { data["terrain"]["step"] = 0; });
  rejectChange("terrain outside the bounds",
               [](Json& data) { data["terrain"]["origin"] = {0, 0}; });
  rejectChange("partial terrain coverage", [](Json& data) { data["terrain"]["step"] = .05; });
  rejectChange("a zero pickup radius", [](Json& data) { data["goal"]["radius"] = 0; });
  // Leave a passable route from the dune to the package, but isolate one marker.
  const Json wall = {{"min", {3, -1, -3}}, {"max", {3.5, 4, 13}}};
  rejectChange("an unreachable sentry", [&](Json& data) {
    data["colliders"] = Json::array({wall});
    data["spawns"]["enemy"] = {2, 0, -1};
  });
  rejectChange("an unreachable return marker", [&](Json& data) {
    data["colliders"] = Json::array({wall});
    data["exit"]["position"] = {2, 0, -1};
  });
  rejectChange("a GLB actor pose", [](Json& data) {
    data["actors"]["hero"]["frames"][0]["mesh"] = data["visuals"][0]["mesh"];
  });
  rejectChange("an OBJ scene visual", [](Json& data) {
    data["visuals"][0]["mesh"] = data["actors"]["hero"]["frames"][0]["mesh"];
  });

  write(scratch.root / "level.json", original);
  const auto mesh = package.heroFrames.front().mesh.lexically_relative(source);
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
         "actor poses may use vertex colours without UVs or image assets");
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
    cameraFraming(package);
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
