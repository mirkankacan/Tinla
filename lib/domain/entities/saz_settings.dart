import 'tuning.dart';

/// The saz size and the per-size semitone shift chosen by the user.
class SazSettings {
  const SazSettings({this.size = SazSize.uzunSap, this.userShift = const {}});

  /// The selected saz size.
  final SazSize size;

  /// Semitone adjustment the user applied, per size.
  final Map<SazSize, int> userShift;

  /// Semitones added to a baglama tuning: the size default plus the shift of that size.
  int get totalOffset => size.defaultOffsetSemitones + (userShift[size] ?? 0);

  /// Copy with a different [size].
  SazSettings withSize(SazSize size) =>
      SazSettings(size: size, userShift: userShift);

  /// Copy whose shift for the current size grew by [deltaSemitones].
  SazSettings shiftedBy(int deltaSemitones) => SazSettings(
    size: size,
    userShift: Map.unmodifiable({
      ...userShift,
      size: (userShift[size] ?? 0) + deltaSemitones,
    }),
  );
}
