import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/entities/entitlement.dart';
import '../domain/entities/saz_settings.dart';
import '../domain/entities/tuning.dart';
import '../domain/services/screen_awake_policy.dart';
import '../domain/services/string_matcher.dart';
import 'ad_slot.dart';
import 'instrument_headstock.dart';
import 'mascot/karamuk.dart';
import 'needle_gauge.dart';
import 'paywall_sheet.dart';
import 'permission_view.dart';
import 'providers.dart';
import 'sap_sheet.dart';
import 'segmented_toggle.dart';
import 'status_panel.dart';
import 'theme.dart';
import 'tuner_notifier.dart';
import 'tuner_state.dart';
import 'tuning_picker.dart';
import 'turkish_case.dart';

const _sidePadding = 20.0;
const _topBarHeight = 48.0;
const _chipsGap = 10.0;

/// The tuner is a fixed-height instrument screen: cap system text scaling so
/// the chips, the toggles and the top bar keep fitting at 320 dp.
const _maxTextScale = 1.15;
const _chipPaddingVertical = 6.0;

/// Sap chip: toggle row height (the touch target) and its side inset.
const _sapToggleHeight = 48.0;
const _sapToggleInset = 8.0;
const _chipsHeight = 57.0;

/// Taller row for baglama: the Sap chip holds a 48 dp toggle under its label.
const _chipsHeightBaglama = 64.0;
const _stageHeight = 209.0;
const _gaugeGap = 8.0;
const _minHeadHeight = 300.0;
const _noteSize = 160.0;
const _noteLineHeight = 0.96;
const _shadowPerCent = 0.6;
const _maxShadow = 12.0;
const _shadowSettle = Duration(milliseconds: 120);

/// The cat's left air in its art box: it sits a little left of the padding.
const _catShift = -6.0;

/// The tuner: instrument switch, note and cents, ruler and headstock.
///
/// Renders every [TunerState]; listening stops while the app is paused.
class TunerScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const TunerScreen({super.key});

  @override
  ConsumerState<TunerScreen> createState() => _TunerScreenState();
}

class _TunerScreenState extends ConsumerState<TunerScreen> {
  late final AppLifecycleListener _lifecycle;
  late final ScreenAwakePolicy _screenAwake;

  /// True after the app was hidden or paused: only then does a resume need a
  /// fresh session. Short interruptions (notification shade, permission
  /// dialog) go inactive -> resumed and must not reset the tuner.
  bool _wasHidden = false;

  TunerNotifier get _notifier => ref.read(tunerProvider.notifier);

  @override
  void initState() {
    super.initState();
    _screenAwake = ref.read(screenAwakePolicyProvider);
    unawaited(_screenAwake.keepAwake());
    _lifecycle = AppLifecycleListener(
      // Hidden always precedes paused, so releasing here covers both.
      onHide: () {
        _wasHidden = true;
        unawaited(_screenAwake.release());
      },
      onPause: () {
        _wasHidden = true;
        _notifier.stopListening();
      },
      onResume: () {
        if (!_wasHidden) return;
        _wasHidden = false;
        unawaited(_screenAwake.keepAwake());
        _notifier.start();
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _notifier.start();
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    unawaited(_screenAwake.release());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(tunerProvider);
    return Scaffold(
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light.copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: Theme.of(context).colorScheme.surface,
        ),
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: switch (state) {
                  PermissionRequired(:final permanentlyDenied) =>
                    PermissionView(
                      permanentlyDenied: permanentlyDenied,
                      onRetry: () => _notifier.start(),
                      onOpenSettings: () => ref
                          .read(micPermissionRepositoryProvider)
                          .openSettings(),
                    ),
                  MicUnavailable() => StatusPanel(
                    title: 'Mikrofon Açılamadı',
                    message:
                        'Ses kaynağı başlatılamadı. Başka bir uygulama mikrofonu '
                        'kullanıyor olabilir.',
                    action: (
                      label: 'Yeniden Dene',
                      onPressed: () => _notifier.start(),
                      key: const Key('mic-retry'),
                    ),
                  ),
                  Listening() => _TunerBody(
                    view: _TunerView.listening(state),
                    notifier: _notifier,
                  ),
                  Detected() => _TunerBody(
                    view: _TunerView.detected(state),
                    notifier: _notifier,
                  ),
                },
              ),
              // Its own row under the tuner, never over the needle.
              AdSlot(
                entitlement: switch (state) {
                  Listening(:final entitlement) => entitlement,
                  Detected(:final entitlement) => entitlement,
                  _ => null,
                },
                builder: ref.watch(bannerBuilderProvider),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The parts of a Listening or Detected state the body needs.
class _TunerView {
  _TunerView.listening(Listening state)
    : tuning = state.tuning,
      manualIndex = state.manualStringIndex,
      doneIndices = state.doneIndices,
      saz = state.sazSettings,
      entitlement = state.entitlement,
      frequency = null,
      match = null,
      stale = false;

  _TunerView.detected(Detected state)
    : tuning = state.tuning,
      manualIndex = state.manualStringIndex,
      doneIndices = state.doneIndices,
      saz = state.sazSettings,
      entitlement = state.entitlement,
      frequency = state.frequency,
      match = state.match,
      stale = state.stale;

  final Tuning tuning;
  final int? manualIndex;
  final Set<int> doneIndices;
  final SazSettings saz;
  final Entitlement entitlement;
  final double? frequency;
  final MatchResult? match;

  /// The reading is a held one: the pitch is already gone.
  final bool stale;
}

class _TunerBody extends StatelessWidget {
  const _TunerBody({required this.view, required this.notifier});

  final _TunerView view;
  final TunerNotifier notifier;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: _maxTextScale,
    child: Builder(builder: _buildContent),
  );

  Widget _buildContent(BuildContext context) {
    final match = view.match;
    final isBaglama = view.tuning.instrument == Instrument.baglama;
    return LayoutBuilder(
      builder: (context, constraints) {
        final fixed =
            _topBarHeight +
            _chipsGap +
            (isBaglama ? _chipsHeightBaglama : _chipsHeight) +
            _stageHeight +
            _gaugeGap +
            needleGaugeHeight;
        final headHeight = math.max(
          _minHeadHeight,
          constraints.maxHeight - fixed - 6,
        );
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(_sidePadding, 6, _sidePadding, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _TopBar(
                instrument: view.tuning.instrument,
                onSelect: notifier.selectInstrument,
              ),
              const SizedBox(height: _chipsGap),
              SizedBox(
                height: isBaglama ? _chipsHeightBaglama : _chipsHeight,
                child: Row(
                  spacing: _chipsGap,
                  children: [
                    Expanded(
                      child: _Chip(
                        key: const Key('tuning-chip'),
                        caption: isBaglama ? 'Düzen' : 'Akort',
                        value: view.tuning.name,
                        onTap: () => TuningPicker.show(
                          context,
                          instrument: view.tuning.instrument,
                          currentTuningId: view.tuning.id,
                          entitlement: view.entitlement,
                          onSelect: (tuning) async {
                            final result = await notifier.selectTuning(tuning);
                            if (result == SelectTuningResult.locked &&
                                context.mounted) {
                              await PaywallSheet.show(context);
                            }
                          },
                        ),
                      ),
                    ),
                    if (isBaglama)
                      Expanded(
                        child: _SapChip(
                          saz: view.saz,
                          onSelect: notifier.selectSazSize,
                          onOpenSheet: () => SapSheet.show(context),
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(
                height: _stageHeight,
                child: _Stage(view: view),
              ),
              const SizedBox(height: _gaugeGap),
              _Fade(
                key: const Key('fade-needle'),
                stale: view.stale,
                child: NeedleGauge(
                  cents: match?.cents,
                  inTune: match?.isInTune ?? false,
                ),
              ),
              SizedBox(
                height: headHeight,
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: InstrumentHeadstock(
                    tuning: view.tuning,
                    detectedIndex: match?.stringIndex,
                    lockedIndex: view.manualIndex,
                    doneIndices: view.doneIndices,
                    detectedInTune: match?.isInTune ?? false,
                    sazSize: isBaglama ? view.saz.size : null,
                    onTapString: (course) => course == view.manualIndex
                        ? notifier.clearString()
                        : notifier.selectString(course),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.instrument, required this.onSelect});

  final Instrument instrument;
  final ValueChanged<Instrument> onSelect;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: _topBarHeight,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: SizedBox(
              width: karamukWidth + _catShift,
              height: _topBarHeight,
              child: OverflowBox(
                alignment: Alignment.centerLeft,
                maxWidth: karamukWidth,
                maxHeight: karamukHeight,
                child: Transform.translate(
                  offset: const Offset(_catShift, 0),
                  child: const Karamuk(),
                ),
              ),
            ),
          ),
        ),
        SegmentedToggle<Instrument>(
          options: const [
            (
              value: Instrument.guitar,
              label: 'Gitar',
              key: Key('instrument-guitar'),
            ),
            (
              value: Instrument.baglama,
              label: 'Bağlama',
              key: Key('instrument-baglama'),
            ),
          ],
          selected: instrument,
          onSelect: (next) {
            if (next != instrument) onSelect(next);
          },
        ),
      ],
    ),
  );
}

/// Sap chip: a one-tap Uzun | Kısa switch under a small label. Tapping
/// anywhere else on the chip opens the sheet with the semitone stepper.
class _SapChip extends StatelessWidget {
  const _SapChip({
    required this.saz,
    required this.onSelect,
    required this.onOpenSheet,
  });

  final SazSettings saz;
  final ValueChanged<SazSize> onSelect;
  final VoidCallback onOpenSheet;

  @override
  Widget build(BuildContext context) {
    final colors = TunerColors.of(context);
    final offset = saz.totalOffset;
    final suffix = offset == 0
        ? ''
        : offset > 0
        ? ' · +$offset'
        : ' · −${-offset}';
    return GestureDetector(
      key: const Key('sap-chip'),
      behavior: HitTestBehavior.opaque,
      onTap: onOpenSheet,
      child: Container(
        decoration: BoxDecoration(
          color: colors.surfaceRaised,
          border: Border.all(color: colors.border, width: 2),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Stack(
          children: [
            Positioned(
              left: 10,
              top: 4,
              child: Semantics(
                button: true,
                label: 'Sap ayarı',
                onTap: onOpenSheet,
                excludeSemantics: true,
                child: CustomPaint(
                  key: const Key('sap-underline'),
                  painter: _DashedUnderline(colors.copperDeep),
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 5,
                      children: [
                        Text(
                          key: const Key('sap-label'),
                          turkishUpper('Sap$suffix'),
                          style: tunerText(
                            size: 11,
                            weight: 600,
                            width: 110,
                            spacingEm: 0.16,
                            height: 1,
                            color: colors.muted,
                          ),
                        ),
                        CustomPaint(
                          key: const Key('sap-chevron'),
                          size: const Size.square(10),
                          painter: _Chevron(colors.copperLight),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: _sapToggleInset,
              right: _sapToggleInset,
              bottom: 0,
              height: _sapToggleHeight,
              child: SegmentedToggle<SazSize>(
                subtle: true,
                options: const [
                  (
                    value: SazSize.uzunSap,
                    label: 'Uzun',
                    key: Key('sap-toggle-uzunSap'),
                  ),
                  (
                    value: SazSize.kisaSap,
                    label: 'Kısa',
                    key: Key('sap-toggle-kisaSap'),
                  ),
                ],
                selected: saz.size,
                onSelect: (next) {
                  if (next != saz.size) onSelect(next);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 1 px dashed line under its child: marks the Sap label as openable.
class _DashedUnderline extends CustomPainter {
  const _DashedUnderline(this.color);

  final Color color;

  static const _dash = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    final y = size.height - 0.5;
    for (var x = 0.0; x < size.width; x += _dash * 2) {
      canvas.drawLine(
        Offset(x, y),
        Offset(math.min(x + _dash, size.width), y),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DashedUnderline oldDelegate) =>
      oldDelegate.color != color;
}

/// Small down chevron (10 x 10 design box, 2 px stroke).
class _Chevron extends CustomPainter {
  const _Chevron(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      Path()
        ..moveTo(1.5, 3.5)
        ..lineTo(5, 7)
        ..lineTo(8.5, 3.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_Chevron oldDelegate) => oldDelegate.color != color;
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.caption,
    required this.value,
    required this.onTap,
    super.key,
  });

  final String caption;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = TunerColors.of(context);
    return Semantics(
      button: true,
      label: '$caption: $value',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: _chipPaddingVertical,
          ),
          decoration: BoxDecoration(
            color: colors.surfaceRaised,
            border: Border.all(color: colors.border, width: 2),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                turkishUpper(caption),
                style: tunerText(
                  size: 11,
                  weight: 600,
                  width: 110,
                  spacingEm: 0.16,
                  height: 1,
                  color: colors.muted,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tunerText(
                  size: 18,
                  weight: 800,
                  width: 90,
                  spacingEm: 0.05,
                  height: 1,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Note, frequency, cents and verdict. Fixed height: nothing reflows.
class _Stage extends StatelessWidget {
  const _Stage({required this.view});

  final _TunerView view;

  @override
  Widget build(BuildContext context) {
    final colors = TunerColors.of(context);
    final match = view.match;
    final frequency = view.frequency;
    final locked = view.manualIndex != null;
    final isBaglama = view.tuning.instrument == Instrument.baglama;
    final inTune = match?.isInTune ?? false;

    String? note;
    String? noteAndHz;
    String? cents;
    if (match != null && frequency != null) {
      final string = view.tuning.strings[match.stringIndex];
      note = isBaglama
          ? turkishUpper(string.label.split(' (').first)
          : string.label.replaceAll(RegExp(r'\d+$'), '');
      final soundingName = isBaglama ? string.note.name : string.label;
      noteAndHz =
          '$soundingName · ${frequency.toStringAsFixed(1).replaceAll('.', ',')} Hz';
      cents = _formatCents(match.cents);
    }
    final verdictColor = inTune ? colors.inTune : colors.warning;

    return Stack(
      children: [
        Positioned(right: 2, top: 12, child: _ModeBadge(locked: locked)),
        Column(
          children: [
            const SizedBox(height: 6),
            SizedBox(
              height: _noteSize * _noteLineHeight,
              child: note == null
                  ? null
                  : _Fade(
                      key: const Key('fade-note'),
                      stale: view.stale,
                      child: _NoteLetters(
                        note: note,
                        cents: match!.cents,
                        inTune: inTune,
                      ),
                    ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 20,
              child: noteAndHz == null
                  ? null
                  : _Fade(
                      key: const Key('fade-readout'),
                      stale: view.stale,
                      child: _ReadoutRow(noteAndHz: noteAndHz, cents: cents!),
                    ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 13,
              child: _Fade(
                key: const Key('fade-verdict'),
                stale: view.stale,
                child: Center(
                  child: Text(
                    key: const Key('verdict'),
                    match == null
                        ? turkishUpper('Dinleniyor…')
                        : turkishUpper(_verdict(match)),
                    style: tunerText(
                      size: 13,
                      weight: 800,
                      width: 115,
                      spacingEm: 0.2,
                      height: 1,
                      color: match == null ? colors.muted : verdictColor,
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

  static String _verdict(MatchResult match) {
    if (match.isInTune) return 'Akorda ✓ · sıradaki tele geç';
    return match.cents > 0 ? 'Tiz · biraz gevşet' : 'Pes · biraz sık';
  }

  static String _formatCents(double cents) {
    final rounded = cents.round();
    if (rounded == 0) return '0 cent';
    return rounded > 0 ? '+$rounded cent' : '−${-rounded} cent';
  }
}

class _ModeBadge extends StatelessWidget {
  const _ModeBadge({required this.locked});

  final bool locked;

  @override
  Widget build(BuildContext context) {
    final colors = TunerColors.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: colors.copperLight,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 7),
        Text(
          key: const Key('mode-badge'),
          locked ? 'KİLİTLİ' : 'OTO',
          style: tunerText(
            size: 12,
            weight: 800,
            width: 112,
            spacingEm: 0.2,
            height: 1,
            color: colors.copperLight,
          ),
        ),
      ],
    );
  }
}

/// The big gilded note; its drop shadow is the pitch error.
class _NoteLetters extends StatelessWidget {
  const _NoteLetters({
    required this.note,
    required this.cents,
    required this.inTune,
  });

  final String note;
  final double cents;
  final bool inTune;

  @override
  Widget build(BuildContext context) {
    final colors = TunerColors.of(context);
    final targetShadow = inTune
        ? 0.0
        : (cents * _shadowPerCent).clamp(-_maxShadow, _maxShadow);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: targetShadow),
      duration: _shadowSettle,
      builder: (context, shadow, _) => FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          key: const Key('note'),
          note,
          style:
              tunerText(
                size: _noteSize,
                weight: 900,
                width: 62,
                spacingEm: 0.07,
                height: _noteLineHeight,
                color: inTune ? colors.inTune : colors.copperLight,
              ).copyWith(
                shadows: [
                  Shadow(
                    color: colors.copperDeep,
                    offset: Offset(shadow, shadow.abs()),
                  ),
                ],
              ),
        ),
      ),
    );
  }
}

class _ReadoutRow extends StatelessWidget {
  const _ReadoutRow({required this.noteAndHz, required this.cents});

  final String noteAndHz;
  final String cents;

  static const _noteCellWidth = 142.0;
  static const _centsCellWidth = 92.0;

  @override
  Widget build(BuildContext context) {
    final colors = TunerColors.of(context);
    final style = tunerText(
      size: 20,
      weight: 700,
      width: 90,
      spacingEm: 0.07,
      height: 1,
      tabularFigures: true,
      color: Theme.of(context).colorScheme.onSurface,
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: 18,
      children: [
        SizedBox(
          width: _noteCellWidth,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(key: const Key('note-hz'), noteAndHz, style: style),
          ),
        ),
        Text('|', style: style.copyWith(color: colors.muted)),
        SizedBox(
          width: _centsCellWidth,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(key: const Key('cents'), cents, style: style),
          ),
        ),
      ],
    );
  }
}

/// Fades a live reading to [TunerColors.staleOpacity] while it is held.
class _Fade extends StatelessWidget {
  const _Fade({required this.stale, required this.child, super.key});

  final bool stale;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: stale ? TunerColors.of(context).staleOpacity : 1,
    duration: tunerFadeDuration,
    child: child,
  );
}
