#include "glb_data.hpp"

#include <array>
#include <cmath>
#include <cstring>
#include <fstream>
#include <functional>
#include <nlohmann/json.hpp>
#include <set>
#include <stdexcept>

namespace lauder {
namespace {
using Json = nlohmann::json;
void require(bool condition, const char* message) {
  if (!condition) throw std::runtime_error(message);
}
float scalar(const Json& v, float lo, float hi) {
  float n = v.get<float>();
  require(std::isfinite(n) && n >= lo && n <= hi, "Invalid glTF material/coordinate value");
  return n;
}
std::uint32_t word(const std::vector<unsigned char>& b, std::size_t n) {
  require(n + 4 <= b.size(), "Truncated GLB header");
  return b[n] | (std::uint32_t(b[n + 1]) << 8) | (std::uint32_t(b[n + 2]) << 16) |
         (std::uint32_t(b[n + 3]) << 24);
}
const Json& item(const Json& list, const Json& index) {
  require(index.is_number_integer() && index.get<long long>() >= 0 &&
              index.get<std::size_t>() < list.size(),
          "Invalid GLB reference");
  return list.at(index.get<std::size_t>());
}
}  // namespace
std::vector<PbrMaterial> readGlb(const std::filesystem::path& path) {
  auto size = std::filesystem::file_size(path);
  require(size >= 28 && size <= 128 * 1024 * 1024, "GLB exceeds the 128 MiB package limit");
  std::vector<unsigned char> bytes(size);
  std::ifstream in(path, std::ios::binary);
  in.read(reinterpret_cast<char*>(bytes.data()), bytes.size());
  require(bool(in) && word(bytes, 0) == 0x46546c67 && word(bytes, 4) == 2 && word(bytes, 8) == size,
          "Invalid GLB 2 header");
  std::size_t jsonSize = word(bytes, 12), binOffset = 20 + jsonSize + 8;
  require(jsonSize > 0 && jsonSize <= 4 * 1024 * 1024 && jsonSize % 4 == 0 &&
              word(bytes, 16) == 0x4e4f534a && binOffset <= size &&
              word(bytes, 24 + jsonSize) == 0x004e4942 &&
              binOffset + word(bytes, 20 + jsonSize) == size,
          "Invalid GLB chunks");
  Json doc = Json::parse(bytes.begin() + 20, bytes.begin() + 20 + jsonSize);
  require(doc.at("asset").at("version") == "2.0", "Unsupported glTF version");
  for (const auto* key : {"extensionsUsed", "extensionsRequired", "skins", "animations"})
    require(!doc.contains(key) || doc.at(key).empty(), "Unsupported glTF extension/animation");
  const auto& buffers = doc.at("buffers");
  require(buffers.size() == 1 && !buffers[0].contains("uri") &&
              buffers[0].at("byteLength").get<std::size_t>() <= size - binOffset,
          "GLB must contain one embedded binary buffer");
  const std::size_t bufferSize = buffers[0].at("byteLength");
  const auto& views = doc.at("bufferViews");
  const auto& accessors = doc.at("accessors");
  require(views.size() <= 4096 && accessors.size() <= 4096, "Too many GLB buffers/accessors");
  for (const auto& v : views) {
    std::size_t offset = v.value("byteOffset", 0u), length = v.at("byteLength");
    require(v.at("buffer") == 0 && offset <= bufferSize && length <= bufferSize - offset,
            "GLB buffer view exceeds payload");
  }
  struct Access {
    std::size_t start, count, stride, components;
    int component;
  };
  std::vector<Access> parsed;
  for (const auto& a : accessors) {
    require(!a.contains("sparse") && !a.value("normalized", false),
            "Unsupported sparse/normalized accessor");
    const auto& v = item(views, a.at("bufferView"));
    const std::string type = a.at("type");
    std::size_t components = type == "SCALAR" ? 1
                             : type == "VEC2" ? 2
                             : type == "VEC3" ? 3
                             : type == "VEC4" ? 4
                                              : 0;
    int component = a.at("componentType");
    std::size_t element = component == 5126 || component == 5125 ? 4 : component == 5123 ? 2 : 0;
    std::size_t count = a.at("count"), offset = a.value("byteOffset", 0u);
    std::size_t stride = v.value("byteStride", element * components), length = v.at("byteLength");
    require(components && element && count > 0 && count <= 1000000 &&
                stride >= element * components && stride <= 256 && offset <= length &&
                offset % element == 0 && stride % element == 0 &&
                (count - 1) * stride + components * element <= length - offset,
            "Invalid or out-of-bounds GLB accessor");
    Access record{binOffset + v.value("byteOffset", 0u) + offset, count, stride, components,
                  component};
    if (component == 5126)
      for (std::size_t n = 0; n < count; ++n)
        for (std::size_t c = 0; c < components; ++c) {
          float value;
          std::memcpy(&value, bytes.data() + record.start + n * stride + 4 * c, 4);
          require(std::isfinite(value) && std::abs(value) <= 10000, "Non-finite GLB geometry");
        }
    parsed.push_back(record);
  }
  const auto& images = doc.value("images", Json::array());
  require(images.size() <= 128, "Too many GLB images");
  for (const auto& image : images) {
    require(!image.contains("uri") &&
                (image.at("mimeType") == "image/png" || image.at("mimeType") == "image/jpeg"),
            "Only embedded PNG/JPEG images are supported");
    const auto& v = item(views, image.at("bufferView"));
    require(!v.contains("byteStride") && v.at("byteLength").get<std::size_t>() <= 32 * 1024 * 1024,
            "Invalid embedded image buffer");
    std::size_t start = binOffset + v.value("byteOffset", 0u), length = v.at("byteLength");
    const auto* pixel = bytes.data() + start;
    unsigned width = 0, height = 0;
    auto be16 = [&](std::size_t n) {
      require(n + 2 <= length, "Truncated JPEG header");
      return unsigned(pixel[n]) * 256 + pixel[n + 1];
    };
    auto be32 = [&](std::size_t n) { return be16(n) * 65536 + be16(n + 2); };
    if (image.at("mimeType") == "image/png") {
      require(length >= 24 && std::memcmp(pixel, "\x89PNG\r\n\x1a\n", 8) == 0 &&
                  std::memcmp(pixel + 12, "IHDR", 4) == 0,
              "Invalid PNG header");
      width = be32(16);
      height = be32(20);
    } else {
      require(length >= 4 && pixel[0] == 255 && pixel[1] == 216, "Invalid JPEG header");
      for (std::size_t n = 2; n + 4 <= length;) {
        require(pixel[n] == 255, "Invalid JPEG segment");
        while (n < length && pixel[n] == 255) ++n;
        require(n < length, "Truncated JPEG marker");
        unsigned marker = pixel[n++];
        if (marker == 217 || marker == 218) break;
        if (marker == 1 || (marker >= 208 && marker <= 215)) continue;
        unsigned segment = be16(n);
        require(segment >= 2 && segment <= length - n, "JPEG segment exceeds image");
        if (marker == 192 || marker == 193 || marker == 194) {
          require(segment >= 8, "Invalid JPEG frame");
          height = be16(n + 3);
          width = be16(n + 5);
          break;
        }
        n += segment;
      }
    }
    require(width > 0 && height > 0 && width <= 4096 && height <= 4096,
            "Material image dimensions exceed 4K budget");
  }
  const auto& samplers = doc.value("samplers", Json::array());
  for (const auto& sampler : samplers)
    require(sampler.value("wrapS", 10497) == 10497 && sampler.value("wrapT", 10497) == 10497,
            "Only repeating material samplers are supported");
  const auto& textures = doc.value("textures", Json::array());
  for (const auto& texture : textures) {
    (void)item(images, texture.at("source"));
    if (texture.contains("sampler")) (void)item(samplers, texture.at("sampler"));
  }
  auto texture = [&](const Json& parent, const char* key) {
    if (!parent.contains(key)) return false;
    const auto& t = parent.at(key);
    require(t.value("texCoord", 0) == 0 && !t.contains("extensions"),
            "Only untransformed UV0 is supported");
    (void)item(textures, t.at("index"));
    return true;
  };
  std::vector<PbrMaterial> materials(1);  // raylib inserts a default material in slot zero.
  const auto& materialJson = doc.at("materials");
  require(!materialJson.empty() && materialJson.size() <= 128, "Invalid GLB material count");
  for (const auto& m : materialJson) {
    require(m.value("alphaMode", std::string("OPAQUE")) == "OPAQUE" &&
                !m.value("doubleSided", false) && !m.contains("extensions") &&
                !m.contains("emissiveTexture"),
            "Unsupported translucent/two-sided/emissive material");
    if (m.contains("emissiveFactor"))
      for (const auto& c : m.at("emissiveFactor"))
        require(scalar(c, 0, 1) == 0, "Emission is unsupported");
    const auto& p = m.at("pbrMetallicRoughness");
    PbrMaterial result;
    const auto color = p.value("baseColorFactor", Json::array({1, 1, 1, 1}));
    require(color.size() == 4 && scalar(color[3], 0, 1) == 1, "Invalid opaque base colour");
    result.baseColor = {scalar(color[0], 0, 1), scalar(color[1], 0, 1), scalar(color[2], 0, 1)};
    result.roughness = scalar(p.value("roughnessFactor", Json(1)), 0, 1);
    result.metallic = scalar(p.value("metallicFactor", Json(1)), 0, 1);
    result.albedoMap = texture(p, "baseColorTexture");
    result.ormMap = texture(p, "metallicRoughnessTexture");
    result.normalMap = texture(m, "normalTexture");
    result.occlusionMap = texture(m, "occlusionTexture");
    if (result.normalMap)
      result.normalScale = scalar(m.at("normalTexture").value("scale", Json(1)), 0, 4);
    if (result.occlusionMap)
      result.occlusionStrength = scalar(m.at("occlusionTexture").value("strength", Json(1)), 0, 1);
    materials.push_back(result);
  }
  const auto& meshes = doc.at("meshes");
  std::size_t triangles = 0;
  require(!meshes.empty() && meshes.size() <= 512, "Invalid GLB mesh count");
  for (const auto& mesh : meshes)
    for (const auto& p : mesh.at("primitives")) {
      require(p.value("mode", 4) == 4 && !p.contains("targets") && !p.contains("extensions"),
              "Only static triangles are supported");
      (void)item(materialJson, p.at("material"));
      const auto& attributes = p.at("attributes");
      require(attributes.size() >= 3 && attributes.size() <= 4,
              "Unsupported GLB vertex attributes");
      auto attribute = [&](const char* key, std::size_t components) -> const Access& {
        (void)item(accessors, attributes.at(key));
        const auto& a = parsed.at(attributes.at(key).get<std::size_t>());
        require(a.component == 5126 && a.components == components && a.count <= 65535,
                "Unsupported GLB vertex layout or 16-bit vertex limit exceeded");
        return a;
      };
      const auto& pos = attribute("POSITION", 3);
      require(attribute("NORMAL", 3).count == pos.count &&
                  attribute("TEXCOORD_0", 2).count == pos.count,
              "Mismatched GLB attribute counts");
      if (attributes.contains("TANGENT"))
        require(attribute("TANGENT", 4).count == pos.count, "Mismatched tangent count");
      else
        require(attributes.size() == 3, "Unsupported GLB attributes");
      (void)item(accessors, p.at("indices"));
      const auto& indices = parsed.at(p.at("indices").get<std::size_t>());
      require(indices.components == 1 && (indices.component == 5123 || indices.component == 5125) &&
                  indices.count % 3 == 0,
              "GLB requires unsigned triangular indices");
      triangles += indices.count / 3;
      require(triangles <= 500000, "GLB triangle budget exceeded");
      for (std::size_t i = 0; i < indices.count; ++i) {
        std::uint32_t index = 0;
        std::memcpy(&index, bytes.data() + indices.start + i * indices.stride,
                    indices.component == 5123 ? 2 : 4);
        require(index < pos.count, "GLB index exceeds vertices");
      }
    }
  const auto& nodes = doc.at("nodes");
  require(nodes.size() <= 512, "GLB node count exceeded");
  std::set<std::size_t> visited, active;
  std::function<void(std::size_t)> visit = [&](std::size_t index) {
    require(!active.contains(index), "Cyclic GLB node hierarchy");
    if (visited.contains(index)) return;
    const auto& n = nodes.at(index);
    require(!n.contains("skin") && !n.contains("weights"), "Skinned GLB is unsupported");
    if (n.contains("mesh")) (void)item(meshes, n.at("mesh"));
    for (const auto* key : {"matrix", "translation", "rotation", "scale"})
      require(!n.contains(key), "GLB node transforms must be baked into geometry");
    active.insert(index);
    for (const auto& child : n.value("children", Json::array())) {
      (void)item(nodes, child);
      visit(child.get<std::size_t>());
    }
    active.erase(index);
    visited.insert(index);
  };
  for (std::size_t i = 0; i < nodes.size(); ++i) visit(i);
  return materials;
}
void validateEnvironment(const std::filesystem::path& path) {
  require(path.extension() == ".hdr" && std::filesystem::file_size(path) <= 64 * 1024 * 1024,
          "Environment must be a bounded Radiance HDR file");
  std::ifstream stream(path, std::ios::binary);
  std::string line;
  std::getline(stream, line);
  require(line == "#?RADIANCE" || line == "#?RGBE", "Invalid HDR signature");
  bool format = false, resolution = false;
  for (int n = 0; n < 64 && std::getline(stream, line); ++n) {
    require(line.size() <= 4096, "HDR header line exceeds limit");
    if (line == "FORMAT=32-bit_rle_rgbe") format = true;
    int width = 0, height = 0;
    if (std::sscanf(line.c_str(), "-Y %d +X %d", &height, &width) == 2) {
      require(width >= 16 && width <= 4096 && height >= 8 && height <= 2048 && width == height * 2,
              "HDR must be a 2:1 environment no larger than 4K");
      resolution = true;
      break;
    }
  }
  require(format && resolution, "Unsupported HDR format/resolution");
}
}  // namespace lauder
