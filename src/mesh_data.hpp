#pragma once

#include <filesystem>
#include <vector>

#include "simulation.hpp"

namespace lauder {

struct MeshVertex {
  Vec3 position;
  Vec3 color;  // Linear RGB, each channel in [0, 1].
  Vec3 normal;
};

struct MeshData {
  std::vector<MeshVertex> vertices;  // Expanded triangles; every three vertices form one face.
};

// Reads the bounded coloured-v/vn/triangular-f subset produced by our exporter.
// Invalid data throws before any graphics-driver or third-party OBJ code runs.
MeshData readMesh(const std::filesystem::path& path);

}  // namespace lauder
