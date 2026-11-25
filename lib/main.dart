import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'presentation/intro/intro_gate.dart';
import 'presentation/theme.dart';
import 'presentation/tuner_screen.dart';

void main() => runApp(const ProviderScope(child: TinlaApp()));

/// Root widget: the one dark theme and the tuner screen.
class TinlaApp extends StatelessWidget {
  /// Creates the app.
  const TinlaApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Tınla',
    debugShowCheckedModeBanner: false,
    theme: buildTunerTheme(),
    themeMode: ThemeMode.dark,
    home: const IntroGate(child: TunerScreen()),
  );
}
