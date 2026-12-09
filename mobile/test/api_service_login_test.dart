import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile/core/services/api_service.dart';

void main() {
  test('login preserves the backend invalid-credentials message', () async {
    const message = 'Identifiant ou mot de passe incorrect';
    final client = MockClient(
      (_) async => http.Response(
        jsonEncode({'detail': message}),
        401,
        headers: {'content-type': 'application/json'},
      ),
    );

    await expectLater(
      http.runWithClient(
        () => ApiService.login('incorrect', 'incorrect'),
        () => client,
      ),
      throwsA(
        isA<ApiException>().having(
          (error) => error.message,
          'message',
          message,
        ),
      ),
    );
  });
}
