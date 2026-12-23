import 'package:aqua_communica/core/result_texts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('BUSY means a stop hold for a pump command', () {
    expect(resultText(3), 'Pump is in stop hold, try later');
    expect(resultText(3, cmd: 0x01), 'Pump is in stop hold, try later');
    expect(resultText(3, cmd: 0x02), 'Pump is in stop hold, try later');
  });

  test('BUSY on a restart means the pump is running', () {
    expect(
      resultText(3, cmd: 0x30),
      'The pump is running. Restart when it is idle.',
    );
  });

  test('new codes 12 and 13 have their own text', () {
    expect(
      resultText(12),
      'This receiver or gateway does not support that command.',
    );
    expect(resultText(13), 'The command values are not accepted.');
  });

  test('expired also covers a device clock that is not set', () {
    expect(resultText(11), 'Command expired, or the device clock is not set');
  });

  test('unknown codes still show the number', () {
    expect(resultText(99), 'Unknown result (99)');
  });
}
