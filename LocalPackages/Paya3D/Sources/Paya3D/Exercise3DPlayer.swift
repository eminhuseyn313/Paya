import SwiftUI

/// The player for SwiftUI.
///
///     Exercise3DPlayer(exercise, sex: .female, library: library)
///
/// Paya changes (MIT allows them): `muscle` lights one muscle (1 is the first of
/// `exercise.muscles`, 0 is all), `interactive` turns drag/pinch/tap off for small
/// previews, and `onState` reports loading, ready or a failure.
public struct Exercise3DPlayer: UIViewRepresentable {
  public enum LoadState: Sendable, Equatable { case loading, ready, failed }

  private let exercise: Exercise3D
  private let sex: ExerciseSex
  private let library: ExerciseLibrary
  private let playing: Bool
  private let mistake: Exercise3D.Mistake?
  private let wrong: Bool
  private let theme: ExerciseTheme
  private let accent: Color
  private let muscle: Int
  private let interactive: Bool
  private let onState: ((LoadState) -> Void)?
  private let onMuscle: ((Int) -> Void)?

  /// `mistake` moves the camera to that part of the body. With `wrong` false it stays there and shows the good form.
  public init(_ exercise: Exercise3D, sex: ExerciseSex = .male, library: ExerciseLibrary, playing: Bool = true,
              mistake: Exercise3D.Mistake? = nil, wrong: Bool = true, theme: ExerciseTheme = .softBlue, accent: Color = .red,
              muscle: Int = 0, interactive: Bool = true,
              onState: ((LoadState) -> Void)? = nil, onMuscle: ((Int) -> Void)? = nil) {
    self.exercise = exercise
    self.sex = sex
    self.library = library
    self.playing = playing
    self.mistake = mistake
    self.wrong = wrong
    self.theme = theme
    self.accent = accent
    self.muscle = muscle
    self.interactive = interactive
    self.onState = onState
    self.onMuscle = onMuscle
  }

  public final class Coordinator {
    var shown: String?
    var muscle = 0
  }

  public func makeCoordinator() -> Coordinator { Coordinator() }

  public func makeUIView(context: Context) -> ExercisePlayerView { ExercisePlayerView() }

  public func updateUIView(_ view: ExercisePlayerView, context: Context) {
    let model = "\(exercise.id)-\(sex.rawValue)"
    view.theme = theme
    view.playing = playing
    view.mode = wrong ? mistake?.id ?? "good" : "good"
    view.region = mistake?.region ?? ""
    view.isUserInteractionEnabled = interactive
    let report = onState
    let coordinator = context.coordinator
    view.onReady = { [weak view] in
      // A muscle picked while the clip was still loading.
      if coordinator.muscle != 0 { view?.select(muscle: coordinator.muscle) }
      report?(.ready)
    }
    view.onError = { _ in report?(.failed) }
    view.onMuscle = onMuscle
    if context.coordinator.shown != model {
      context.coordinator.shown = model
      context.coordinator.muscle = 0
      report?(.loading)
      view.load(exercise, sex, from: library, accent: UIColor(accent))
    }
    if context.coordinator.muscle != muscle {
      context.coordinator.muscle = muscle
      view.select(muscle: muscle)
    }
  }
}
