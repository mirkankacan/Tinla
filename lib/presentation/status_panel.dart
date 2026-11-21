import 'package:material_ui/material_ui.dart';

import 'theme.dart';
import 'turkish_case.dart';

/// A button of a [StatusPanel].
typedef StatusPanelAction = ({String label, VoidCallback onPressed, Key key});

/// Full-screen message with one action, in the tuner's lettering.
///
/// Used where there is no tuner to show: missing microphone permission and a
/// microphone that cannot be opened.
class StatusPanel extends StatelessWidget {
  /// Creates the panel.
  const StatusPanel({
    required this.title,
    required this.message,
    required this.action,
    this.detail,
    super.key,
  });

  /// Short Title Case heading, shown in capitals.
  final String title;

  /// One or two sentences saying what happened and what to do.
  final String message;

  /// Optional small line under the message, for example the failure kind.
  final String? detail;

  /// The single button.
  final StatusPanelAction action;

  @override
  Widget build(BuildContext context) {
    final colors = TunerColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 350),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                turkishUpper(title),
                style: tunerText(
                  size: 44,
                  weight: 900,
                  width: 62,
                  spacingEm: 0.04,
                  height: 0.96,
                  color: colors.copperLight,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                message,
                style: tunerText(
                  size: 16,
                  weight: 500,
                  height: 1.4,
                  color: scheme.onSurface,
                ),
              ),
              if (detail != null) ...[
                const SizedBox(height: 10),
                Text(
                  detail!,
                  style: tunerText(
                    size: 13,
                    weight: 600,
                    width: 110,
                    spacingEm: 0.04,
                    color: colors.muted,
                  ),
                ),
              ],
              const SizedBox(height: 28),
              GestureDetector(
                key: action.key,
                behavior: HitTestBehavior.opaque,
                onTap: action.onPressed,
                child: Semantics(
                  button: true,
                  label: action.label,
                  excludeSemantics: true,
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 52),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: colors.copper,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      turkishUpper(action.label),
                      style: tunerText(
                        size: 14,
                        weight: 800,
                        width: 110,
                        spacingEm: 0.1,
                        height: 1,
                        color: scheme.surface,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
