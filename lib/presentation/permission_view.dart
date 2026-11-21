import 'package:material_ui/material_ui.dart';

import 'status_panel.dart';

/// Explains the missing microphone permission and offers the way out.
///
/// [onRetry] asks again (the system dialog can still appear); when the system
/// will not ask again ([permanentlyDenied]), [onOpenSettings] is offered
/// instead.
class PermissionView extends StatelessWidget {
  /// Creates the view.
  const PermissionView({
    required this.permanentlyDenied,
    required this.onRetry,
    required this.onOpenSettings,
    super.key,
  });

  /// True when only the system settings can grant the permission.
  final bool permanentlyDenied;

  /// Asks for the permission again.
  final VoidCallback onRetry;

  /// Opens the app's system settings page.
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) => permanentlyDenied
      ? StatusPanel(
          title: 'Mikrofon İzni Gerekli',
          message:
              'Mikrofon izni kapalı. Ayarlardan Tınla için mikrofona izin '
              'verin, sonra uygulamaya dönün.',
          action: (
            label: 'Ayarları Aç',
            onPressed: onOpenSettings,
            key: const Key('open-settings'),
          ),
        )
      : StatusPanel(
          title: 'Mikrofon İzni Gerekli',
          message:
              'Tınla, telin sesini mikrofonla dinleyerek akort eder. Ses '
              'kaydedilmez ve hiçbir yere gönderilmez.',
          action: (
            label: 'İzin Ver',
            onPressed: onRetry,
            key: const Key('permission-retry'),
          ),
        );
}
