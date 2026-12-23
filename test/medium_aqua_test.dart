import 'package:aqua_communica/core/api_error.dart';
import 'package:aqua_communica/data/aqua_api.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'a wrong-shape 2xx reply on the data API is an ApiError, not a TypeError',
    () async {
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (o, h) {
              // A captive portal answers with HTML on a 200.
              h.resolve(
                Response(
                  requestOptions: o,
                  statusCode: 200,
                  data: '<html>Sign in to the Wi-Fi</html>',
                ),
              );
            },
          ),
        );
      await expectLater(
        HttpAquaApi(dio).command('cmd-1'),
        throwsA(
          isA<ApiError>().having(
            (e) => e.message,
            'message',
            'Server returned a bad response.',
          ),
        ),
      );
    },
  );
}
