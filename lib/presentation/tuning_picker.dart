import 'package:material_ui/material_ui.dart';

import '../domain/entities/entitlement.dart';
import '../domain/entities/tuning.dart';
import '../domain/services/tier_policy.dart';
import '../domain/tunings.dart';
import 'theme.dart';
import 'turkish_case.dart';

const _rowHeight = 60.0;

/// Bottom sheet that lists the tunings of one instrument.
///
/// The current tuning is marked by id. Rows report the BASE tuning from the
/// catalogue, never a saz-transposed one.
class TuningPicker extends StatelessWidget {
  /// Creates the sheet content; use [show] to present it.
  const TuningPicker({
    required this.instrument,
    required this.currentTuningId,
    required this.entitlement,
    required this.onSelect,
    super.key,
  });

  /// Whose tunings are listed.
  final Instrument instrument;

  /// Id of the tuning in use.
  final String currentTuningId;

  /// Decides which rows carry a Pro lock.
  final Entitlement entitlement;

  /// Called with the chosen catalogue tuning, locked ones included: the
  /// caller opens the paywall.
  final ValueChanged<Tuning> onSelect;

  /// Opens the picker as a modal bottom sheet.
  static Future<void> show(
    BuildContext context, {
    required Instrument instrument,
    required String currentTuningId,
    required Entitlement entitlement,
    required ValueChanged<Tuning> onSelect,
  }) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => TuningPicker(
      instrument: instrument,
      currentTuningId: currentTuningId,
      entitlement: entitlement,
      onSelect: (tuning) {
        Navigator.of(sheetContext).pop();
        onSelect(tuning);
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final colors = TunerColors.of(context);
    final title = instrument == Instrument.guitar ? 'Akort' : 'Düzen';
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            turkishUpper(title),
            style: tunerText(
              size: 12,
              weight: 700,
              width: 112,
              spacingEm: 0.24,
              color: colors.muted,
            ),
          ),
          const SizedBox(height: 12),
          for (final tuning in tuningsFor(instrument))
            _TuningRow(
              tuning: tuning,
              isCurrent: tuning.id == currentTuningId,
              isLocked: !isTuningAvailable(tuning, entitlement),
              onTap: () => onSelect(tuning),
            ),
        ],
      ),
    );
  }
}

class _TuningRow extends StatelessWidget {
  const _TuningRow({
    required this.tuning,
    required this.isCurrent,
    required this.isLocked,
    required this.onTap,
  });

  final Tuning tuning;
  final bool isCurrent;
  final bool isLocked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = TunerColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final notes = tuning.instrument == Instrument.guitar
        ? tuning.strings.map((string) => string.label)
        : tuning.strings.map((string) => string.label.split(' (').first);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        button: true,
        selected: isCurrent,
        child: GestureDetector(
          key: Key('tuning-${tuning.id}'),
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: _rowHeight),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: isCurrent ? colors.surfaceRaised : null,
              border: Border.all(
                color: isCurrent ? colors.copper : colors.border,
                width: 2,
              ),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tuning.name,
                        style: tunerText(
                          size: 18,
                          weight: 800,
                          width: 90,
                          spacingEm: 0.05,
                          height: 1.1,
                          color: isCurrent
                              ? colors.copperLight
                              : scheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        notes.join('  '),
                        style: tunerText(
                          size: 13,
                          weight: 600,
                          width: 100,
                          spacingEm: 0.06,
                          height: 1.1,
                          color: colors.muted,
                          tabularFigures: true,
                        ),
                      ),
                    ],
                  ),
                ),
                if (isLocked)
                  Icon(
                    Icons.lock_outline,
                    key: Key('tuning-locked-${tuning.id}'),
                    semanticLabel: 'Pro',
                    color: colors.muted,
                    size: 22,
                  ),
                if (isCurrent)
                  Icon(
                    Icons.check,
                    key: Key('tuning-current-${tuning.id}'),
                    color: colors.copperLight,
                    size: 24,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
