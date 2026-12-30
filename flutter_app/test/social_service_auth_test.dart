import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:studycode_mobile/models/study_models.dart';
import 'package:studycode_mobile/services/social_service.dart';

void main() {
  AuthSession session(String token) => AuthSession(
        accessToken: token,
        refreshToken: 'refresh-$token',
        userId: 'user-1',
        email: 'student@example.com',
        expiresAt: 4102444800,
      );

  test('social requests retry once with the refreshed access token', () async {
    final oldSession = session('old-token');
    final newSession = session('new-token');
    final authorizationHeaders = <String?>[];
    var expiredCalls = 0;
    final client = MockClient((request) async {
      authorizationHeaders.add(request.headers['authorization']);
      if (request.headers['authorization'] == 'Bearer old-token') {
        return http.Response('{"message":"JWT expired"}', 401);
      }
      return http.Response('[]', 200);
    });
    addTearDown(client.close);
    final service = SocialService(client: client)
      ..configureAuth(
        sessionProvider: ({bool forceRefresh = false}) async =>
            forceRefresh ? newSession : oldSession,
        onSessionExpired: () async => expiredCalls++,
      );

    final friendships = await service.fetchFriendships(oldSession);

    expect(friendships, isEmpty);
    expect(authorizationHeaders, [
      'Bearer old-token',
      'Bearer new-token',
    ]);
    expect(expiredCalls, 0);
  });

  test('notifications rethrow auth expiry after one failed refresh retry',
      () async {
    final oldSession = session('old-token');
    final newSession = session('new-token');
    var requestCount = 0;
    var expiredCalls = 0;
    final client = MockClient((_) async {
      requestCount++;
      return http.Response('{"message":"JWT expired"}', 401);
    });
    addTearDown(client.close);
    final service = SocialService(client: client)
      ..configureAuth(
        sessionProvider: ({bool forceRefresh = false}) async =>
            forceRefresh ? newSession : oldSession,
        onSessionExpired: () async => expiredCalls++,
      );

    await expectLater(
      service.fetchNotifications(oldSession),
      throwsA(isA<SocialAuthExpiredException>()),
    );
    expect(requestCount, 2);
    expect(expiredCalls, 1);
  });
}
