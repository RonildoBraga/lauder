#pragma once
#include <raylib.h>

#include <map>
#include <string>

#include "environment.hpp"
#include "glb_data.hpp"
#include "scene.hpp"
namespace lauder {
class Renderer {
 public:
  explicit Renderer(const Package& package, const std::string& lighting = "");
  std::size_t triangleCount() const;
  std::size_t textureBytes() const;
  ~Renderer();
  Renderer(const Renderer&) = delete;
  Renderer& operator=(const Renderer&) = delete;
  // Returns completed GPU milliseconds only when measureGpu is enabled.
  double draw(const Simulation& simulation, bool debug, bool muted, bool measureGpu = false);
  std::string gpuDescription() const;
  Vec2 movement(float right, float forward) const;

 private:
  Model& model(const std::filesystem::path& mesh);
  void actor(const Actor& actor, bool hero, float elapsed, bool shadow = false);
  void drawModel(Model& value, Vector3 position, float angle = 0, bool shadow = false);
  void geometry(const Simulation& simulation, bool shadow);
  void label(Vector3 point, const char* text, Color color);
  const Package& package_;
  Camera3D camera_{};
  Shader shader_{};
  Shader depthShader_{};
  unsigned int timerQuery_ = 0;
  RenderTexture2D shadowMap_{};
  Environment environment_{};
  bool warm_ = false;
  const Lighting* lighting_ = nullptr;
  std::map<std::string, std::vector<PbrMaterial>> materials_;
  std::map<std::string, Model> models_;
};
}  // namespace lauder
