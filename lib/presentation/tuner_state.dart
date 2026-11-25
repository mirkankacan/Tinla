import '../domain/entities/entitlement.dart';
import '../domain/entities/saz_settings.dart';
import '../domain/entities/tuning.dart';
import '../domain/services/string_matcher.dart';

/// What the tuner screen shows.
sealed class TunerState {
  const TunerState();
}

/// The microphone permission is missing.
class PermissionRequired extends TunerState {
  const PermissionRequired({required this.permanentlyDenied});

  /// True when only the system settings can grant the permission.
  final bool permanentlyDenied;
}

/// The microphone stream failed, for example the device refused the audio source.
class MicUnavailable extends TunerState {
  const MicUnavailable({required this.error});

  /// The error the audio input or the detector reported.
  final Object error;
}

/// Listening, but no usable pitch right now.
class Listening extends TunerState {
  const Listening({
    required this.tuning,
    required this.manualStringIndex,
    required this.doneIndices,
    this.sazSettings = const SazSettings(),
    this.entitlement = Entitlement.free,
  });

  /// The effective tuning: transposed by the saz offset for baglama.
  final Tuning tuning;

  /// The locked string, or null for automatic matching.
  final int? manualStringIndex;

  /// Strings held in tune long enough to count as done.
  final Set<int> doneIndices;

  /// Current saz size and shift (used for baglama only).
  final SazSettings sazSettings;

  /// What the user may use.
  final Entitlement entitlement;
}

/// A pitch was detected and matched against the tuning.
class Detected extends TunerState {
  const Detected({
    required this.tuning,
    required this.manualStringIndex,
    required this.frequency,
    required this.match,
    required this.doneIndices,
    this.sazSettings = const SazSettings(),
    this.stale = false,
    this.entitlement = Entitlement.free,
  });

  /// The effective tuning: transposed by the saz offset for baglama.
  final Tuning tuning;

  /// The locked string, or null for automatic matching.
  final int? manualStringIndex;

  /// True while the last reading is only held on screen after the pitch was
  /// lost: it is old, no new sound backs it.
  final bool stale;

  /// The smoothed frequency in Hz.
  final double frequency;

  /// The match of [frequency] against [tuning].
  final MatchResult match;

  /// Strings held in tune long enough to count as done.
  final Set<int> doneIndices;

  /// Current saz size and shift (used for baglama only).
  final SazSettings sazSettings;

  /// What the user may use.
  final Entitlement entitlement;
}
