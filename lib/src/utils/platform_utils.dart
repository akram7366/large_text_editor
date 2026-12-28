import 'package:flutter/foundation.dart';

/// Optional test override for [isMobileWebPlatform].
///
/// Only intended for unit and widget tests running on the Dart VM where
/// [kIsWeb] is always `false`.
@visibleForTesting
bool? debugIsMobileWebOverride;

/// Whether the editor is currently running on Flutter Web on a mobile OS
/// (Android or iOS browser).
bool get isMobileWebPlatform =>
    debugIsMobileWebOverride ??
    (kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS));
