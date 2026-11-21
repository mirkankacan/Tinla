import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tinla/domain/entities/saz_settings.dart';
import 'package:tinla/domain/entities/tuning.dart';
import 'package:tinla/domain/tunings.dart';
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

Future<({FakeTunerNotifier notifier, FakeMicPermissionRepository permission})>
_pump(WidgetTester tester, TunerState state) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final notifier = FakeTunerNotifier(state);
  final permission = FakeMicPermissionRepository();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        tunerProvider.overrideWith(() => notifier),
        micPermissionRepositoryProvider.overrideWithValue(permission),
      ],
      child: MaterialApp(theme: buildTunerTheme(), home: const TunerScreen()),
    ),
  );
  await tester.pump();
  return (notifier: notifier, permission: permission);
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
    });

    testWidgets('size toggle and semitone stepper drive the notifier', (
      tester,
    ) async {
      final fake = await _pump(tester, _listening(_baglama));
      expect(find.byKey(const Key('sap-chip')), findsOneWidget);
      await tester.tap(find.byKey(const Key('sap-chip')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(turkishUpper('Kısa Sap')).last);
      expect(fake.notifier.calls.last, 'selectSazSize(kisaSap)');
      await tester.tap(find.text(turkishUpper('Uzun Sap')).last);
      expect(fake.notifier.calls.last, 'selectSazSize(uzunSap)');
      await tester.tap(find.byKey(const Key('sap-plus')));
      expect(fake.notifier.calls.last, 'shiftSaz(1)');
      await tester.tap(find.byKey(const Key('sap-minus')));
      expect(fake.notifier.calls.last, 'shiftSaz(-1)');
      _expectTouchTarget(tester, find.byKey(const Key('sap-plus')));
      _expectTouchTarget(tester, find.byKey(const Key('sap-minus')));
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

    testWidgets('the chip shows the current size', (tester) async {
      await _pump(
        tester,
        _listening(_baglama, saz: const SazSettings(size: SazSize.kisaSap)),
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('sap-chip')),
          matching: find.text('Kısa Sap'),
        ),
        findsOneWidget,
      );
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
    testWidgets('shows a message, the failure kind and a retry', (
      tester,
    ) async {
      final fake = await _pump(
        tester,
        MicUnavailable(error: StateError('audio source refused')),
      );
      expect(find.text(turkishUpper('Mikrofon Açılamadı')), findsOneWidget);
      expect(find.textContaining('StateError'), findsOneWidget);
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

  group('touch targets', () {
    testWidgets('the Düzen chip and the Sap chip are at least 48 dp', (
      tester,
    ) async {
      await _pump(tester, _listening(_baglama));
      _expectTouchTarget(tester, find.byKey(const Key('tuning-chip')));
      _expectTouchTarget(tester, find.byKey(const Key('sap-chip')));
    });
  });
}
