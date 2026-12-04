import 'dart:ui' show SemanticsAction, Tristate;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tinla/domain/entities/saz_settings.dart';
import 'package:tinla/domain/entities/tuning.dart';
import 'package:tinla/domain/tunings.dart';
import 'package:tinla/presentation/instrument_headstock.dart';
import 'package:tinla/presentation/mascot/karamuk.dart';
import 'package:tinla/presentation/mascot/mascot_painter.dart';
import 'package:tinla/presentation/needle_gauge.dart';
import 'package:tinla/presentation/providers.dart';
import 'package:tinla/presentation/theme.dart';
import 'package:tinla/presentation/tuner_screen.dart';
import 'package:tinla/presentation/tuner_state.dart';
import 'package:tinla/presentation/turkish_case.dart';

import '../support/fake_tuner_notifier.dart';

const _colors = TunerColors.standard;

final _guitar = standardTuning;
final _baglama = defaultTuningFor(Instrument.baglama);

Listening _listening(
  Tuning tuning, {
  int? manual,
  Set<int> done = const {},
  SazSettings saz = const SazSettings(),
}) => Listening(
  tuning: tuning,
  manualStringIndex: manual,
  doneIndices: done,
  sazSettings: saz,
);

Future<
  ({
    FakeTunerNotifier notifier,
    FakeMicPermissionRepository permission,
    FakeScreenAwakePolicy awake,
  })
>
_pump(WidgetTester tester, TunerState state) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final notifier = FakeTunerNotifier(state);
  final permission = FakeMicPermissionRepository();
  final awake = FakeScreenAwakePolicy();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        noAdBanner,
        tunerProvider.overrideWith(() => notifier),
        micPermissionRepositoryProvider.overrideWithValue(permission),
        screenAwakePolicyProvider.overrideWithValue(awake),
      ],
      child: MaterialApp(theme: buildTunerTheme(), home: const TunerScreen()),
    ),
  );
  await tester.pump();
  return (notifier: notifier, permission: permission, awake: awake);
}

Text _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key)));

/// Builds the pending frame, then lets every implicit animation finish.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void _expectTouchTarget(WidgetTester tester, Finder finder) {
  final size = tester.getSize(finder);
  expect(size.width, greaterThanOrEqualTo(48), reason: '$finder width');
  expect(size.height, greaterThanOrEqualTo(48), reason: '$finder height');
}

Set<int> headstockDone(WidgetTester tester) => tester
    .widget<InstrumentHeadstock>(find.byType(InstrumentHeadstock))
    .doneIndices;

void main() {
  setUpAll(loadTunerFont);

  group('listening', () {
    testWidgets('shows the listening hint and no note', (tester) async {
      await _pump(tester, _listening(_guitar));
      expect(find.text(turkishUpper('Dinleniyor…')), findsOneWidget);
      expect(find.byKey(const Key('note')), findsNothing);
      expect(find.byKey(const Key('note-hz')), findsNothing);
      expect(find.byKey(const Key('cents')), findsNothing);
      expect(
        tester.widget<NeedleGauge>(find.byType(NeedleGauge)).cents,
        isNull,
      );
    });

    testWidgets('starts the notifier once on first show', (tester) async {
      final fake = await _pump(tester, _listening(_guitar));
      expect(fake.notifier.calls, ['start']);
    });
  });

  group('stale (held) reading', () {
    AnimatedOpacity fade(WidgetTester tester, String key) =>
        tester.widget<AnimatedOpacity>(
          find.descendant(
            of: find.byKey(Key(key)),
            matching: find.byType(AnimatedOpacity),
          ),
        );
    const fadedParts = [
      'fade-note',
      'fade-readout',
      'fade-needle',
      'fade-verdict',
    ];

    testWidgets('live reading is fully opaque', (tester) async {
      await _pump(
        tester,
        detectedState(tuning: _guitar, stringIndex: 1, cents: 7),
      );
      for (final key in fadedParts) {
        expect(fade(tester, key).opacity, 1, reason: key);
      }
    });

    testWidgets('stale reading fades note, readout, needle and verdict', (
      tester,
    ) async {
      await _pump(
        tester,
        detectedState(tuning: _guitar, stringIndex: 1, cents: 7, stale: true),
      );
      for (final key in fadedParts) {
        expect(fade(tester, key).opacity, _colors.staleOpacity, reason: key);
        expect(fade(tester, key).opacity, lessThan(1));
      }
    });

    testWidgets('the fade uses the theme duration', (tester) async {
      await _pump(
        tester,
        detectedState(tuning: _guitar, stringIndex: 1, cents: 7, stale: true),
      );
      for (final key in fadedParts) {
        expect(fade(tester, key).duration, tunerFadeDuration, reason: key);
      }
      expect(tunerFadeDuration, const Duration(milliseconds: 120));
    });

    testWidgets('a stale in-tune reading stays green and is faded', (
      tester,
    ) async {
      await _pump(
        tester,
        detectedState(tuning: _guitar, stringIndex: 1, cents: 1, stale: true),
      );
      await _settle(tester);
      expect(_text(tester, 'note').style!.color, _colors.inTune);
      expect(_text(tester, 'verdict').style!.color, _colors.inTune);
      expect(fade(tester, 'fade-note').opacity, _colors.staleOpacity);
      expect(
        tester.widget<NeedleGauge>(find.byType(NeedleGauge)).inTune,
        isTrue,
      );
    });

    testWidgets('going live <-> stale animates over the theme duration', (
      tester,
    ) async {
      final fake = await _pump(
        tester,
        detectedState(tuning: _guitar, stringIndex: 1, cents: 7),
      );
      fake.notifier.emit(
        detectedState(tuning: _guitar, stringIndex: 1, cents: 7, stale: true),
      );
      await tester.pump();
      await tester.pump(tunerFadeDuration ~/ 2);
      final half = tester
          .widget<FadeTransition>(
            find.descendant(
              of: find.byKey(const Key('fade-note')),
              matching: find.byType(FadeTransition),
            ),
          )
          .opacity
          .value;
      expect(half, lessThan(1));
      expect(half, greaterThan(_colors.staleOpacity));
      await tester.pump(tunerFadeDuration);
      expect(
        tester
            .widget<FadeTransition>(
              find.descendant(
                of: find.byKey(const Key('fade-note')),
                matching: find.byType(FadeTransition),
              ),
            )
            .opacity
            .value,
        _colors.staleOpacity,
      );
    });

    testWidgets('the headstock and the mode badge are not faded', (
      tester,
    ) async {
      await _pump(
        tester,
        detectedState(
          tuning: _guitar,
          stringIndex: 1,
          cents: 7,
          stale: true,
          doneIndices: const {0},
        ),
      );
      expect(
        find.ancestor(
          of: find.byType(InstrumentHeadstock),
          matching: find.byType(AnimatedOpacity),
        ),
        findsNothing,
      );
      expect(
        find.ancestor(
          of: find.byKey(const Key('mode-badge')),
          matching: find.byType(AnimatedOpacity),
        ),
        findsNothing,
      );
      expect(headstockDone(tester), {0});
    });

    testWidgets('listening (no reading) is not faded', (tester) async {
      await _pump(tester, _listening(_guitar));
      expect(fade(tester, 'fade-verdict').opacity, 1);
    });
  });

  group('detected', () {
    testWidgets('shows note, frequency with one decimal and signed cents', (
      tester,
    ) async {
      await _pump(
        tester,
        detectedState(
          tuning: _guitar,
          stringIndex: 1,
          cents: 7.4,
          frequency: 110.04,
        ),
      );
      await _settle(tester);
      expect(_text(tester, 'note').data, 'A');
      expect(_text(tester, 'note-hz').data, 'A2 · 110,0 Hz');
      expect(_text(tester, 'cents').data, '+7 cent');
      expect(find.text(turkishUpper('Dinleniyor…')), findsNothing);
      final gauge = tester.widget<NeedleGauge>(find.byType(NeedleGauge));
      expect(gauge.cents, 7.4);
      expect(gauge.inTune, isFalse);
    });

    testWidgets('negative cents use the minus sign, zero has none', (
      tester,
    ) async {
      final fake = await _pump(
        tester,
        detectedState(tuning: _guitar, stringIndex: 1, cents: -12.2),
      );
      expect(_text(tester, 'cents').data, '−12 cent');
      fake.notifier.emit(
        detectedState(tuning: _guitar, stringIndex: 1, cents: -0.3),
      );
      await tester.pump();
      expect(_text(tester, 'cents').data, '0 cent');
    });

    testWidgets('out of tune: copper note, drop shadow leans with the error', (
      tester,
    ) async {
      final fake = await _pump(
        tester,
        detectedState(tuning: _guitar, stringIndex: 1, cents: 12),
      );
      await _settle(tester);
      final sharp = _text(tester, 'note').style!;
      expect(sharp.color, _colors.copperLight);
      expect(sharp.shadows!.single.color, _colors.copperDeep);
      expect(sharp.shadows!.single.offset.dx, greaterThan(0));
      expect(sharp.shadows!.single.offset.dy, greaterThan(0));
      expect(_text(tester, 'verdict').data, turkishUpper('Tiz · biraz gevşet'));
      expect(_text(tester, 'verdict').style!.color, _colors.warning);

      fake.notifier.emit(
        detectedState(tuning: _guitar, stringIndex: 1, cents: -12),
      );
      await _settle(tester);
      final flat = _text(tester, 'note').style!;
      expect(flat.shadows!.single.offset.dx, lessThan(0));
      expect(flat.shadows!.single.offset.dy, greaterThan(0));
      expect(_text(tester, 'verdict').data, turkishUpper('Pes · biraz sık'));
    });

    testWidgets('in tune: green note with zero shadow and the done verdict', (
      tester,
    ) async {
      await _pump(
        tester,
        detectedState(tuning: _guitar, stringIndex: 1, cents: 2),
      );
      await _settle(tester);
      final note = _text(tester, 'note').style!;
      expect(note.color, _colors.inTune);
      expect(
        note.shadows == null ||
            note.shadows!.every((shadow) => shadow.offset == Offset.zero),
        isTrue,
      );
      expect(
        _text(tester, 'verdict').data,
        turkishUpper('Akorda ✓ · sıradaki tele geç'),
      );
      expect(_text(tester, 'verdict').style!.color, _colors.inTune);
      final gauge = tester.widget<NeedleGauge>(find.byType(NeedleGauge));
      expect(gauge.inTune, isTrue);
    });

    testWidgets('the in-tune colour is read from the theme', (tester) async {
      final custom = TunerColors.standard.copyWith(
        inTune: const Color(0xFF123456),
      );
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            noAdBanner,
            tunerProvider.overrideWith(
              () => FakeTunerNotifier(
                detectedState(tuning: _guitar, stringIndex: 1, cents: 0),
              ),
            ),
          ],
          child: MaterialApp(
            theme: buildTunerTheme().copyWith(extensions: [custom]),
            home: const TunerScreen(),
          ),
        ),
      );
      await _settle(tester);
      expect(_text(tester, 'note').style!.color, const Color(0xFF123456));
    });
  });

  group('string selection', () {
    testWidgets('tapping a string locks it, tapping the locked one clears', (
      tester,
    ) async {
      final fake = await _pump(tester, _listening(_guitar));
      await tester.tap(find.byKey(const Key('peg-2')));
      expect(fake.notifier.calls.last, 'selectString(2)');
      fake.notifier.emit(_listening(_guitar, manual: 2));
      await tester.pump();
      await tester.tap(find.byKey(const Key('peg-2')));
      expect(fake.notifier.calls.last, 'clearString');
      await tester.tap(find.byKey(const Key('peg-3')));
      expect(fake.notifier.calls.last, 'selectString(3)');
    });

    testWidgets('mode badge reads OTO in auto and KİLİTLİ when locked', (
      tester,
    ) async {
      final fake = await _pump(tester, _listening(_guitar));
      expect(_text(tester, 'mode-badge').data, 'OTO');
      fake.notifier.emit(_listening(_guitar, manual: 1));
      await tester.pump();
      expect(_text(tester, 'mode-badge').data, 'KİLİTLİ');
    });

    testWidgets('bağlama band tap locks the course', (tester) async {
      final fake = await _pump(tester, _listening(_baglama));
      await tester.tap(find.byKey(const Key('band-1')));
      expect(fake.notifier.calls.last, 'selectString(1)');
    });
  });

  group('instrument toggle', () {
    testWidgets('Bağlama selects the bağlama instrument', (tester) async {
      final fake = await _pump(tester, _listening(_guitar));
      expect(find.text(turkishUpper('Gitar')), findsOneWidget);
      await tester.tap(find.text(turkishUpper('Bağlama')));
      expect(fake.notifier.calls.last, 'selectInstrument(baglama)');
    });

    testWidgets('Gitar selects guitar, the current instrument is a no-op', (
      tester,
    ) async {
      final fake = await _pump(tester, _listening(_baglama));
      await tester.tap(find.text(turkishUpper('Bağlama')));
      expect(fake.notifier.calls, ['start']);
      await tester.tap(find.text(turkishUpper('Gitar')));
      expect(fake.notifier.calls.last, 'selectInstrument(guitar)');
    });

    testWidgets('both segments are touch targets of at least 48 dp', (
      tester,
    ) async {
      await _pump(tester, _listening(_guitar));
      _expectTouchTarget(tester, find.byKey(const Key('instrument-guitar')));
      _expectTouchTarget(tester, find.byKey(const Key('instrument-baglama')));
    });
  });

  group('sap control', () {
    testWidgets('absent for guitar', (tester) async {
      await _pump(tester, _listening(_guitar));
      expect(find.byKey(const Key('sap-chip')), findsNothing);
      expect(find.byKey(const Key('sap-toggle-uzunSap')), findsNothing);
      expect(find.byKey(const Key('sap-plate')), findsNothing);
    });

    testWidgets('the toggle shows both sizes', (tester) async {
      await _pump(tester, _listening(_baglama));
      expect(find.text(turkishUpper('Uzun')), findsOneWidget);
      expect(find.text(turkishUpper('Kısa')), findsOneWidget);
    });

    testWidgets('one tap on the inactive size switches it', (tester) async {
      final fake = await _pump(tester, _listening(_baglama));
      await tester.tap(find.byKey(const Key('sap-toggle-kisaSap')));
      expect(fake.notifier.calls.last, 'selectSazSize(kisaSap)');
    });

    testWidgets('the other direction, and the active size is a no-op', (
      tester,
    ) async {
      final fake = await _pump(
        tester,
        _listening(_baglama, saz: const SazSettings(size: SazSize.kisaSap)),
      );
      await tester.tap(find.byKey(const Key('sap-toggle-kisaSap')));
      expect(fake.notifier.calls, ['start']);
      await tester.tap(find.byKey(const Key('sap-toggle-uzunSap')));
      expect(fake.notifier.calls.last, 'selectSazSize(uzunSap)');
    });

    testWidgets('toggle segments are touch targets of at least 48 dp', (
      tester,
    ) async {
      await _pump(tester, _listening(_baglama));
      _expectTouchTarget(tester, find.byKey(const Key('sap-toggle-uzunSap')));
      _expectTouchTarget(tester, find.byKey(const Key('sap-toggle-kisaSap')));
    });

    testWidgets('the label opens the sheet with the semitone stepper', (
      tester,
    ) async {
      final fake = await _pump(tester, _listening(_baglama));
      await tester.tap(find.byKey(const Key('sap-label')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sap-plus')));
      expect(fake.notifier.calls.last, 'shiftSaz(1)');
      await tester.tap(find.byKey(const Key('sap-minus')));
      expect(fake.notifier.calls.last, 'shiftSaz(-1)');
      await tester.tap(find.byKey(const Key('sap-size-kisaSap')));
      expect(fake.notifier.calls.last, 'selectSazSize(kisaSap)');
      _expectTouchTarget(tester, find.byKey(const Key('sap-plus')));
      _expectTouchTarget(tester, find.byKey(const Key('sap-minus')));
    });

    testWidgets('the label is a semantics button that opens the sheet', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _listening(_baglama));
      final node = tester.getSemantics(find.bySemanticsLabel('Sap ayarı'));
      // ignore: deprecated_member_use
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      tester.semantics.tap(find.semantics.byLabel('Sap ayarı'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sap-plus')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('the toggle exposes labels and the selected size', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _listening(_baglama));
      final uzun = tester.getSemantics(find.bySemanticsLabel('Uzun'));
      final kisa = tester.getSemantics(find.bySemanticsLabel('Kısa'));
      expect(uzun.flagsCollection.isSelected, Tristate.isTrue);
      expect(kisa.flagsCollection.isSelected, Tristate.isFalse);
      expect(uzun.flagsCollection.isButton, isTrue);
      expect(kisa.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      handle.dispose();
    });

    testWidgets('fits 320 dp at text scale 1.3 with a 48 dp toggle', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final notifier = FakeTunerNotifier(
        _listening(
          _baglama.transposedBy(5),
          saz: const SazSettings(size: SazSize.kisaSap),
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [noAdBanner, tunerProvider.overrideWith(() => notifier)],
          child: MaterialApp(
            theme: buildTunerTheme(),
            home: const TunerScreen(),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      _expectTouchTarget(tester, find.byKey(const Key('sap-toggle-uzunSap')));
      _expectTouchTarget(tester, find.byKey(const Key('sap-toggle-kisaSap')));
    });

    testWidgets('the label carries a chevron and a dashed underline', (
      tester,
    ) async {
      await _pump(tester, _listening(_baglama));
      expect(find.byKey(const Key('sap-chevron')), findsOneWidget);
      expect(find.byKey(const Key('sap-underline')), findsOneWidget);
    });

    testWidgets('the label shows the offset only when there is one', (
      tester,
    ) async {
      final fake = await _pump(tester, _listening(_baglama));
      expect(find.text(turkishUpper('Sap')), findsOneWidget);
      fake.notifier.emit(
        _listening(
          _baglama.transposedBy(5),
          saz: const SazSettings(size: SazSize.kisaSap),
        ),
      );
      await tester.pump();
      expect(find.text('SAP · +5'), findsOneWidget);
    });

    testWidgets('shows the notated name big and the sounding note small', (
      tester,
    ) async {
      const saz = SazSettings(size: SazSize.kisaSap);
      final effective = _baglama.transposedBy(saz.totalOffset);
      await _pump(
        tester,
        detectedState(
          tuning: effective,
          stringIndex: 1,
          cents: -3,
          frequency: 196.04,
          sazSettings: saz,
        ),
      );
      await _settle(tester);
      // Re (D) played on a kısa sap sounds G.
      expect(_text(tester, 'note').data, 'RE');
      expect(_text(tester, 'note-hz').data, 'G · 196,0 Hz');
    });

    testWidgets('the headstock gets the sap size (swap-proof)', (tester) async {
      InstrumentHeadstock head() =>
          tester.widget<InstrumentHeadstock>(find.byType(InstrumentHeadstock));
      final fake = await _pump(tester, _listening(_baglama));
      expect(head().sazSize, SazSize.uzunSap);
      fake.notifier.emit(
        _listening(
          _baglama.transposedBy(5),
          saz: const SazSettings(size: SazSize.kisaSap),
        ),
      );
      await tester.pump();
      expect(head().sazSize, SazSize.kisaSap);
      fake.notifier.emit(_listening(_guitar));
      await tester.pump();
      expect(head().sazSize, isNull);
    });

    testWidgets('the plate text matches the size', (tester) async {
      Text plate() => tester.widget<Text>(
        find.descendant(
          of: find.byKey(const Key('sap-plate')),
          matching: find.byType(Text),
        ),
      );
      final fake = await _pump(tester, _listening(_baglama));
      expect(plate().data, 'UZUN SAP');
      fake.notifier.emit(
        _listening(
          _baglama.transposedBy(5),
          saz: const SazSettings(size: SazSize.kisaSap),
        ),
      );
      await tester.pump();
      expect(plate().data, 'KISA SAP');
    });
  });

  group('tuning picker', () {
    testWidgets('lists only the tunings of the current instrument', (
      tester,
    ) async {
      await _pump(tester, _listening(_guitar));
      await tester.tap(find.byKey(const Key('tuning-chip')));
      await tester.pumpAndSettle();
      for (final tuning in tuningsFor(Instrument.guitar)) {
        expect(find.byKey(Key('tuning-${tuning.id}')), findsOneWidget);
      }
      for (final tuning in tuningsFor(Instrument.baglama)) {
        expect(find.byKey(Key('tuning-${tuning.id}')), findsNothing);
      }
    });

    testWidgets('baglama lists the baglama düzen only', (tester) async {
      await _pump(tester, _listening(_baglama));
      await tester.tap(find.byKey(const Key('tuning-chip')));
      await tester.pumpAndSettle();
      for (final tuning in tuningsFor(Instrument.baglama)) {
        expect(find.byKey(Key('tuning-${tuning.id}')), findsOneWidget);
      }
      for (final tuning in tuningsFor(Instrument.guitar)) {
        expect(find.byKey(Key('tuning-${tuning.id}')), findsNothing);
      }
    });

    testWidgets('marks the current tuning by id, also when transposed', (
      tester,
    ) async {
      final transposed = _baglama.transposedBy(5);
      await _pump(
        tester,
        _listening(transposed, saz: const SazSettings(size: SazSize.kisaSap)),
      );
      await tester.tap(find.byKey(const Key('tuning-chip')));
      await tester.pumpAndSettle();
      final current = find.byKey(Key('tuning-current-${_baglama.id}'));
      expect(current, findsOneWidget);
      expect(find.byKey(const Key('tuning-baglama-duzeni')), findsOneWidget);
      expect(
        find.byKey(const Key('tuning-current-baglama-duzeni')),
        findsNothing,
      );
    });

    testWidgets('selecting passes the BASE tuning and closes the sheet', (
      tester,
    ) async {
      final fake = await _pump(tester, _listening(_guitar));
      await tester.tap(find.byKey(const Key('tuning-chip')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tuning-drop-d')));
      await tester.pumpAndSettle();
      expect(fake.notifier.calls.last, 'selectTuning(drop-d)');
      expect(
        identical(fake.notifier.lastSelectedTuning, allTunings[3]),
        isTrue,
      );
      expect(find.byKey(const Key('tuning-dadgad')), findsNothing);
    });

    testWidgets('rows and chip are touch targets of at least 48 dp', (
      tester,
    ) async {
      await _pump(tester, _listening(_guitar));
      _expectTouchTarget(tester, find.byKey(const Key('tuning-chip')));
      await tester.tap(find.byKey(const Key('tuning-chip')));
      await tester.pumpAndSettle();
      _expectTouchTarget(tester, find.byKey(const Key('tuning-standard')));
    });
  });

  group('permission', () {
    testWidgets('permanently denied offers the open-settings button', (
      tester,
    ) async {
      final fake = await _pump(
        tester,
        const PermissionRequired(permanentlyDenied: true),
      );
      final button = find.byKey(const Key('open-settings'));
      expect(button, findsOneWidget);
      expect(find.text(turkishUpper('Ayarları Aç')), findsOneWidget);
      _expectTouchTarget(tester, button);
      await tester.tap(button);
      await tester.pump();
      expect(fake.permission.openSettingsCalls, 1);
    });

    testWidgets('denied offers a retry that starts the notifier again', (
      tester,
    ) async {
      final fake = await _pump(
        tester,
        const PermissionRequired(permanentlyDenied: false),
      );
      expect(find.byKey(const Key('open-settings')), findsNothing);
      final retry = find.byKey(const Key('permission-retry'));
      _expectTouchTarget(tester, retry);
      await tester.tap(retry);
      expect(fake.notifier.calls, ['start', 'start']);
    });
  });

  group('microphone unavailable', () {
    testWidgets('shows a plain message and a retry, no internal type names', (
      tester,
    ) async {
      final fake = await _pump(
        tester,
        MicUnavailable(error: StateError('audio source refused')),
      );
      expect(find.text(turkishUpper('Mikrofon Açılamadı')), findsOneWidget);
      expect(find.textContaining('StateError'), findsNothing);
      expect(find.textContaining('audio source refused'), findsNothing);
      final retry = find.byKey(const Key('mic-retry'));
      _expectTouchTarget(tester, retry);
      await tester.tap(retry);
      expect(fake.notifier.calls, ['start', 'start']);
    });
  });

  group('lifecycle', () {
    Future<void> go(WidgetTester tester, List<AppLifecycleState> path) async {
      for (final state in path) {
        tester.binding.handleAppLifecycleStateChanged(state);
        await tester.pump();
      }
    }

    testWidgets('paused stops listening, resumed starts again', (tester) async {
      final fake = await _pump(tester, _listening(_guitar));
      await go(tester, [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]);
      expect(fake.notifier.calls, ['start', 'stopListening']);
      await go(tester, [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]);
      expect(fake.notifier.calls, ['start', 'stopListening', 'start']);
    });
  });

  group('screen awake', () {
    Future<void> go(WidgetTester tester, List<AppLifecycleState> path) async {
      for (final state in path) {
        tester.binding.handleAppLifecycleStateChanged(state);
        await tester.pump();
      }
    }

    testWidgets('is requested when the screen shows', (tester) async {
      final fake = await _pump(tester, _listening(_guitar));
      expect(fake.awake.calls, ['keepAwake']);
    });

    testWidgets('is released when hidden, requested again on resume', (
      tester,
    ) async {
      final fake = await _pump(tester, _listening(_guitar));
      await go(tester, [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]);
      expect(fake.awake.calls, ['keepAwake', 'release']);
      await go(tester, [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]);
      expect(fake.awake.calls, ['keepAwake', 'release', 'keepAwake']);
    });

    testWidgets('a short interruption keeps it', (tester) async {
      final fake = await _pump(tester, _listening(_guitar));
      await go(tester, [AppLifecycleState.inactive, AppLifecycleState.resumed]);
      expect(fake.awake.calls, ['keepAwake']);
    });

    testWidgets('is released when the screen is disposed', (tester) async {
      final fake = await _pump(tester, _listening(_guitar));
      await tester.pumpWidget(const SizedBox());
      expect(fake.awake.calls, ['keepAwake', 'release']);
    });
  });

  group('lifecycle, short interruptions', () {
    testWidgets('inactive then resumed does not restart the session', (
      tester,
    ) async {
      final fake = await _pump(tester, _listening(_guitar));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(fake.notifier.calls, ['start']);
    });

    testWidgets('paused then resumed starts exactly once, again later too', (
      tester,
    ) async {
      final fake = await _pump(tester, _listening(_guitar));
      for (var round = 0; round < 2; round++) {
        for (final state in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
          await tester.pump();
        }
      }
      expect(fake.notifier.calls, [
        'start',
        'stopListening',
        'start',
        'stopListening',
        'start',
      ]);
    });

    testWidgets('hidden then resumed (no pause) also restarts once', (
      tester,
    ) async {
      final fake = await _pump(tester, _listening(_guitar));
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
        await tester.pump();
      }
      expect(fake.notifier.calls, ['start', 'start']);
    });
  });

  group('what reaches the headstock', () {
    InstrumentHeadstock headstock(WidgetTester tester) =>
        tester.widget<InstrumentHeadstock>(find.byType(InstrumentHeadstock));

    testWidgets('detectedIndex is the matched string, not the locked one', (
      tester,
    ) async {
      await _pump(
        tester,
        detectedState(
          tuning: _guitar,
          stringIndex: 4,
          cents: 20,
          manualStringIndex: 1,
        ),
      );
      expect(headstock(tester).detectedIndex, 4);
    });

    testWidgets('lockedIndex is the manual string, not the matched one', (
      tester,
    ) async {
      await _pump(
        tester,
        detectedState(
          tuning: _guitar,
          stringIndex: 4,
          cents: 20,
          manualStringIndex: 1,
        ),
      );
      expect(headstock(tester).lockedIndex, 1);
    });

    testWidgets('no pitch: nothing detected, the lock still shows', (
      tester,
    ) async {
      await _pump(tester, _listening(_guitar, manual: 2));
      expect(headstock(tester).detectedIndex, isNull);
      expect(headstock(tester).lockedIndex, 2);
    });

    testWidgets('doneIndices are passed on unchanged', (tester) async {
      await _pump(
        tester,
        detectedState(
          tuning: _guitar,
          stringIndex: 3,
          cents: 20,
          doneIndices: const {0, 5},
        ),
      );
      expect(headstock(tester).doneIndices, {0, 5});
    });

    testWidgets('detectedInTune follows the +-3 cent match', (tester) async {
      final fake = await _pump(
        tester,
        detectedState(tuning: _guitar, stringIndex: 3, cents: 2),
      );
      expect(headstock(tester).detectedInTune, isTrue);
      fake.notifier.emit(
        detectedState(tuning: _guitar, stringIndex: 3, cents: 4),
      );
      await tester.pump();
      expect(headstock(tester).detectedInTune, isFalse);
      fake.notifier.emit(_listening(_guitar));
      await tester.pump();
      expect(headstock(tester).detectedInTune, isFalse);
    });

    testWidgets('the effective tuning of the state is drawn', (tester) async {
      final effective = _baglama.transposedBy(5);
      await _pump(tester, _listening(effective));
      expect(identical(headstock(tester).tuning, effective), isTrue);
    });
  });

  group('touch targets', () {
    testWidgets('the Düzen chip and the Sap chip are at least 48 dp', (
      tester,
    ) async {
      await _pump(tester, _listening(_baglama));
      _expectTouchTarget(tester, find.byKey(const Key('tuning-chip')));
      _expectTouchTarget(tester, find.byKey(const Key('sap-chip')));
    });
  });
  group('top bar mascot', () {
    Future<void> pumpAt(WidgetTester tester, double width, double scale) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.physicalSize = Size(width, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final notifier = FakeTunerNotifier(_listening(_guitar));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [noAdBanner, tunerProvider.overrideWith(() => notifier)],
          child: MaterialApp(
            theme: buildTunerTheme(),
            home: const TunerScreen(),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    }

    testWidgets('replaces the logo: Karamuk is there, no image', (
      tester,
    ) async {
      await _pump(tester, _listening(_guitar));
      expect(find.byType(Karamuk), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('top-left slot, the 48 dp row and the chips do not move', (
      tester,
    ) async {
      await _pump(tester, _listening(_guitar));
      // Measured from the layout around the cat, not from the box that
      // holds it: 6 dp padding + 48 dp row + 10 dp gap put the chips at 64.
      final chip = tester.getRect(find.byKey(const Key('tuning-chip')));
      expect(chip.top, 6 + 48 + 10);
      final toggle = tester.getRect(find.byKey(const Key('instrument-guitar')));
      expect(toggle.center.dy, 6 + 24, reason: 'toggle centred in the row');
      final cat = tester.getRect(find.byType(Karamuk));
      expect(cat.height, 60);
      expect(cat.center.dy, 6 + 24, reason: 'cat centred on the same row');
      expect(cat.left, lessThan(30));
      expect(
        cat.top,
        greaterThanOrEqualTo(0),
        reason: 'clear of the status bar',
      );
    });

    testWidgets('keeps 4 dp to the chips row and does not touch it', (
      tester,
    ) async {
      await _pump(tester, _listening(_guitar));
      final cat = tester.getRect(find.byType(Karamuk));
      final chip = tester.getRect(find.byKey(const Key('tuning-chip')));
      expect(chip.top - cat.bottom, greaterThanOrEqualTo(4 - 1e-6));
    });

    for (final width in [320.0, 360.0, 390.0]) {
      testWidgets('does not overlap the toggle at $width dp, text 1.15', (
        tester,
      ) async {
        await pumpAt(tester, width, 1.15);
        final cat = tester.getRect(find.byType(Karamuk));
        final guitar = tester.getRect(
          find.byKey(const Key('instrument-guitar')),
        );
        final baglama = tester.getRect(
          find.byKey(const Key('instrument-baglama')),
        );
        expect(cat.right, lessThanOrEqualTo(guitar.left));
        expect(cat.overlaps(guitar), isFalse);
        expect(cat.overlaps(baglama), isFalse);
        final chip = tester.getRect(find.byKey(const Key('tuning-chip')));
        expect(chip.top, 6 + 48 + 10, reason: 'the bar is still 48 dp');
      });
    }

    testWidgets('at text scale 1.3 (clamped to 1.15) it still fits 320 dp', (
      tester,
    ) async {
      await pumpAt(tester, 320, 1.3);
      final cat = tester.getRect(find.byType(Karamuk));
      final guitar = tester.getRect(find.byKey(const Key('instrument-guitar')));
      expect(cat.right, lessThanOrEqualTo(guitar.left));
    });

    testWidgets('exposes the Karamuk label', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, _listening(_guitar));
      expect(find.bySemanticsLabel('Karamuk, kedi'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('the screen reacts: a far reading spooks the cat', (
      tester,
    ) async {
      final harness = await _pump(tester, _listening(_guitar));
      for (var i = 0; i < 6; i++) {
        harness.notifier.emit(
          detectedState(tuning: _guitar, stringIndex: 0, cents: 45),
        );
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 400));
      final paint = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byType(Karamuk),
          matching: find.byType(CustomPaint),
        ),
      );
      expect((paint.painter! as KaramukPainter).pose.tuftPop, 1);
    });
  });
}
