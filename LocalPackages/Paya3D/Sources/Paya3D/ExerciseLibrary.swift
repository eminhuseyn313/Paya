import Foundation

public enum ExerciseSex: String, CaseIterable, Sendable { case male, female }

/// One entry of `catalog.json`.
public struct Exercise3D: Decodable, Identifiable, Hashable, Sendable {
  public struct Muscle: Decodable, Hashable, Sendable {
    public let name: String
    /// The hardest working muscle has 1.
    public let share: Float
  }
  public struct Mistake: Decodable, Identifiable, Hashable, Sendable {
    public let id: String
    public let region: String
    public let label: String
  }

  public let id: String
  public let name: String
  public let frames: Int
  public let fps: Int
  public let muscles: [Muscle]
  public let mistakes: [Mistake]
}

/// The `data` folder of this repository, or a copy with only the exercises you need.
///
/// Paya: files are looked up in `folders` in order, so the clips that ship inside the app
/// come first and the ones downloaded later come from the cache folder.
public struct ExerciseLibrary: Sendable {
  public let folder: URL
  public let folders: [URL]

  public init(folder: URL) {
    self.folder = folder
    self.folders = [folder]
  }

  /// First folder holds `catalog.json` and `skins`.
  public init(folders: [URL]) {
    self.folder = folders[0]
    self.folders = folders
  }

  /// The copy of the data that ships inside the app.
  public static var bundled: ExerciseLibrary? {
    guard let url = Bundle.module.url(forResource: "Data", withExtension: nil) else { return nil }
    return ExerciseLibrary(folder: url)
  }

  public func exercises() throws -> [Exercise3D] {
    try JSONDecoder().decode([Exercise3D].self, from: Data(contentsOf: folder.appending(path: "catalog.json")))
  }

  /// The first folder that has `path`, or the last folder when none has it yet.
  public func url(_ path: String) -> URL {
    for base in folders {
      let url = base.appending(path: path)
      if FileManager.default.fileExists(atPath: url.path) { return url }
    }
    return folders[folders.count - 1].appending(path: path)
  }

  /// Files this exercise still needs, as paths inside the data folder ("clips/x-male.bin",
  /// "rigs/y.json" ...). The clip comes first; the rest are known only once the clip is here.
  public func missingFiles(for id: String, sex: ExerciseSex) -> [String] {
    let clipPath = "clips/\(id)-\(sex.rawValue).bin"
    let clipURL = url(clipPath)
    guard let data = try? Data(contentsOf: clipURL, options: .mappedIfSafe),
          let clip = try? ExerciseAsset(clip: data) else { return [clipPath] }
    var shared: [String] = []
    if let rig = clip.header.rig { shared += ["rigs/\(rig).json", "rigs/\(rig).bin"] }
    for name in [clip.header.stationary, clip.header.prop].compactMap({ $0 }) {
      shared += ["equipment/\(name).json", "equipment/\(name).bin"]
    }
    return shared.filter { !FileManager.default.fileExists(atPath: url($0).path) }
  }

  func skin(_ sex: ExerciseSex) -> URL {
    url("skins/\(sex.rawValue).jpg")
  }

  func assets(for model: String) throws -> (clip: ExerciseAsset, rig: ExerciseAsset, fixed: ExerciseAsset?, moving: ExerciseAsset?) {
    let file = url("clips/\(model).bin")
    let clip = try ExerciseAsset(clip: Data(contentsOf: file, options: .mappedIfSafe))
    guard let name = clip.header.rig else { throw ExerciseAsset.Failure.invalidAsset }
    let rig = try ExerciseAsset(shared: url("rigs/\(name).json").deletingPathExtension())
    try rig.verifyRig(clip.header.rigHash)
    return (clip, rig,
            try clip.header.stationary.map { try ExerciseAsset(shared: url("equipment/\($0).json").deletingPathExtension()) },
            try clip.header.prop.map { try ExerciseAsset(shared: url("equipment/\($0).json").deletingPathExtension()) })
  }
}
