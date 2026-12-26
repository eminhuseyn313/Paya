import UIKit
import RealityKit

/// Colours of the body, the light and the backdrop.
public enum ExerciseTheme: String, CaseIterable, Sendable { case softBlue, softPink, silver, dark, darkest }

/// The bar and bench colours are only used for the flat bench press they were made for.
@MainActor
struct Studio {
  enum Part { case body, bar, bench }
  typealias Theme = ExerciseTheme

  private struct Palette {
    let edge, halo, middle, rim: Int
    let body: Int
    let bench, bar: [Int]
  }

  let theme: Theme
  private let tones: Palette
  init(theme: Theme) {
    self.theme = theme
    switch theme {
    case .softBlue, .dark:
      let night = theme == .dark
      tones = Palette(edge: night ? 0x101724 : 0xeff4fa, halo: night ? 0x293f65 : 0xffffff,
        middle: night ? 0x192944 : 0xe2ecfa, rim: 0x73b0ff, body: 0xcad5e1,
        bench: [0x435267, 0x191e29, 0x333e4d, 0x151b27], bar: [0x9aabbd, 0x1b2432, 0xb6c7da, 0x29384e])
    case .softPink:
      tones = Palette(edge: 0xecafc3, halo: 0xffdeea, middle: 0xf5c2d6, rim: 0xffa0cb, body: 0xded5d9,
        bench: [0x594452, 0x271c24, 0x48313e, 0x221620], bar: [0xb3a2aa, 0x2a1c27, 0xe1c3d3, 0x4f3446])
    case .silver:
      tones = Palette(edge: 0xe9ebee, halo: 0xffffff, middle: 0xd3d8df, rim: 0xdfe9f3, body: 0xd3d7dd,
        bench: [0x717982, 0x282c31, 0x48505b, 0x1f2329], bar: [0xbabfc6, 0x262c33, 0xe3e6eb, 0x363d43])
    case .darkest:
      tones = Palette(edge: 0x000000, halo: 0x39393b, middle: 0x19191a, rim: 0xffffff, body: 0xccccce,
        bench: [0x545456, 0x272729, 0x454547, 0x161618], bar: [0xb4b4b6, 0x242425, 0xdcdcdc, 0x343436])
    }
  }

  private func color(_ rgb: Int) -> UIColor {
    UIColor(red: CGFloat(rgb >> 16)/255, green: CGFloat(rgb >> 8 & 255)/255,
            blue: CGFloat(rgb & 255)/255, alpha: 1)
  }
  var dark: Bool { theme == .dark || theme == .darkest }
  var base: UIColor { color(tones.edge) }
  var rim: UIColor { color(tones.rim) }

  func finish(_ part: Part, group: Int, texture: MaterialParameters.Texture?) -> PhysicallyBasedMaterial {
    var m = PhysicallyBasedMaterial()
    m.faceCulling = .none
    let tint: UIColor
    switch part {
    case .body:
      tint = color(tones.body)
      m.roughness = 0.49
      m.emissiveIntensity = 0.07
    case .bench:
      tint = color(tones.bench[group])
      if group == 3 {
        m.roughness = .init(scale: 0.83, texture: texture)
      } else { m.roughness = 0.38 }
      m.metallic = group == 0 || group == 2 ? 0.62 : 0.0
    case .bar:
      tint = color(tones.bar[group])
      let steel = group == 0 || group == 2
      m.roughness = steel ? 0.26 : 0.76
      m.metallic = steel ? 0.78 : 0.06
    }
    m.baseColor = .init(tint: tint, texture: part == .body ? texture : nil)
    m.emissiveColor = .init(color: tint, texture: part == .body ? texture : nil)
    return m
  }

  // A small repeatable grain tile for the pad. Mipmaps keep the texture
  // quiet from a distance and reveal it as the camera approaches the bench.
  func leather() throws -> TextureResource {
    let side = 128
    var seed: UInt32 = 137
    let grain = (0..<(side * side)).map { _ -> UInt8 in
      seed = 1664525 &* seed &+ 1013904223
      return 205 + UInt8((seed >> 24) % 51)
    }
    guard let provider = CGDataProvider(data: Data(grain) as CFData),
          let image = CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 8,
            bytesPerRow: side, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: [],
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    else { throw ExerciseAsset.Failure.invalidAsset }
    return try TextureResource(image: image, options: .init(semantic: .scalar))
  }

  private func plane(width: Float, height: Float, image: UIImage) throws -> ModelEntity {
    guard let cg = image.cgImage else { throw ExerciseAsset.Failure.invalidAsset }
    let texture = try TextureResource(image: cg, options: .init(semantic: .color))
    var material = UnlitMaterial(applyPostProcessToneMap: false)
    material.color = .init(tint: .white, texture: .init(texture))
    return ModelEntity(mesh: .generatePlane(width: width, height: height), materials: [material])
  }

  /// One camera-relative quad, sized to the six degree vertical field of view.
  /// No overlapping lights, blur passes or per-frame texture uploads.
  func backdrop() throws -> ModelEntity {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = true
    let image = UIGraphicsImageRenderer(size: CGSize(width: 512, height: 768), format: format).image { renderer in
      let ctx = renderer.cgContext
      ctx.setFillColor(base.cgColor)
      ctx.fill(CGRect(x: 0, y: 0, width: 512, height: 768))
      let colors = [color(tones.halo), color(tones.middle), base]
      guard let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
        colors: colors.map(\.cgColor) as CFArray, locations: [0, 0.62, 1]) else { return }
      let center = CGPoint(x: 256, y: 368)
      ctx.scaleBy(x: 1.24, y: 1)
      let point = CGPoint(x: center.x / 1.24, y: center.y)
      ctx.drawRadialGradient(g, startCenter: point, startRadius: 0, endCenter: point, endRadius: 365, options: [])
    }
    let panel = try plane(width: 1, height: 1, image: image)
    panel.position.z = -90
    return panel
  }
}
