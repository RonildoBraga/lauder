#pragma once

#include <filesystem>
#include <vector>

#include "simulation.hpp"

namespace lauder {

struct MeshVertex {
  Vec3 position;
  float u = 0;
  float v = 0;
  Vec3 normal;
};

struct MeshData {
  std::vector<MeshVertex> vertices;  // Expanded triangles; every three vertices form one face.
};

// Reads only the bounded v/vt/vn/triangular-f subset produced by our exporter.
// Invalid data throws before any graphics-driver or third-party OBJ code runs.
MeshData readCaptureMesh(const std::filesystem::path& path);

}  // namespace lauder
