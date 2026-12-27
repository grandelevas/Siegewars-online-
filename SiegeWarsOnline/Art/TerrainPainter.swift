import CoreGraphics
import SiegeWarsCore
import SpriteKit
import UIKit

/// Continuous meadow, curved shores, living water, and soft dirt ribbons.
enum TerrainPainter {
    struct Canvas {
        let node: SKSpriteNode
        let shader: SKShader
    }

    static func makeTerrain(map: GameMap, tileWidth: CGFloat, tileHeight: CGFloat) -> Canvas {
        let bounds = isoBounds(mapSize: map.size, tileWidth: tileWidth, tileHeight: tileHeight)
        let shader = SKShader(source: terrainShaderSource)
        shader.uniforms = terrainUniforms(map: map, bounds: bounds, tileWidth: tileWidth, tileHeight: tileHeight, pathMask: nil)
        let node = SKSpriteNode(color: .white, size: CGSize(width: bounds.width, height: bounds.height))
        node.position = CGPoint(x: bounds.midX, y: bounds.midY)
        node.shader = shader
        node.zPosition = -20
        node.name = "terrainCanvas"
        return Canvas(node: node, shader: shader)
    }

    static func makePaths(
        map: GameMap,
        buildings: [Building],
        tileWidth: CGFloat,
        tileHeight: CGFloat
    ) -> Canvas {
        let bounds = isoBounds(mapSize: map.size, tileWidth: tileWidth, tileHeight: tileHeight)
        let shader = SKShader(source: pathShaderSource)
        shader.uniforms = terrainUniforms(
            map: map,
            bounds: bounds,
            tileWidth: tileWidth,
            tileHeight: tileHeight,
            pathMask: pathMaskTexture(map: map, buildings: buildings)
        )
        let node = SKSpriteNode(color: .white, size: CGSize(width: bounds.width, height: bounds.height))
        node.position = CGPoint(x: bounds.midX, y: bounds.midY)
        node.shader = shader
        node.zPosition = -18
        node.name = "pathCanvas"
        return Canvas(node: node, shader: shader)
    }

    static func updatePathMask(_ shader: SKShader, map: GameMap, buildings: [Building]) {
        shader.uniforms = shader.uniforms.filter { $0.name != "u_path" } + [
            SKUniform(name: "u_path", texture: pathMaskTexture(map: map, buildings: buildings))
        ]
    }

    private struct Bounds {
        var minX: CGFloat
        var maxX: CGFloat
        var minY: CGFloat
        var maxY: CGFloat
        var width: CGFloat { maxX - minX }
        var height: CGFloat { maxY - minY }
        var midX: CGFloat { (minX + maxX) * 0.5 }
        var midY: CGFloat { (minY + maxY) * 0.5 }
    }

    private static func isoBounds(mapSize: Int, tileWidth: CGFloat, tileHeight: CGFloat) -> Bounds {
        let corners = [
            IsoLayout.gridToIso(x: 0, y: 0, tileWidth: tileWidth, tileHeight: tileHeight),
            IsoLayout.gridToIso(x: CGFloat(mapSize), y: 0, tileWidth: tileWidth, tileHeight: tileHeight),
            IsoLayout.gridToIso(x: 0, y: CGFloat(mapSize), tileWidth: tileWidth, tileHeight: tileHeight),
            IsoLayout.gridToIso(x: CGFloat(mapSize), y: CGFloat(mapSize), tileWidth: tileWidth, tileHeight: tileHeight)
        ]
        let pad: CGFloat = 36
        return Bounds(
            minX: (corners.map(\.x).min() ?? 0) - pad,
            maxX: (corners.map(\.x).max() ?? 0) + pad,
            minY: (corners.map(\.y).min() ?? 0) - pad,
            maxY: (corners.map(\.y).max() ?? 0) + pad
        )
    }

    private static func terrainUniforms(
        map: GameMap,
        bounds: Bounds,
        tileWidth: CGFloat,
        tileHeight: CGFloat,
        pathMask: SKTexture?
    ) -> [SKUniform] {
        let meadow = MedievalArtCache.shared.texture("terrain_meadow")
        let water = MedievalArtCache.shared.texture("terrain_water")
        let dirt = MedievalArtCache.shared.texture("terrain_dirt_sand")
        meadow.filteringMode = .linear
        water.filteringMode = .linear
        dirt.filteringMode = .linear
        var uniforms: [SKUniform] = [
            SKUniform(name: "u_minX", float: Float(bounds.minX)),
            SKUniform(name: "u_minY", float: Float(bounds.minY)),
            SKUniform(name: "u_width", float: Float(bounds.width)),
            SKUniform(name: "u_height", float: Float(bounds.height)),
            SKUniform(name: "u_tileW", float: Float(tileWidth)),
            SKUniform(name: "u_tileH", float: Float(tileHeight)),
            SKUniform(name: "u_mapSize", float: Float(map.size)),
            SKUniform(name: "u_meadow", texture: meadow),
            SKUniform(name: "u_waterTex", texture: water),
            SKUniform(name: "u_dirt", texture: dirt),
            SKUniform(name: "u_mask", texture: biomeMaskTexture(map: map))
        ]
        if let pathMask {
            uniforms.append(SKUniform(name: "u_path", texture: pathMask))
        }
        return uniforms
    }

    private static func biomeMaskTexture(map: GameMap) -> SKTexture {
        let samples = 4
        let dim = map.size * samples
        var water = [Float](repeating: 0, count: dim * dim)
        var trail = [Float](repeating: 0, count: dim * dim)
        var rock = [Float](repeating: 0, count: dim * dim)
        for y in 0..<map.size {
            for x in 0..<map.size {
                let terrain = map.terrain(at: GridPoint(x, y))
                let waterValue: Float = terrain == .water ? 1 : 0
                let trailValue: Float = terrain == .mountainTrail ? 1 : 0
                let rockValue: Float = (terrain == .mountains || terrain == .stone || terrain == .coal || terrain == .iron || terrain == .gold) ? 1 : 0
                for oy in 0..<samples {
                    for ox in 0..<samples {
                        let index = (y * samples + oy) * dim + (x * samples + ox)
                        water[index] = waterValue
                        trail[index] = trailValue
                        rock[index] = rockValue
                    }
                }
            }
        }
        water = blur(water, size: dim, radius: 5)
        trail = blur(trail, size: dim, radius: 4)
        rock = blur(rock, size: dim, radius: 3)
        return texture(width: dim, height: dim) { x, y in
            // Image row 0 is the top; grid y grows downward on screen, so store y flipped
            // to match SpriteKit texture coordinates where v = 0 is the bottom.
            let srcY = dim - 1 - y
            let index = srcY * dim + x
            return (
                UInt8(max(0, min(255, Int(water[index] * 255)))),
                UInt8(max(0, min(255, Int(trail[index] * 255)))),
                UInt8(max(0, min(255, Int(rock[index] * 255)))),
                255
            )
        }
    }

    private static func pathMaskTexture(map: GameMap, buildings: [Building]) -> SKTexture {
        let samples = 3
        let dim = map.size * samples
        var field = [Float](repeating: 0, count: dim * dim)
        for building in buildings {
            for tile in building.tiles {
                for neighbor in tile.neighbors8 + [tile] where map.inBounds(neighbor) {
                    let terrain = map.terrain(at: neighbor)
                    guard terrain == .plains || terrain == .forest else { continue }
                    for oy in 0..<samples {
                        for ox in 0..<samples {
                            field[(neighbor.y * samples + oy) * dim + neighbor.x * samples + ox] = 1
                        }
                    }
                }
            }
        }
        field = blur(field, size: dim, radius: 3)
        return texture(width: dim, height: dim) { x, y in
            let srcY = dim - 1 - y
            let value = field[srcY * dim + x]
            let alpha = UInt8(max(0, min(255, Int(value * 255))))
            return (alpha, alpha, alpha, 255)
        }
    }

    private static func blur(_ field: [Float], size: Int, radius: Int) -> [Float] {
        var current = field
        for _ in 0..<3 {
            var next = current
            for y in 0..<size {
                for x in 0..<size {
                    var sum: Float = 0
                    var weightSum: Float = 0
                    for oy in -radius...radius {
                        for ox in -radius...radius {
                            let nx = x + ox
                            let ny = y + oy
                            guard nx >= 0, ny >= 0, nx < size, ny < size else { continue }
                            let weight = 1 / (1 + Float(ox * ox + oy * oy))
                            sum += current[ny * size + nx] * weight
                            weightSum += weight
                        }
                    }
                    next[y * size + x] = weightSum > 0 ? sum / weightSum : 0
                }
            }
            current = next
        }
        return current
    }

    private static func texture(width: Int, height: Int, pixel: (Int, Int) -> (UInt8, UInt8, UInt8, UInt8)) -> SKTexture {
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let sample = pixel(x, y)
                let index = (y * width + x) * 4
                pixels[index] = sample.0
                pixels[index + 1] = sample.1
                pixels[index + 2] = sample.2
                pixels[index + 3] = sample.3
            }
        }
        let data = Data(pixels)
        guard let provider = CGDataProvider(data: data as CFData),
              let image = CGImage(
                width: width,
                height: height,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: provider,
                decode: nil,
                shouldInterpolate: true,
                intent: .defaultIntent
              ) else {
            return SKTexture()
        }
        let texture = SKTexture(cgImage: image)
        texture.filteringMode = .linear
        return texture
    }

    private static let terrainShaderSource = """
    uniform float u_minX;
    uniform float u_minY;
    uniform float u_width;
    uniform float u_height;
    uniform float u_tileW;
    uniform float u_tileH;
    uniform float u_mapSize;
    uniform sampler2D u_meadow;
    uniform sampler2D u_waterTex;
    uniform sampler2D u_dirt;
    uniform sampler2D u_mask;

    void main() {
        vec2 iso = vec2(u_minX + v_tex_coord.x * u_width, u_minY + v_tex_coord.y * u_height);
        float halfW = u_tileW * 0.5;
        float halfH = u_tileH * 0.5;
        float termX = iso.x / halfW;
        float termY = -iso.y / halfH;
        float gx = (termX + termY) * 0.5;
        float gy = (termY - termX) * 0.5;

        float inside = step(0.0, gx) * step(0.0, gy) * step(gx, u_mapSize) * step(gy, u_mapSize);
        vec2 maskUV = vec2(clamp(gx / u_mapSize, 0.0, 1.0), clamp(gy / u_mapSize, 0.0, 1.0));
        vec4 mask = texture2D(u_mask, maskUV);
        float waterField = mask.r;
        float trailField = mask.g;
        float rockField = mask.b;

        vec2 warp = vec2(sin(gy * 1.65) * 0.012, cos(gx * 1.35) * 0.012);
        vec2 meadowUV = fract(vec2(gx, gy) * 0.085 + warp);
        meadowUV = meadowUV * 0.992 + 0.004;
        vec2 dirtUV = fract(vec2(gx, gy) * 0.11 + warp * 0.6);
        dirtUV = dirtUV * 0.992 + 0.004;
        vec2 waterUV = fract(vec2(gx, gy) * 0.12);
        float t = u_time;
        waterUV += vec2(sin(gy * 9.0 + t * 1.25) * 0.012, cos(gx * 8.0 + t * 0.95) * 0.010);
        waterUV = fract(waterUV) * 0.992 + 0.004;

        vec3 meadow = texture2D(u_meadow, meadowUV).rgb;
        vec3 dirt = texture2D(u_dirt, dirtUV).rgb;
        vec3 water = texture2D(u_waterTex, waterUV).rgb;
        float sparkle = 0.08 * sin((gx * 1.7 + gy) * 18.0 + t * 2.1);
        water += vec3(sparkle * 0.15, sparkle * 0.35, sparkle * 0.45);

        float shore = smoothstep(0.10, 0.40, waterField) * (1.0 - smoothstep(0.52, 0.80, waterField));
        vec3 land = mix(meadow, dirt, clamp(shore * 0.95 + rockField * 0.42, 0.0, 1.0));
        land = mix(land, dirt, smoothstep(0.16, 0.58, trailField));
        float waterMask = smoothstep(0.40, 0.64, waterField);
        vec3 color = mix(land, water, waterMask);
        gl_FragColor = vec4(color, inside) * v_color_mix;
    }
    """

    private static let pathShaderSource = """
    uniform float u_minX;
    uniform float u_minY;
    uniform float u_width;
    uniform float u_height;
    uniform float u_tileW;
    uniform float u_tileH;
    uniform float u_mapSize;
    uniform sampler2D u_path;
    uniform sampler2D u_dirt;

    void main() {
        vec2 iso = vec2(u_minX + v_tex_coord.x * u_width, u_minY + v_tex_coord.y * u_height);
        float halfW = u_tileW * 0.5;
        float halfH = u_tileH * 0.5;
        float termX = iso.x / halfW;
        float termY = -iso.y / halfH;
        float gx = (termX + termY) * 0.5;
        float gy = (termY - termX) * 0.5;
        float inside = step(0.0, gx) * step(0.0, gy) * step(gx, u_mapSize) * step(gy, u_mapSize);
        vec2 maskUV = vec2(clamp(gx / u_mapSize, 0.0, 1.0), clamp(gy / u_mapSize, 0.0, 1.0));
        float path = texture2D(u_path, maskUV).r;
        vec2 dirtUV = fract(vec2(gx, gy) * 0.12);
        dirtUV = dirtUV * 0.992 + 0.004;
        vec3 dirt = texture2D(u_dirt, dirtUV).rgb;
        float alpha = smoothstep(0.20, 0.62, path) * 0.62 * inside;
        gl_FragColor = vec4(dirt, alpha) * v_color_mix;
    }
    """
}
