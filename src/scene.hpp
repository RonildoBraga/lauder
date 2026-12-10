#pragma once
#include <filesystem>
#include <map>
#include <string>
#include <vector>

#include "simulation.hpp"
namespace lauder {
struct Visual {
  std::string id;
  std::filesystem::path mesh;
  Vec3 position;
  bool cutaway = false;
};
struct PoseFrame {
  std::string clip;
  int sample = 0;
  std::filesystem::path mesh;
};
struct Lighting {
  std::filesystem::path environment;
  Vec3 sunDirection, sunColor;
  float rotation = 0, strength = 1, exposure = 0, sunEnergy = 1, ambientClamp = 4,
        shadowExtent = 32;
};
struct Package {
  Vec3 cameraTarget{0, .15f, 1};
  std::map<std::string, Lighting> lighting;
  std::string defaultLighting;
  Scene scene;
  float pitch = 35;
  float yaw = 45;
  float verticalSize = 15;
  Aabb3 roomBounds;
  std::vector<Visual> visuals;
  std::vector<PoseFrame> heroFrames;
  std::vector<PoseFrame> enemyFrames;
};
Package loadPackage(const std::filesystem::path& root);
}  // namespace lauder
