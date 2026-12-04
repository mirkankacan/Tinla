import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/entities/entitlement.dart';
import 'providers.dart';
import 'theme.dart';
import 'tuner_state.dart';
import 'turkish_case.dart';

const _benefits = [
  'Tüm akortlar ve düzenler',
  'Reklamsız kullanım',
  'Tek seferlik ödeme, abonelik yok',
];

/// Bottom sheet that sells the one-time Pro purchase.
///
/// It closes itself as soon as the user is Pro, whether by buying, by
/// restoring, or by a purchase that was pending and went through.
class PaywallSheet extends ConsumerStatefulWidget {
  /// Creates the sheet content; use [show] to present it.
  const PaywallSheet({super.key});

  /// Opens the sheet as a modal bottom sheet.
  static Future<void> show(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const PaywallSheet(),
  );

  @override
  ConsumerState<PaywallSheet> createState() => _PaywallSheetState();
}

class _PaywallSheetState extends ConsumerState<PaywallSheet> {
  bool _busy = false;
  bool _closed = false;
  String? _message;

  /// Both a success outcome and the Pro entitlement arriving close the sheet:
  /// the guard stops the second pop from closing the tuner screen.
  void _close() {
    if (_closed || !mounted) return;
    _closed = true;
    Navigator.of(context).pop();
  }

  Future<void> _run(Future<String?> Function() action) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    String? message;
    try {
      message = await action();
    } on Exception catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack, library: 'paywall'),
      );
      message = 'Mağazaya ulaşılamadı. Bağlantını kontrol edip yeniden dene.';
    }
    if (!mounted || _closed) return;
    setState(() {
      _busy = false;
      _message = message;
    });
  }

  Future<String?> _buy() async {
    final outcome = await ref.read(purchaseProProvider)();
    if (outcome == PurchaseOutcome.success) _close();
    return switch (outcome) {
      PurchaseOutcome.success => null,
      PurchaseOutcome.pending =>
        'Ödeme onay bekliyor. Onaylanınca Pro kendiliğinden açılır.',
      PurchaseOutcome.failed =>
        'Satın alma tamamlanamadı. Bağlantını kontrol edip yeniden dene.',
      PurchaseOutcome.cancelled => null,
    };
  }

  Future<String?> _restore() async {
    await ref.read(restorePurchasesProvider)();
    return 'Satın alımlar kontrol edildi.';
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(tunerProvider, (_, next) {
      final entitlement = switch (next) {
        Listening(:final entitlement) => entitlement,
        Detected(:final entitlement) => entitlement,
        _ => null,
      };
      if (entitlement == Entitlement.pro) _close();
    });
    final colors = TunerColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    final price = ref.read(entitlementRepositoryProvider).proPrice;
    final message = _message;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            turkishUpper('Tınla Pro'),
            style: tunerText(
              size: 32,
              weight: 900,
              width: 62,
              spacingEm: 0.04,
              height: 1,
              color: colors.copperLight,
            ),
          ),
          const SizedBox(height: 16),
          Column(
            key: const Key('paywall-benefits'),
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              for (final benefit in _benefits)
                Row(
                  children: [
                    Icon(Icons.check, color: colors.inTune, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        benefit,
                        style: tunerText(
                          size: 16,
                          weight: 600,
                          height: 1.3,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
          if (message != null) ...[
            const SizedBox(height: 16),
            Text(
              message,
              key: const Key('paywall-message'),
              style: tunerText(
                size: 14,
                weight: 500,
                height: 1.4,
                color: colors.muted,
              ),
            ),
          ],
          const SizedBox(height: 24),
          _SheetButton(
            key: const Key('paywall-buy'),
            label: price == null ? "Pro'ya Geç" : "Pro'ya Geç · $price",
            filled: true,
            onTap: _busy ? null : () => _run(_buy),
          ),
          const SizedBox(height: 10),
          _SheetButton(
            key: const Key('paywall-restore'),
            label: 'Satın Alımları Geri Yükle',
            filled: false,
            onTap: _busy ? null : () => _run(_restore),
          ),
        ],
      ),
    );
  }
}

/// A full-width sheet button; disabled while [onTap] is null.
class _SheetButton extends StatelessWidget {
  const _SheetButton({
    required this.label,
    required this.filled,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool filled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = TunerColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Opacity(
          opacity: onTap == null ? colors.staleOpacity : 1,
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: filled ? colors.copper : null,
              border: filled
                  ? null
                  : Border.all(color: colors.border, width: 2),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              turkishUpper(label),
              textAlign: TextAlign.center,
              style: tunerText(
                size: 14,
                weight: 800,
                width: 110,
                spacingEm: 0.1,
                height: 1.1,
                color: filled ? scheme.surface : scheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
