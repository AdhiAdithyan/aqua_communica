import 'package:flutter/services.dart';

/// Opens this app's page in the phone settings. A permission the user has
/// refused can only be given back there: the phone does not ask again.
Future<void> openAppSettings() async {
  try {
    await const MethodChannel('in.co.softland.aquacommunica/device')
        .invokeMethod<void>('openAppSettings');
  } on MissingPluginException {
    // Not a phone; the message on screen says where to go.
  }
}
