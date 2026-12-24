import 'package:aqua_communica/core/result_texts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Gateway code 2 is a full sender list, not a full tank', () {
    expect(gatewayResultText(2), "The Gateway's sender list is full.");
    expect(resultText(2), 'Tank is full');
  });

  test('the server text is shown when the server sends one', () {
    expect(gatewayResultText(2, serverText: 'Server words'), 'Server words');
  });

  test('an empty server text falls back to the table', () {
    expect(gatewayResultText(0, serverText: ''), 'Done.');
  });

  test('unknown Gateway code', () {
    expect(gatewayResultText(99), 'The Gateway refused the command.');
  });
}
