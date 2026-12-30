import 'package:aqua_communica/ble/device_mapping.dart';
import 'package:aqua_communica/core/api_error.dart';
import 'package:aqua_communica/data/customers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _Link implements DeviceLink {
  final sent = <FreeDevice>[];
  Duration delay = Duration.zero;
  MappingException? error;

  @override
  bool get simulated => false;

  @override
  Future<void> sendDetails(FreeDevice d) async {
    sent.add(d);
    await Future<void>.delayed(delay);
    if (error != null) throw error!;
  }
}

/// The server registers FR#1 and FR#2 alike, as `repeater`.
class _RepeaterApi extends FakeStaffApi {
  _RepeaterApi() : super(delay: Duration.zero);

  @override
  Future<FreeDevice> checkDevice(String serialNumber) async => FreeDevice(
    serialNumber: serialNumber,
    encryptedUuid: 'v1',
    deviceType: 'repeater',
  );
}

void main() {
  late _Link link;
  late DeviceMapping mapping;
  late List<MappingStep> steps;
  late List<String> saves;
  ApiError? saveError;
  var saved = false;

  setUp(() {
    link = _Link();
    steps = [];
    saves = [];
    saveError = null;
    saved = false;
    mapping = DeviceMapping(
      FakeStaffApi(delay: Duration.zero),
      link,
      deviceTimeout: const Duration(milliseconds: 50),
    );
  });

  Future<void> run(String serial, [String type = 'transmitter']) => mapping.run(
    serial: serial,
    type: type,
    onStep: steps.add,
    save: (s) async {
      saves.add(s);
      if (saveError != null) throw saveError!;
    },
    isSaved: (_) async => saved,
  );
  Matcher status(int s) =>
      throwsA(isA<ApiError>().having((e) => e.status, 'status', s));

  test('checks, sends the details, then tells the server', () async {
    await run('sn-tx-9');
    expect(steps, MappingStep.values);
    expect(link.sent.single.serialNumber, 'SN-TX-9');
    expect(link.sent.single.encryptedUuid, isNotEmpty);
    expect(saves, ['SN-TX-9']);
  });

  test('FR#1 and FR#2 match the type "repeater" of the server', () async {
    Future<void> map(String type) => DeviceMapping(_RepeaterApi(), link).run(
      serial: 'SN-FR-1',
      type: type,
      onStep: (_) {},
      save: (_) async {},
      isSaved: (_) async => false,
    );
    for (final type in ['repeater', 'repeater_l1', 'repeater_l2']) {
      await map(type);
    }
    expect(link.sent, hasLength(3));
    await expectLater(map('gateway'), throwsA(isA<MappingException>()));
  });

  test('a mapped or unknown device is not contacted', () async {
    await expectLater(run('USED-1'), status(409));
    await expectLater(run('NONE-1'), status(404));
    await expectLater(
      run('SN-RX-1'),
      throwsA(
        isA<MappingException>().having(
          (e) => e.message,
          'message',
          contains('registered as Receiver'),
        ),
      ),
    );
    expect(link.sent, isEmpty);
    expect(saves, isEmpty);
  });

  test('without the device\'s confirmation the server is not told', () async {
    link.error = const MappingException('no');
    await expectLater(run('SN-TX-9'), throwsA(isA<MappingException>()));
    link
      ..error = null
      ..delay = const Duration(milliseconds: 200);
    await expectLater(run('SN-TX-9'), throwsA(isA<MappingException>()));
    expect(saves, isEmpty);
    expect(mapping.isConfirmed('SN-TX-9', 'transmitter'), isFalse);
  });

  test('a failed save is tried again without the device', () async {
    saveError = ApiError('No connection to the server.', offline: true);
    await expectLater(run('SN-TX-9'), throwsA(isA<ApiError>()));
    expect(mapping.isConfirmed('SN-TX-9', 'transmitter'), isTrue);
    saveError = null;
    steps.clear();
    await run('SN-TX-9');
    expect(steps, [MappingStep.save]);
    expect(link.sent, hasLength(1));

    // Another serial starts from the beginning.
    await run('SN-TX-10');
    expect(link.sent, hasLength(2));
  });

  test('a save whose answer was lost counts once it is on the site', () async {
    saveError = ApiError('assigned', status: 409, code: 'device_assigned');
    await expectLater(run('SN-TX-9'), status(409));
    saved = true;
    await run('SN-TX-9');
  });

  test('a save with no answer counts once it is on the site', () async {
    saveError = ApiError('No answer in time.', offline: true);
    await expectLater(run('SN-TX-11'), throwsA(isA<ApiError>()));
    saved = true;
    await run('SN-TX-11');
  });

  test('the missing Bluetooth command never confirms a device', () async {
    const d = FreeDevice(serialNumber: 'A', encryptedUuid: 'v1');
    expect(
      () => const UnavailableDeviceLink().sendDetails(d),
      throwsA(isA<MappingException>()),
    );
  });

  test('check-device-serial: path, body and answer', () async {
    late RequestOptions sent;
    Map<String, dynamic> data = {
      'serial_number': 'SN-1',
      'device_type': 'gateway',
      'encrypted_uuid': r'v1$salt$token',
    };
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (o, h) {
            sent = o;
            h.resolve(
              Response(
                requestOptions: o,
                statusCode: 200,
                data: {'success': true, 'message': 'ok', 'data': data},
              ),
            );
          },
        ),
      );
    final d = await HttpStaffApi(dio).checkDevice('SN-1');
    expect(sent.method, 'POST');
    expect(sent.path, '/AQUACOMMUNICA/apk/check-device-serial/');
    expect(sent.data, {'serial_number': 'SN-1'});
    expect((d.deviceType, d.encryptedUuid), ('gateway', r'v1$salt$token'));
    // No details to send: stop before the device is contacted.
    data = {'serial_number': 'SN-1', 'device_type': 'gateway'};
    await expectLater(
      HttpStaffApi(dio).checkDevice('SN-1'),
      throwsA(isA<ApiError>()),
    );
  });
}
