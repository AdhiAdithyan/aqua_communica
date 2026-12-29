import 'package:aqua_codec/aqua_codec.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

/// Nearby AQUA devices seen in one scan.
class NearbyDevice {
  NearbyDevice({
    required this.result,
    this.record,
    this.error,
    this.legacy = false,
  });
  final ScanResult result;

  /// New TX advert (company ID 0x2ED0, Origin24).
  final Origin24? record;
  final String? error;

  /// Old 0x01D9 transmitter (decoded by the previous app only).
  final bool legacy;

  /// Configured Receivers are named SILRX####; the older AQRX- name is kept
  /// so Receivers not yet moved to the production names still show. A Receiver
  /// with management off advertises AQUA-RX (firmware aqua_ble.c).
  bool get isReceiver =>
      name.startsWith('SILRX') ||
      name.startsWith('AQRX-') ||
      name.startsWith('AQUA-RX');
  String get id => result.device.remoteId.str;

  /// Advertised name first (iOS often has no cached platform name yet).
  String get name {
    final adv = result.advertisementData.advName;
    if (adv.isNotEmpty) return adv;
    final p = result.device.platformName;
    return p.isEmpty ? id : p;
  }
}

const companyAqua = 0x2ED0;
const companyLegacy = 0x01D9;

NearbyDevice? classify(ScanResult r) {
  final msd = r.advertisementData.manufacturerData;
  final rec = msd[companyAqua];
  if (rec != null) {
    try {
      return NearbyDevice(result: r, record: Origin24.fromBytes(rec));
    } on OriginException catch (e) {
      return NearbyDevice(result: r, error: e.message);
    }
  }
  if (msd.containsKey(companyLegacy)) {
    return NearbyDevice(result: r, legacy: true);
  }
  final d = NearbyDevice(result: r);
  if (d.isReceiver) return d;
  return null;
}
