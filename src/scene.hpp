#pragma once
#include <filesystem>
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
struct Package {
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
