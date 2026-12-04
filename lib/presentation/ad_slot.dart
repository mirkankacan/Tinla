import 'package:material_ui/material_ui.dart';

import '../domain/entities/entitlement.dart';

/// Builds the platform banner; injected so presentation never imports data.
typedef BannerBuilder = Widget Function(BuildContext context);

/// The bottom ad row: a banner for free users, nothing at all otherwise.
///
/// A null [entitlement] means it is not known yet: no ad, so a Pro user never
/// sees one flash at start.
class AdSlot extends StatelessWidget {
  /// Creates the slot.
  const AdSlot({required this.entitlement, required this.builder, super.key});

  /// What the user may use, or null while it loads.
  final Entitlement? entitlement;

  /// Builds the banner.
  final BannerBuilder builder;

  @override
  Widget build(BuildContext context) => entitlement == Entitlement.free
      ? Center(child: builder(context))
      : const SizedBox.shrink();
}
