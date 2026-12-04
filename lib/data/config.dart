import 'package:flutter/foundation.dart';

/// The one-time Pro purchase in Play Console.
const proProductId = 'tinla_pro';

/// Google's sample adaptive banner unit: safe to show in debug and profile.
const _testBannerUnitId = 'ca-app-pub-3940256099942544/9214589741';

// shortcut: release uses Google's test unit, replace it with the real AdMob unit before publishing (Task 12).
const _releaseBannerUnitId = _testBannerUnitId;

/// The banner ad unit for this build mode.
const bannerAdUnitId = kReleaseMode ? _releaseBannerUnitId : _testBannerUnitId;
