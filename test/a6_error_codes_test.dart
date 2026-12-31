// A-6: texts for the server's pump and Bluetooth error codes.
import 'package:aqua_communica/core/api_error.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

ApiError parseCode(int status, String code, String serverMessage) {
  final o = RequestOptions(path: '/x');
  return ApiError.fromDio(
    DioException(
      requestOptions: o,
      type: DioExceptionType.badResponse,
      response: Response(
        requestOptions: o,
        statusCode: status,
        data: {'success': false, 'message': serverMessage, 'code': code},
      ),
    ),
  );
}

void main() {
  const cases = {
    'receiver_offline': 'The Receiver is not connected to the server. Use Bluetooth next to it.',
    'pump_command_not_sent': 'The command could not be sent. Try again.',
    'pump_control_disabled':
        'Pump control over the internet is not available yet.',
    'profile_transmitter_mismatch':
        'This receiver follows another transmitter. Check its profile.',
    'pump_limit_out_of_range':
        'Change the run limit in the site settings first.',
    'ble_signing_disabled':
        'Bluetooth control is not available on this server yet.',
    'receiver_not_on_site': 'This receiver is not on your sites.',
    'secret_unreadable':
        'The record of this device cannot be read. Contact support.',
    'device_not_cleared':
        'Clear the unit over Bluetooth first, or confirm that it is dead or '
        'lost. Nothing was changed.',
    'bluetooth_names_used_up':
        'No Bluetooth names are left for this device type. Contact support. '
        'Nothing was issued.',
    'old_unit_not_cleared':
        'The old unit still holds its number. Clear it over Bluetooth first, '
        'or confirm that it is out of service. Nothing was changed.',
    'pump_running':
        'The pump is running or still stopping. Wait until it has stopped, '
        'then try again.',
    'already_reissued':
        'This unit already has a new number. Start Give Life again without the '
        'old number. Nothing was changed.',
    'device_in_use': 'A registered or assigned device cannot be deleted. Nothing was changed.',
    'device_type_mismatch':
        'This serial number belongs to another device type. Choose the right '
        'type. Nothing was changed.',
    'number_allocation_failed': 'No device number could be given. Try again.',
    'reissue_open':
        'A new number is already being set up for this device. Finish or reset '
        'that number first. Nothing was changed.',
    'transmitter_needs_new_number':
        'This transmitter has already sent readings, so this unit cannot take '
        'its number. Clear the new unit, give it a new number with Give Life, '
        'then replace the transmitter on the site. Nothing was changed.',
  };

  for (final c in cases.entries) {
    test('${c.key} shows the app text and keeps its code', () {
      final e = parseCode(409, c.key, 'server text');
      expect(e.display, c.value);
      expect(e.code, c.key);
    });
  }

  test('an unknown code keeps the server message', () {
    final e = parseCode(409, 'something_new', 'Server says so.');
    expect(e.display, 'Server says so.');
  });

  test('a 409 device conflict without a code keeps its message', () {
    final e = parseCode(409, '', 'Device is assigned to a site.');
    expect(e.display, 'Device is assigned to a site.');
  });
}
