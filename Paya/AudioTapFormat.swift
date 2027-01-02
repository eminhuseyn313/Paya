import Foundation

/// Jan 2 2027 (Emin: "It has been 10 times that I've crashed when I log from lock screen and enter add set").
/// TestFlight crashes at 4:04, 4:12 and 4:15 PM (build 1016) were all the same: after a set is ticked,
/// "AirPods asks reps" starts the microphone, and AVAudioEngine.installTap threw an Objective-C exception
/// (SIGABRT) because the microphone format it was given was stale (the audio route had changed since the
/// engine was made, e.g. the voice coach speaking or AirPods switching) or empty (no microphone yet).
/// Swift can't catch that exception, so the format is checked before every tap. Pure, tested in
/// tools/crash_logic_test.
enum AudioTapFormat {
    /// A tap needs a real format: a positive, finite sample rate and at least one channel.
    nonisolated static func isValid(sampleRate: Double, channels: UInt32) -> Bool {
        sampleRate.isFinite && sampleRate >= 8_000 && sampleRate <= 384_000 && channels >= 1 && channels <= 16
    }

    /// The tap format must match the microphone hardware now. A mismatch is the classic installTap crash.
    nonisolated static func matchesHardware(tapSampleRate: Double, hardwareSampleRate: Double) -> Bool {
        isValid(sampleRate: tapSampleRate, channels: 1) && abs(tapSampleRate - hardwareSampleRate) < 1
    }

    /// One microphone start at a time: a second ask while the first is still starting must wait, not tap twice.
    nonisolated static func mayStart(isRecording: Bool, isStarting: Bool) -> Bool { !isRecording && !isStarting }
}
