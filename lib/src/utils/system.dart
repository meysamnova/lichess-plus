import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

/// Various system utilities.
class const System._() {
  static const _channel = MethodChannel('mobile.lichess.org/system');

  static const instance = System._();

  /// Returns the system total RAM in megabytes.
  Future<int?> getTotalRam() async {
    try {
      return await _channel.invokeMethod<int>('getTotalRam');
    } on PlatformException catch (e) {
      debugPrint('Failed to get total RAM: ${e.message}');
      return null;
    } on MissingPluginException catch (_) {
      return null;
    }
  }

  /// Returns the default browser's package name and version, or `null` if it can't be determined.
  ///
  /// Only available on Android (returns `null` on other platforms).
  Future<({String package, String? version})?> getDefaultBrowser() async {
    if (!Platform.isAndroid) {
      return null;
    }
    try {
      final info = await _channel.invokeMapMethod<String, String?>('getDefaultBrowser');
      final package = info?['package'];
      if (package == null) {
        return null;
      }
      return (package: package, version: info?['version']);
    } on PlatformException catch (e) {
      debugPrint('Failed to get default browser: ${e.message}');
      return null;
    } on MissingPluginException catch (_) {
      return null;
    }
  }

  /// Opens [url] in the official Lichess app, falling back to the browser.
  ///
  /// Lichess Plus cannot request server computer analysis (the endpoint needs
  /// the official app's scope), so games are handed over to the official app
  /// where the analysis can be requested. The intent is pinned to the official
  /// package so Android does not route the link back into Lichess Plus.
  Future<bool> openInOfficialLichessApp(Uri url) async {
    if (Platform.isAndroid) {
      try {
        final opened = await _channel.invokeMethod<bool>('openUrlInPackage', {
          'package': 'org.lichess.mobileV2',
          'url': url.toString(),
        });
        if (opened == true) {
          return true;
        }
      } on PlatformException catch (e) {
        debugPrint('Failed to open official Lichess app: ${e.message}');
      } on MissingPluginException catch (_) {
        // Fall through to the browser.
      }
    }
    return await launchUrl(url, mode: LaunchMode.externalApplication);
  }

  /// Clear all user data from the app.
  ///
  /// Only available on Android.
  Future<bool> clearUserData() async {
    if (Platform.isAndroid) {
      try {
        final result = await _channel.invokeMethod<bool>('clearApplicationUserData');
        return result ?? false;
      } on PlatformException catch (e) {
        debugPrint('Failed to clear user data: ${e.message}');
        return false;
      }
    }

    throw UnimplementedError('This method is only available on Android');
  }
}

/// A provider that returns OS version of an Android device.
final androidVersionProvider = FutureProvider<AndroidBuildVersion?>((ref) async {
  if (!Platform.isAndroid) {
    return null;
  }
  final info = await DeviceInfoPlugin().androidInfo;
  return info.version;
});
