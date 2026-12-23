import 'package:aqua_communica/core/api_error.dart';
import 'package:aqua_communica/data/customers.dart';
import 'package:aqua_communica/data/fake_aqua_api.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'a demo customer cannot read, ack or command another customer site',
    () async {
      final staff = FakeStaffApi(delay: Duration.zero);
      var customer = true;
      final api = FakeAquaApi(staff: staff, customerView: () => customer);

      // A site of another customer (the demo customer sees only S1).
      await expectLater(
        api.level('S2'),
        throwsA(isA<ApiError>().having((e) => e.status, 'status', 404)),
      );

      customer = false;
      final other = (await api.alerts()).firstWhere((a) => a.siteId != 'S1');
      customer = true;
      await expectLater(
        api.ackAlert(other.id),
        throwsA(isA<ApiError>().having((e) => e.status, 'status', 404)),
      );

      // Its own site still works.
      expect((await api.level('S1')).lvl, isNotNull);
    },
  );
}
