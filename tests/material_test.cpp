#include <filesystem>
#include <fstream>
#include <functional>
#include <iostream>
#include <nlohmann/json.hpp>
#include <stdexcept>
#include <vector>

#include "glb_data.hpp"
#include "scene.hpp"
namespace {
namespace fs = std::filesystem;
using Json = nlohmann::json;
void expect(bool condition, const char* message) {
  if (!condition) throw std::runtime_error(message);
}
void rejects(const std::function<void()>& action, const char* reason) {
  try {
    action();
  } catch (const std::exception&) {
    return;
  }
  throw std::runtime_error(std::string("Accepted malformed asset: ") + reason);
}
std::vector<unsigned char> read(const fs::path& path) {
  std::ifstream in(path, std::ios::binary);
  return {std::istreambuf_iterator<char>(in), std::istreambuf_iterator<char>()};
}
unsigned word(const std::vector<unsigned char>& data, std::size_t offset) {
  return data.at(offset) | (unsigned(data.at(offset + 1)) << 8) |
         (unsigned(data.at(offset + 2)) << 16) | (unsigned(data.at(offset + 3)) << 24);
}
void put(std::ofstream& out, unsigned value) {
  for (int i = 0; i < 4; ++i) out.put(char(value >> (8 * i)));
}
struct Scratch {
  fs::path root = fs::temp_directory_path() /
                  ("lauder-material-" +
                   std::to_string(std::chrono::steady_clock::now().time_since_epoch().count()));
  Scratch() { fs::create_directories(root); }
  ~Scratch() {
    std::error_code error;
    fs::remove_all(root, error);
  }
};
}  // namespace
int main(int argc, char** argv) {
  try {
    expect(argc == 2, "Need the material package path");
    fs::path source = fs::absolute(argv[1]);
    auto package = lauder::loadPackage(source);
    expect(package.lighting.size() == 2 && package.lighting.contains("clear") &&
               package.lighting.contains("warm"),
           "Two distinct lighting presets must be exported");
    expect(package.lighting.at("clear").environment != package.lighting.at("warm").environment,
           "Presets must use different HDR assets");
    fs::path model;
    for (const auto& visual : package.visuals)
      if (visual.mesh.extension() == ".glb") {
        model = visual.mesh;
        break;
      }
    expect(!model.empty(), "Material package must use exported GLB geometry");
    auto materials = lauder::readGlb(model);
    bool normal = false, orm = false;
    for (const auto& material : materials) {
      normal |= material.normalMap;
      orm |= material.ormMap;
    }
    expect(normal && orm, "Actual proof needs normal and roughness maps");
    auto bytes = read(model);
    std::size_t jsonSize = word(bytes, 12), binaryOffset = 28 + jsonSize;
    Json original = Json::parse(bytes.begin() + 20, bytes.begin() + 20 + jsonSize);
    Scratch scratch;
    fs::path mutated = scratch.root / "mutated.glb";
    auto mutate = [&](const std::function<void(Json&)>& change) {
      Json doc = original;
      change(doc);
      std::string text = doc.dump();
      while (text.size() % 4) text += ' ';
      std::ofstream out(mutated, std::ios::binary);
      put(out, 0x46546c67);
      put(out, 2);
      put(out, 28 + text.size() + bytes.size() - binaryOffset);
      put(out, text.size());
      put(out, 0x4e4f534a);
      out.write(text.data(), text.size());
      put(out, bytes.size() - binaryOffset);
      put(out, 0x004e4942);
      out.write(reinterpret_cast<char*>(bytes.data() + binaryOffset), bytes.size() - binaryOffset);
      out.close();
    };
    mutate([](Json&) {});
    expect(lauder::readGlb(mutated).size() == materials.size(),
           "GLB fixture must retain valid original data");
    for (const auto& [reason, change] :
         std::vector<std::pair<const char*, std::function<void(Json&)>>>{
             {"external image URI", [](Json& j) { j["images"][0]["uri"] = "../../private.png"; }},
             {"external binary buffer", [](Json& j) { j["buffers"][0]["uri"] = "payload.bin"; }},
             {"invalid material roughness",
              [](Json& j) { j["materials"][0]["pbrMetallicRoughness"]["roughnessFactor"] = -1; }},
             {"unsupported texture transform",
              [](Json& j) {
                j["materials"][0]["normalTexture"]["extensions"] = {
                    {"KHR_texture_transform", {{"scale", {2, 2}}}}};
              }},
             {"unsupported transparency",
              [](Json& j) { j["materials"][0]["alphaMode"] = "BLEND"; }},
             {"unsupported UV channel",
              [](Json& j) { j["materials"][0]["normalTexture"]["texCoord"] = 1; }},
             {"out-of-bounds accessor",
              [](Json& j) { j["accessors"][0]["byteOffset"] = 1000000000; }},
             {"oversized vertex accessor", [](Json& j) { j["accessors"][0]["count"] = 10000000; }},
             {"out-of-range material slot",
              [](Json& j) { j["meshes"][0]["primitives"][0]["material"] = 99999; }},
             {"cyclic node graph", [](Json& j) { j["nodes"][0]["children"] = {0}; }},
             {"compressed mesh extension",
              [](Json& j) { j["extensionsUsed"] = {"KHR_draco_mesh_compression"}; }}}) {
      mutate(change);
      rejects([&] { (void)lauder::readGlb(mutated); }, reason);
    }
    std::ofstream(scratch.root / "bad.hdr")
        << "#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y 100000 +X 200000\n";
    rejects([&] { lauder::validateEnvironment(scratch.root / "bad.hdr"); },
            "oversized HDR allocation");
    Json manifest;
    std::ifstream(source / "level.json") >> manifest;
    // Symlink only read-only payloads into this test's temporary directory.
    for (const auto& entry : fs::directory_iterator(source))
      if (entry.path().filename() != "level.json")
        fs::create_directory_symlink(entry.path(), scratch.root / entry.path().filename());
    auto manifestReject = [&](const char* reason, const std::function<void(Json&)>& change) {
      Json doc = manifest;
      change(doc);
      std::ofstream(scratch.root / "level.json") << doc;
      rejects([&] { (void)lauder::loadPackage(scratch.root); }, reason);
    };
    manifestReject("escaping environment path",
                   [](Json& j) { j["lighting"]["clear"]["environment"] = "../escape.hdr"; });
    manifestReject("missing environment",
                   [](Json& j) { j["lighting"]["clear"]["environment"] = "missing.hdr"; });
    manifestReject("invalid sun vector",
                   [](Json& j) { j["lighting"]["clear"]["sun_direction"] = {0, 0, 0}; });
    manifestReject("invalid strength", [](Json& j) { j["lighting"]["clear"]["strength"] = -1; });
    manifestReject("excessive gate lights", [](Json& j) {
      const auto light = j["lights"].at(0);
      for (int i = 0; i < 13; ++i) j["lights"].push_back(light);
    });
    manifestReject("negative gate light energy", [](Json& j) { j["lights"][0]["energy"][2] = -1; });
    manifestReject("invalid spotlight cone", [](Json& j) { j["lights"][0]["inner"] = 2; });
    manifestReject("unknown default preset", [](Json& j) { j["default_lighting"] = "missing"; });
    std::cout << "Material package PASS: actual GLB slots/maps, two HDR presets, bounded malformed "
                 "inputs\n";
    return 0;
  } catch (const std::exception& error) {
    std::cerr << error.what() << '\n';
    return 1;
  }
}
