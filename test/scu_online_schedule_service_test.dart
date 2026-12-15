import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:feiyang_pet/schedule/scu_online_schedule_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('解析学期选项并保留默认学期', () {
    final semesters = ScuOnlineScheduleService.parseSemesterOptions('''
<select>
  <option value="2025-2026-1-1">2025-2026 学年秋季</option>
  <option selected="selected" value="2025-2026-2-1">2025-2026 学年春季 &amp; 夏季</option>
</select>
''');

    expect(semesters, hasLength(2));
    expect(semesters.first.value, '2025-2026-1-1');
    expect(semesters.last.label, '2025-2026 学年春季 & 夏季');
    expect(semesters.last.selected, isTrue);
  });

  test('在线登录使用本机 OCR，隔离 SSO Cookie 并可选保存凭据', () async {
    final store = _MemoryCredentialStore();
    final requests = <http.BaseRequest>[];
    final client = MockClient((request) async {
      requests.add(request);
      switch (request.url.path) {
        case '/api/public/bff/v1.2/one_time_login/captcha':
          return _jsonResponse({
            'data': {'captcha': 'AQID', 'code': 'captcha-code'},
          });
        case '/api/public/bff/v1.2/sm2_key':
          return _jsonResponse({
            'data': {'publicKey': 'public-key', 'code': 'sm2-code'},
          });
        case '/api/public/bff/v1.2/rest_token':
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['username'], 'student-id');
          expect(body['password'], 'encrypted-password');
          expect(body['cap_text'], 'a1b2');
          expect(request.body, isNot(contains('plain-password')));
          return _jsonResponse({
            'success': true,
            'data': {'access_token': 'access-token'},
          });
        case '/enduser/sp/sso/scdxplugin_jwt23':
          expect(request.headers['Authorization'], 'Bearer access-token');
          return http.Response(
            '',
            302,
            headers: {
              'location': 'http://zhjw.scu.edu.cn/sso-callback',
              'set-cookie': 'IDSESSION=private; Path=/',
            },
          );
        case '/sso-callback':
          expect(request.headers.containsKey('Authorization'), isFalse);
          expect(request.headers['Cookie'], isNull);
          return http.Response(
            '',
            200,
            headers: {'set-cookie': 'JSESSIONID=course-session; Path=/'},
          );
        case '/student/courseSelect/calendarSemesterCurriculum/index':
          expect(request.headers['Cookie'], 'JSESSIONID=course-session');
          return http.Response(
            '<option selected value="2025-2026-2-1">2025-2026 春季</option>',
            200,
            headers: {'content-type': 'text/html; charset=utf-8'},
          );
        default:
          fail('Unexpected request: ${request.method} ${request.url.path}');
      }
    });
    final service = ScuOnlineScheduleService(
      client: client,
      credentialStore: store,
      recognizeCaptcha: (image) async {
        expect(image, [1, 2, 3]);
        return 'a1b2';
      },
      encryptPassword: (password, key) {
        expect(password, 'plain-password');
        expect(key, 'public-key');
        return 'encrypted-password';
      },
    );

    final semesters = await service.loginAndFetchSemesters(
      username: 'student-id',
      password: 'plain-password',
      rememberPassword: true,
      autoRenew: true,
    );

    expect(semesters.single.selected, isTrue);
    expect(service.autoRenewEnabled, isTrue);
    expect(await store.read(), isNotNull);
    expect(
      requests
          .map((request) => '${request.url} ${_requestBody(request)}')
          .join('\n'),
      isNot(contains('plain-password')),
    );
    service.close();
  });

  test('移除保存的凭据时同时关闭自动续期', () async {
    final store = _MemoryCredentialStore();
    await store.write(
      const ScuCredentials(username: 'student-id', password: 'secret'),
    );
    final service = ScuOnlineScheduleService(
      client: MockClient((_) async => http.Response('', 200)),
      credentialStore: store,
    );
    await service.setAutoRenewEnabled(true);

    await service.clearSavedCredentials();

    expect(await store.read(), isNull);
    expect(service.autoRenewEnabled, isFalse);
    service.close();
  });

  test('只有服务端明确返回 invalid_captcha 时才重试 OCR，最多五次', () async {
    var captchaRequests = 0;
    var tokenRequests = 0;
    final service = ScuOnlineScheduleService(
      client: MockClient((request) async {
        switch (request.url.path) {
          case '/api/public/bff/v1.2/one_time_login/captcha':
            captchaRequests++;
            return _jsonResponse({
              'data': {'captcha': 'AQID', 'code': 'captcha-code'},
            });
          case '/api/public/bff/v1.2/sm2_key':
            return _jsonResponse({
              'data': {'publicKey': 'public-key', 'code': 'sm2-code'},
            });
          case '/api/public/bff/v1.2/rest_token':
            tokenRequests++;
            if (tokenRequests < 5) {
              return _jsonResponse({'error': 'invalid_captcha'}, status: 400);
            }
            return _jsonResponse({
              'success': true,
              'data': {'access_token': 'access-token'},
            });
          case '/enduser/sp/sso/scdxplugin_jwt23':
            return http.Response('', 200);
          case '/student/courseSelect/calendarSemesterCurriculum/index':
            return http.Response(
              '<option selected value="2025-2026-2-1">2025-2026 春季</option>',
              200,
              headers: {'content-type': 'text/html; charset=utf-8'},
            );
          default:
            fail('Unexpected request: ${request.method} ${request.url.path}');
        }
      }),
      credentialStore: _MemoryCredentialStore(),
      recognizeCaptcha: (_) async => 'a1b2',
      encryptPassword: (_, _) => 'encrypted-password',
    );

    await service.loginAndFetchSemesters(
      username: 'student-id',
      password: 'plain-password',
      rememberPassword: false,
      autoRenew: false,
    );

    expect(captchaRequests, 5);
    expect(tokenRequests, 5);
    service.close();
  });

  test('账号或密码错误不会触发验证码重试', () async {
    var captchaRequests = 0;
    var tokenRequests = 0;
    final service = ScuOnlineScheduleService(
      client: MockClient((request) async {
        switch (request.url.path) {
          case '/api/public/bff/v1.2/one_time_login/captcha':
            captchaRequests++;
            return _jsonResponse({
              'data': {'captcha': 'AQID', 'code': 'captcha-code'},
            });
          case '/api/public/bff/v1.2/sm2_key':
            return _jsonResponse({
              'data': {'publicKey': 'public-key', 'code': 'sm2-code'},
            });
          case '/api/public/bff/v1.2/rest_token':
            tokenRequests++;
            return _jsonResponse({'error': 'invalid_credentials'}, status: 401);
          default:
            fail('Unexpected request: ${request.method} ${request.url.path}');
        }
      }),
      credentialStore: _MemoryCredentialStore(),
      recognizeCaptcha: (_) async => 'a1b2',
      encryptPassword: (_, _) => 'encrypted-password',
    );

    await expectLater(
      service.loginAndFetchSemesters(
        username: 'student-id',
        password: 'plain-password',
        rememberPassword: false,
        autoRenew: false,
      ),
      throwsA(isA<ScuAuthenticationException>()),
    );

    expect(captchaRequests, 1);
    expect(tokenRequests, 1);
    service.close();
  });

  test('会话失效时只自动 OCR 登录一次并重试课表请求', () async {
    final store = _MemoryCredentialStore();
    var authRound = 0;
    var scheduleRequests = 0;
    final client = MockClient((request) async {
      switch (request.url.path) {
        case '/api/public/bff/v1.2/one_time_login/captcha':
          authRound++;
          return _jsonResponse({
            'data': {'captcha': 'AQID', 'code': 'captcha-code'},
          });
        case '/api/public/bff/v1.2/sm2_key':
          return _jsonResponse({
            'data': {'publicKey': 'public-key', 'code': 'sm2-code'},
          });
        case '/api/public/bff/v1.2/rest_token':
          return _jsonResponse({
            'success': true,
            'data': {'access_token': 'token-$authRound'},
          });
        case '/enduser/sp/sso/scdxplugin_jwt23':
          return http.Response(
            '',
            302,
            headers: {'location': 'http://zhjw.scu.edu.cn/sso-callback'},
          );
        case '/sso-callback':
          return http.Response(
            '',
            200,
            headers: {'set-cookie': 'JSESSIONID=session-$authRound; Path=/'},
          );
        case '/student/courseSelect/calendarSemesterCurriculum/index':
          return http.Response(
            '<option selected value="2025-2026-2-1">2025-2026 春季</option>',
            200,
            headers: {'content-type': 'text/html; charset=utf-8'},
          );
        case '/student/courseSelect/thisSemesterCurriculum/ajaxStudentSchedule/callback':
          scheduleRequests++;
          if (scheduleRequests == 1) {
            return http.Response('', 200);
          }
          expect(request.headers['Cookie'], 'JSESSIONID=session-2');
          return _jsonResponse({'xkxx': []});
        default:
          fail('Unexpected request: ${request.method} ${request.url.path}');
      }
    });
    final service = ScuOnlineScheduleService(
      client: client,
      credentialStore: store,
      recognizeCaptcha: (_) async => 'a1b2',
      encryptPassword: (_, _) => 'encrypted-password',
    );

    await service.loginAndFetchSemesters(
      username: 'student-id',
      password: 'plain-password',
      rememberPassword: true,
      autoRenew: true,
    );
    final schedule = await service.fetchSchedule('2025-2026-2-1');

    expect(schedule['xkxx'], isEmpty);
    expect(authRound, 2);
    expect(scheduleRequests, 2);
    service.close();
  });

  test('连续三次自动续期的认证失败会关闭自动续期', () async {
    final store = _MemoryCredentialStore();
    var tokenRequests = 0;
    final client = MockClient((request) async {
      switch (request.url.path) {
        case '/api/public/bff/v1.2/one_time_login/captcha':
          return _jsonResponse({
            'data': {'captcha': 'AQID', 'code': 'captcha-code'},
          });
        case '/api/public/bff/v1.2/sm2_key':
          return _jsonResponse({
            'data': {'publicKey': 'public-key', 'code': 'sm2-code'},
          });
        case '/api/public/bff/v1.2/rest_token':
          tokenRequests++;
          if (tokenRequests > 1) return http.Response('', 401);
          return _jsonResponse({
            'success': true,
            'data': {'access_token': 'access-token'},
          });
        case '/enduser/sp/sso/scdxplugin_jwt23':
          return http.Response(
            '',
            302,
            headers: {'location': 'http://zhjw.scu.edu.cn/sso-callback'},
          );
        case '/sso-callback':
          return http.Response('', 200);
        case '/student/courseSelect/calendarSemesterCurriculum/index':
          return http.Response(
            '<option selected value="2025-2026-2-1">2025-2026 春季</option>',
            200,
            headers: {'content-type': 'text/html; charset=utf-8'},
          );
        case '/student/courseSelect/thisSemesterCurriculum/ajaxStudentSchedule/callback':
          return http.Response('', 302);
        default:
          fail('Unexpected request: ${request.method} ${request.url.path}');
      }
    });
    final service = ScuOnlineScheduleService(
      client: client,
      credentialStore: store,
      recognizeCaptcha: (_) async => 'a1b2',
      encryptPassword: (_, _) => 'encrypted-password',
    );
    await service.loginAndFetchSemesters(
      username: 'student-id',
      password: 'plain-password',
      rememberPassword: true,
      autoRenew: true,
    );

    for (var attempt = 0; attempt < 3; attempt++) {
      await expectLater(
        service.fetchSchedule('2025-2026-2-1'),
        throwsA(isA<ScuAuthenticationException>()),
      );
    }

    expect(tokenRequests, 4);
    expect(service.autoRenewEnabled, isFalse);
    service.close();
  });
}

http.Response _jsonResponse(Object body, {int status = 200}) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

String _requestBody(http.BaseRequest request) =>
    request is http.Request ? request.body : '';

class _MemoryCredentialStore implements ScuCredentialStore {
  ScuCredentials? credentials;

  @override
  Future<ScuCredentials?> read() async => credentials;

  @override
  Future<void> write(ScuCredentials value) async {
    credentials = value;
  }

  @override
  Future<void> delete() async {
    credentials = null;
  }
}
