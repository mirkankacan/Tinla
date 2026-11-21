import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/entities/saz_settings.dart';
import '../domain/entities/tuning.dart';
import 'providers.dart';
import 'segmented_toggle.dart';
import 'theme.dart';
import 'tuner_state.dart';
import 'turkish_case.dart';

const _stepperSize = 52.0;

/// Bottom sheet with the saz size and a semitone stepper (baglama only).
class SapSheet extends ConsumerWidget {
  /// Creates the sheet content; use [show] to present it.
  const SapSheet({super.key});

  /// Opens the sheet as a modal bottom sheet.
  static Future<void> show(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    builder: (_) => const SapSheet(),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = TunerColors.of(context);
    final settings = switch (ref.watch(tunerProvider)) {
      Listening(:final sazSettings) => sazSettings,
      Detected(:final sazSettings) => sazSettings,
      _ => const SazSettings(),
    };
    final notifier = ref.read(tunerProvider.notifier);
    final shift = settings.userShift[settings.size] ?? 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            turkishUpper('Sap'),
            style: tunerText(
              size: 12,
              weight: 700,
              width: 112,
              spacingEm: 0.24,
              color: colors.muted,
            ),
          ),
          const SizedBox(height: 8),
          SegmentedToggle<SazSize>(
            options: [
              for (final size in SazSize.values)
                (
                  value: size,
                  label: size.label,
                  key: Key('sap-size-${size.name}'),
                ),
            ],
            selected: settings.size,
            onSelect: notifier.selectSazSize,
          ),
          const SizedBox(height: 20),
          Text(
            turkishUpper('Yarım Ses Ayarı'),
            style: tunerText(
              size: 12,
              weight: 700,
              width: 112,
              spacingEm: 0.24,
              color: colors.muted,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _StepperButton(
                key: const Key('sap-minus'),
                icon: Icons.remove,
                label: 'Bir yarım ses aşağı',
                onTap: () => notifier.shiftSaz(-1),
              ),
              Expanded(
                child: Text(
                  _signed(shift),
                  textAlign: TextAlign.center,
                  style: tunerText(
                    size: 34,
                    weight: 900,
                    width: 75,
                    tabularFigures: true,
                    color: colors.copperLight,
                  ),
                ),
              ),
              _StepperButton(
                key: const Key('sap-plus'),
                icon: Icons.add,
                label: 'Bir yarım ses yukarı',
                onTap: () => notifier.shiftSaz(1),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _signed(int value) => switch (value) {
    > 0 => '+$value',
    < 0 => '−${-value}',
    _ => '0',
  };
}

class _StepperButton extends StatelessWidget {
  const _StepperButton({
    required this.icon,
    required this.label,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = TunerColors.of(context);
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: _stepperSize,
          height: _stepperSize,
          decoration: BoxDecoration(
            border: Border.all(color: colors.copper, width: 2),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Icon(icon, color: colors.copper, size: 26),
        ),
      ),
    );
  }
}
