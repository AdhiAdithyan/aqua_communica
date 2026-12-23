import 'dart:async';

import 'package:aqua_communica/ble/rx_link.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('firstWithin', () {
    test('returns the first event and cancels the listener', () async {
      var cancelled = false;
      final ctl = StreamController<int>(onCancel: () => cancelled = true);
      final f = firstWithin(ctl.stream, const Duration(seconds: 1));
      ctl.add(7);
      expect(await f, 7);
      expect(cancelled, isTrue);
      expect(ctl.hasListener, isFalse);
      await ctl.close();
    });

    test(
      'timeout throws and cancels the listener, late event ignored',
      () async {
        var cancelled = false;
        final ctl = StreamController<int>(onCancel: () => cancelled = true);
        final f = firstWithin(
          ctl.stream,
          const Duration(milliseconds: 20),
          message: 'late',
        );
        await expectLater(
          f,
          throwsA(
            isA<TimeoutException>().having((e) => e.message, 'message', 'late'),
          ),
        );
        expect(cancelled, isTrue);
        expect(ctl.hasListener, isFalse);
        ctl.add(1); // nobody listens: must not complete anything or fail
        await ctl.close();
      },
    );

    test('a stream that ends first gives a StateError', () async {
      final ctl = StreamController<int>();
      final f = firstWithin(ctl.stream, const Duration(seconds: 1));
      await ctl.close();
      await expectLater(f, throwsA(isA<StateError>()));
    });

    test('only the first matching event counts (filtered stream)', () async {
      final ctl = StreamController<int>.broadcast();
      final f = firstWithin(
        ctl.stream.where((v) => v.isEven),
        const Duration(seconds: 1),
      );
      ctl.add(3);
      ctl.add(4);
      ctl.add(6);
      expect(await f, 4);
      expect(ctl.hasListener, isFalse);
      await ctl.close();
    });
  });
}
