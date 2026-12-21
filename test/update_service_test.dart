import 'dart:convert';

import 'package:feiyang_pet/core/update_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _jsonResponse(Object body, {int status = 200}) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
    );

/// 构造 GitHub latest API 响应体。
Map<String, Object?> githubBody({
  required String tag,
  String? body,
  bool draft = false,
  bool prerelease = false,
  List<Map<String, Object?>>? assets,
}) =>
    {
      'tag_name': tag,
      'name': 'v$tag',
      'body': body,
      'draft': draft,
      'prerelease': prerelease,
      'assets': assets ?? [],
    };

/// 官网 latest.json 响应体。
Map<String, Object?> feiyangBody({
  required String version,
  String notes = '',
  String setupUrl = 'https://pet.feiyang.ac.cn/dl/FeiyangPet-v0.1.0-windows-x64-Setup.exe',
}) =>
    {
      'version': version,
      'notes': notes,
      'setupUrl': setupUrl,
    };

void main() {
  const currentVersion = '0.1.0';

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('compareVersions', () {
    test('numeric segments compare correctly', () {
      expect(compareVersions('0.2.0', '0.1.0'), greaterThan(0));
      expect(compareVersions('0.1.1', '0.1.0'), greaterThan(0));
      expect(compareVersions('1.0.0', '0.9.9'), greaterThan(0));
      expect(compareVersions('0.1.0', '0.2.0'), lessThan(0));
      expect(compareVersions('0.1.0', '0.1.0'), 0);
    });

    test('handles v prefix, +build and uneven segment counts', () {
      expect(compareVersions('v0.2.0', '0.1.0'), greaterThan(0));
      expect(compareVersions('0.1.0+1', '0.1.0'), 0);
      expect(compareVersions('0.1', '0.1.0'), 0);
      expect(compareVersions('0.1.0.1', '0.1.0'), greaterThan(0));
    });
  });

  group('UpdateService.checkForUpdate', () {
    test('both sources newer picks the higher version', () async {
      late http.Request captured;
      final client = MockClient((request) async {
        captured = request;
        if (request.url.host == 'pet.feiyang.ac.cn') {
          return _jsonResponse(feiyangBody(version: '0.2.0'));
        }
        if (request.url.host == 'api.github.com') {
          return _jsonResponse(githubBody(tag: 'v0.3.0'));
        }
        fail('Unexpected host: ${request.url.host}');
      });
      final service = UpdateService(client: client);

      final result = await service.checkForUpdate(manual: true);

      expect(result, isNotNull);
      expect(result!.latestVersion, '0.3.0');
      expect(result.source, 'github');
      expect(result.isNewer, isTrue);
      expect(result.currentVersion, currentVersion);
      expect(captured.url.host, 'api.github.com');
      service.dispose();
    });

    test('feiyang-only success works when github rate-limited', () async {
      final client = MockClient((request) async {
        if (request.url.host == 'pet.feiyang.ac.cn') {
          return _jsonResponse(feiyangBody(version: '0.2.0', notes: '修复'));
        }
        return _jsonResponse({'message': 'API rate limit exceeded'}, status: 403);
      });
      final service = UpdateService(client: client);

      final result = await service.checkForUpdate(manual: true);

      expect(result, isNotNull);
      expect(result!.latestVersion, '0.2.0');
      expect(result.source, 'feiyang');
      expect(result.notes, '修复');
      service.dispose();
    });

    test('github-only success works when feiyang fails', () async {
      final client = MockClient((request) async {
        if (request.url.host == 'pet.feiyang.ac.cn') {
          return http.Response('not found', 404);
        }
        return _jsonResponse(githubBody(
          tag: 'v0.2.0',
          assets: [
            {
              'name': 'FeiyangPet-v0.2.0-windows-x64-Setup.exe',
              'browser_download_url':
                  'https://github.com/gkxqh/Feiyang_pet/releases/download/v0.2.0/FeiyangPet-v0.2.0-windows-x64-Setup.exe',
            },
          ],
        ));
      });
      final service = UpdateService(client: client);

      final result = await service.checkForUpdate(manual: true);

      expect(result, isNotNull);
      expect(result!.latestVersion, '0.2.0');
      expect(result.source, 'github');
      expect(
        result.downloadUrl,
        contains('FeiyangPet-v0.2.0-windows-x64-Setup.exe'),
      );
      expect(result.releaseUrl, isNotNull);
      service.dispose();
    });

    test('same version is not newer', () async {
      final client = MockClient((request) async {
        if (request.url.host == 'pet.feiyang.ac.cn') {
          return _jsonResponse(feiyangBody(version: currentVersion));
        }
        return _jsonResponse(githubBody(tag: 'v$currentVersion'));
      });
      final service = UpdateService(client: client);

      final result = await service.checkForUpdate(manual: true);

      expect(result, isNotNull);
      expect(result!.isNewer, isFalse);
      service.dispose();
    });

    test('both sources fail: manual sets error, auto stays silent', () async {
      final client = MockClient((request) async => http.Response('', 500));
      final manual = UpdateService(client: client);
      final result = await manual.checkForUpdate(manual: true);

      expect(result, isNull);
      expect(manual.lastError, isNotNull);
      manual.dispose();

      // 自动模式：失败不设置 lastError（静默）。
      final auto = UpdateService(client: MockClient((request) async {
        return http.Response('', 500);
      }));
      final autoResult = await auto.checkForUpdate(manual: false);
      expect(autoResult, isNull);
      expect(auto.lastError, isNull);
      auto.dispose();
    });

    test('skipped version is flagged on later checks', () async {
      final client = MockClient((request) async {
        if (request.url.host == 'pet.feiyang.ac.cn') {
          return _jsonResponse(feiyangBody(version: '0.2.0'));
        }
        return _jsonResponse({'message': 'rate limited'}, status: 403);
      });
      final service = UpdateService(client: client);

      final first = await service.checkForUpdate(manual: true);
      expect(first!.isNewer, isTrue);
      expect(first.skipped, isFalse);

      await service.skipVersion('0.2.0');
      final second = await service.checkForUpdate(manual: true);

      expect(second!.isNewer, isTrue);
      expect(second.skipped, isTrue);
      service.dispose();
    });
  });

  group('UpdateService.maybeAutoCheck', () {
    test('skipped when auto-check disabled', () async {
      SharedPreferences.setMockInitialValues(
        <String, Object>{'update.autoCheck': false},
      );
      var requests = 0;
      final service = UpdateService(
        client: MockClient((request) async {
          requests++;
          return _jsonResponse(feiyangBody(version: '0.2.0'));
        }),
      );
      await service.load();

      final result = await service.maybeAutoCheck();

      expect(result, isNull);
      expect(requests, 0);
      service.dispose();
    });

    test('throttled within 24h of last check', () async {
      final last = DateTime.now().subtract(const Duration(hours: 2));
      SharedPreferences.setMockInitialValues(<String, Object>{
        'update.lastCheckedAt': last.millisecondsSinceEpoch,
      });
      var requests = 0;
      final service = UpdateService(
        client: MockClient((request) async {
          requests++;
          return _jsonResponse(feiyangBody(version: '0.2.0'));
        }),
      );
      await service.load();

      final result = await service.maybeAutoCheck();

      expect(result, isNull);
      expect(requests, 0);
      service.dispose();
    });

    test('runs after interval and persists lastCheckedAt', () async {
      final last = DateTime.now().subtract(const Duration(hours: 25));
      SharedPreferences.setMockInitialValues(<String, Object>{
        'update.lastCheckedAt': last.millisecondsSinceEpoch,
      });
      final service = UpdateService(
        client: MockClient((request) async {
          return _jsonResponse(feiyangBody(version: '0.2.0'));
        }),
      );
      await service.load();

      final result = await service.maybeAutoCheck();

      expect(result, isNotNull);
      expect(result!.latestVersion, '0.2.0');
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getInt('update.lastCheckedAt');
      expect(saved, isNotNull);
      expect(
        DateTime.fromMillisecondsSinceEpoch(saved!)
            .isAfter(last),
        isTrue,
      );
      service.dispose();
    });

    test('manual check bypasses auto throttle', () async {
      final last = DateTime.now();
      SharedPreferences.setMockInitialValues(<String, Object>{
        'update.lastCheckedAt': last.millisecondsSinceEpoch,
      });
      var requests = 0;
      final service = UpdateService(
        client: MockClient((request) async {
          requests++;
          return _jsonResponse(feiyangBody(version: '0.2.0'));
        }),
      );
      await service.load();

      final result = await service.checkForUpdate(manual: true);

      // 手动检查绕过节流；每次 checkForUpdate 对两个源各发一个请求。
      expect(requests, 2);
      expect(result, isNotNull);
      service.dispose();
    });
  });
}
