#pragma once
#include <raylib.h>

#include <map>
#include <string>

#include "scene.hpp"
namespace lauder {
class Renderer {
 public:
  explicit Renderer(const Package& package);
  ~Renderer();
  Renderer(const Renderer&) = delete;
  Renderer& operator=(const Renderer&) = delete;
  void draw(const Simulation& simulation, bool debug, bool muted);
  Vec2 movement(float right, float forward) const;

 private:
  Model& model(const std::filesystem::path& mesh, const std::filesystem::path& texture);
  void actor(const Actor& actor, bool hero, float elapsed);
  void label(Vector3 point, const char* text, Color color);
  const Package& package_;
  Camera3D camera_{};
  Shader shader_{};
  std::map<std::string, Model> models_;
  std::map<std::string, Texture2D> textures_;
};
}  // namespace lauder
