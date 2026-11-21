import 'package:material_ui/material_ui.dart';

import 'theme.dart';
import 'turkish_case.dart';

/// One choice of a [SegmentedToggle].
typedef ToggleOption<T> = ({T value, String label, Key key});

const _touchHeight = 48.0;
const _visualInset = 7.0;
const _borderWidth = 2.0;

/// Copper-outlined two-or-more way switch: the selected option is filled.
///
/// The drawn box is 34 dp tall, every option is a 48 dp touch target.
class SegmentedToggle<T> extends StatelessWidget {
  /// Creates the toggle.
  const SegmentedToggle({
    required this.options,
    required this.selected,
    required this.onSelect,
    super.key,
  });

  /// Options in display order; labels are Title Case, shown in capitals.
  final List<ToggleOption<T>> options;

  /// The selected value.
  final T selected;

  /// Called with the tapped option's value.
  final ValueChanged<T> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = TunerColors.of(context);
    final ink = Theme.of(context).colorScheme.surface;
    return Stack(
      children: [
        Positioned.fill(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: _visualInset),
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: colors.copper, width: _borderWidth),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (index, option) in options.indexed)
              Semantics(
                button: true,
                selected: option.value == selected,
                label: option.label,
                excludeSemantics: true,
                child: GestureDetector(
                  key: option.key,
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onSelect(option.value),
                  child: SizedBox(
                    height: _touchHeight,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        index == 0 ? _borderWidth : 0,
                        _visualInset + _borderWidth,
                        index == options.length - 1 ? _borderWidth : 0,
                        _visualInset + _borderWidth,
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: option.value == selected
                              ? colors.copper
                              : null,
                          borderRadius: BorderRadius.horizontal(
                            left: Radius.circular(index == 0 ? 2 : 0),
                            right: Radius.circular(
                              index == options.length - 1 ? 2 : 0,
                            ),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          child: Text(
                            turkishUpper(option.label),
                            style: tunerText(
                              size: 14,
                              weight: 800,
                              width: 110,
                              spacingEm: 0.1,
                              height: 1,
                              color: option.value == selected
                                  ? ink
                                  : colors.copper,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
