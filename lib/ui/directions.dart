import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/stations.dart';
import 'parts.dart';

/// Opens a page in the phone's browser.
Future<void> openPage(BuildContext context, String address) async {
  var ok = false;
  try {
    ok = await launchUrl(Uri.parse(address), mode: LaunchMode.externalApplication);
  } catch (_) {
    // No browser.
  }
  if (!ok && context.mounted) toast(context, 'This page could not be opened.');
}

/// Opens turn-by-turn directions, in motorcycle mode for riders.
Future<bool> openDirections(Station s, {required bool motorcycle}) async {
  final at = '${s.spot.lat},${s.spot.lon}';
  final choices = Platform.isIOS
      ? ['maps://?daddr=$at&dirflg=d']
      : ['google.navigation:q=$at&mode=${motorcycle ? 'l' : 'd'}', 'geo:0,0?q=$at(${Uri.encodeComponent(s.brand)})'];
  for (final c in [...choices, 'https://www.google.com/maps/dir/?api=1&destination=$at']) {
    try {
      if (await launchUrl(Uri.parse(c), mode: LaunchMode.externalApplication)) return true;
    } catch (_) {
      // No app for this kind of link. Try the next.
    }
  }
  return false;
}
