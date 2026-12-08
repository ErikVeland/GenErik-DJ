import CTDJTransport
import Foundation

/// Maps the Transpose Stretch effect to a semitone offset and matches compatible deck keys.
public enum KeyShift {
    public static func semitones(for position: Double) -> Double? {
        let semitones = tdj_transpose_semitones(position)
        return semitones.isFinite ? semitones : nil
    }

    public static func position(for semitones: Double) -> Double? {
        let position = tdj_transpose_position(semitones)
        return position.isFinite ? position : nil
    }

    /// Returns the shortest semitone change when both keys have the same mode.
    public static func matchOffset(from source: MusicalKey, to target: MusicalKey) -> Int? {
        guard source.mode == target.mode else { return nil }
        let upward = (target.tonic - source.tonic + 12) % 12
        return upward > 6 ? upward - 12 : upward
    }
}
