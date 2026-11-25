import '../entities/entitlement.dart';
import '../entities/tuning.dart';
import '../tunings.dart';

/// Whether [entitlement] may use [tuning]: pro everything, free the free set.
bool isTuningAvailable(Tuning tuning, Entitlement entitlement) =>
    entitlement == Entitlement.pro || tuning.isFree;

/// [wanted] if [entitlement] allows it, else the default tuning of its
/// instrument.
Tuning resolveAvailable(Tuning wanted, Entitlement entitlement) =>
    isTuningAvailable(wanted, entitlement)
    ? wanted
    : defaultTuningFor(wanted.instrument);
