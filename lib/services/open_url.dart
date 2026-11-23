import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens [url] outside the app. False (never a throw) when nothing could open it.
typedef UrlOpener = Future<bool> Function(Uri url);

/// The system browser. A missing browser or plugin reads as false, so the caller
/// can show the plain address instead.
Future<bool> openInBrowser(Uri url) async {
  try {
    return await launchUrl(url, mode: LaunchMode.externalApplication);
  } catch (error) {
    debugPrint('could not open $url: $error');
    return false;
  }
}
