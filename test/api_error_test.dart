import 'package:aqua_communica/core/api_error.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

ApiError parse(int status, Object body) {
  final o = RequestOptions(path: '/x');
  return ApiError.fromDio(
    DioException(
      requestOptions: o,
      type: DioExceptionType.badResponse,
      response: Response(requestOptions: o, statusCode: status, data: body),
    ),
  );
}

void main() {
  test('DRF top-level field errors show the server message', () {
    final e = parse(400, {
      'email': ['A user with this email already exists.'],
    });
    expect(e.message, 'A user with this email already exists.');
    expect(e.display, 'A user with this email already exists.');
    expect(e.fieldErrors.keys, ['email']);
    expect(e.status, 400);
  });

  test('DRF detail', () {
    expect(parse(404, {'detail': 'Not found.'}).message, 'Not found.');
  });

  test('APK envelope keeps message and nested field errors', () {
    final e = parse(400, {
      'success': false,
      'message': 'Validation failed.',
      'errors': {
        'email': ['Enter a valid email address.'],
      },
    });
    expect(e.message, 'Validation failed.');
    expect(e.display, 'Enter a valid email address.');
  });

  test('body without errors falls back to the status', () {
    expect(parse(500, {'success': false}).message, 'Request failed (500).');
  });

  test('empty field-error lists do not crash', () {
    final e = parse(400, {
      'success': false,
      'errors': {'email': <String>[]},
    });
    expect(e.message, 'Request failed (400).');
  });
}
