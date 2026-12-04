import 'dart:async';

import 'package:google_mobile_ads/google_mobile_ads.dart';

/// Asks for ad consent where the law needs it, then starts the ads SDK.
///
/// Runs once per app start; every caller shares the result. True when ads may
/// be requested.
Future<bool> ensureAdConsent() => _consent;

final Future<bool> _consent = _requestConsent();

Future<bool> _requestConsent() async {
  final updated = Completer<void>();
  ConsentInformation.instance.requestConsentInfoUpdate(
    ConsentRequestParameters(),
    () =>
        ConsentForm.loadAndShowConsentFormIfRequired((_) => updated.complete()),
    // An earlier consent may still allow ads: canRequestAds decides.
    (_) => updated.complete(),
  );
  await updated.future;
  if (!await ConsentInformation.instance.canRequestAds()) return false;
  await MobileAds.instance.initialize();
  return true;
}
