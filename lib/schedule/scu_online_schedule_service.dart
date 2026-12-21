import 'dart:async';
import 'dart:convert';
import 'dart:ffi';

import 'package:dart_sm/dart_sm.dart';
import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:scu_ocr_lite/scu_ocr_lite.dart' as ocr_lite;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:win32/win32.dart' as win32;

import 'exam_info.dart';

typedef CaptchaRecognizer = Future<String> Function(Uint8List image);
typedef PasswordEncryptor = String Function(String password, String key);

class ScuOnlineScheduleException implements Exception {
  const ScuOnlineScheduleException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ScuAuthenticationException extends ScuOnlineScheduleException {
  const ScuAuthenticationException(super.message);
}

class _ScuCaptchaRejectedException extends ScuAuthenticationException {
  const _ScuCaptchaRejectedException() : super('验证码识别不匹配。');
}

class ScuSessionExpiredException extends ScuOnlineScheduleException {
  const ScuSessionExpiredException(super.message);
}

class ScuExamPlanPrerequisiteException extends ScuOnlineScheduleException {
  const ScuExamPlanPrerequisiteException()
    : super('考表查询需要先完成教务任务（如评教或安全知识测试）。');
}

class ScuCredentials {
  const ScuCredentials({required this.username, required this.password});

  final String username;
  final String password;
}

abstract interface class ScuCredentialStore {
  Future<ScuCredentials?> read();
  Future<void> write(ScuCredentials credentials);
  Future<void> delete();
}

class WindowsScuCredentialStore implements ScuCredentialStore {
  static const _credentialName = 'FeiyangPet.SCU.Schedule';

  @override
  Future<ScuCredentials?> read() async {
    final targetName = _credentialName.toNativeUtf16();
    final credentialPointer = calloc<Pointer<win32.CREDENTIAL>>();
    try {
      // 读前显式清零 last-error，保证失败时读到的是本次调用的错误码。
      win32.SetLastError(0);
      if (win32.CredRead(
            targetName,
            win32.CRED_TYPE_GENERIC,
            0,
            credentialPointer,
          ) !=
          win32.TRUE) {
        final error = win32.GetLastError();
        // 未保存凭据是常态（ERROR_NOT_FOUND）。实测部分机器上失败时 last-error
        // 会被并发的平台调用覆盖成 0（无错误记录，如 x64/125% 缩放的新装环境），
        // 此时无法区分具体原因，按「未保存」静默处理，避免每页都报「读取失败」。
        if (error == win32.ERROR_NOT_FOUND || error == 0) return null;
        throw _credentialManagerError('读取', error);
      }

      final credential = credentialPointer.value.ref;
      if (credential.UserName.address == 0 ||
          credential.CredentialBlob.address == 0 ||
          credential.CredentialBlobSize <= 0) {
        throw const ScuOnlineScheduleException('Windows 凭据库中的保存信息无效，请重新登录。');
      }
      try {
        return ScuCredentials(
          username: credential.UserName.toDartString(),
          password: utf8.decode(
            credential.CredentialBlob.asTypedList(
              credential.CredentialBlobSize,
            ),
          ),
        );
      } on FormatException {
        throw const ScuOnlineScheduleException('Windows 凭据库中的保存信息无法解析，请重新登录。');
      }
    } finally {
      if (credentialPointer.value.address != 0) {
        win32.CredFree(credentialPointer.value);
      }
      calloc.free(credentialPointer);
      calloc.free(targetName);
    }
  }

  @override
  Future<void> write(ScuCredentials credentials) async {
    final targetName = _credentialName.toNativeUtf16();
    final username = credentials.username.toNativeUtf16();
    final passwordBytes = utf8.encode(credentials.password);
    final password = calloc<Uint8>(passwordBytes.length)
      ..asTypedList(passwordBytes.length).setAll(0, passwordBytes);
    final credential = calloc<win32.CREDENTIAL>()
      ..ref.Type = win32.CRED_TYPE_GENERIC
      ..ref.TargetName = targetName
      ..ref.Persist = win32.CRED_PERSIST_LOCAL_MACHINE
      ..ref.UserName = username
      ..ref.CredentialBlob = password
      ..ref.CredentialBlobSize = passwordBytes.length;
    try {
      if (win32.CredWrite(credential, 0) != win32.TRUE) {
        throw _credentialManagerError('写入', win32.GetLastError());
      }
    } finally {
      calloc.free(credential);
      calloc.free(password);
      calloc.free(username);
      calloc.free(targetName);
    }
  }

  @override
  Future<void> delete() async {
    final targetName = _credentialName.toNativeUtf16();
    try {
      win32.SetLastError(0);
      if (win32.CredDelete(targetName, win32.CRED_TYPE_GENERIC, 0) !=
          win32.TRUE) {
        final error = win32.GetLastError();
        // 与 read() 同因：错误码可能被并发平台调用覆盖成 0，删除不存在凭据时
        // 同样按「本来就未保存」静默处理。
        if (error == win32.ERROR_NOT_FOUND || error == 0) return;
        throw _credentialManagerError('删除', error);
      }
    } finally {
      calloc.free(targetName);
    }
  }

  static ScuOnlineScheduleException _credentialManagerError(
    String operation,
    int errorCode,
  ) => ScuOnlineScheduleException('Windows 凭据管理器$operation失败（错误码 $errorCode）。');
}

class ScuSemesterOption {
  const ScuSemesterOption({
    required this.value,
    required this.label,
    this.selected = false,
  });

  final String value;
  final String label;
  final bool selected;
}

class ScuOnlineScheduleService {
  ScuOnlineScheduleService({
    http.Client? client,
    ScuCredentialStore? credentialStore,
    CaptchaRecognizer? recognizeCaptcha,
    PasswordEncryptor? encryptPassword,
    SharedPreferences? preferences,
  }) : _client = client ?? http.Client(),
       _credentialStore = credentialStore ?? WindowsScuCredentialStore(),
       _recognizeCaptcha = recognizeCaptcha ?? _recognizeCaptchaLocally,
       _encryptPassword = encryptPassword ?? _encryptWithSm2,
       _preferences = preferences;

  static const _idBase = 'https://id.scu.edu.cn';
  static const _zhjwBase = 'http://zhjw.scu.edu.cn';
  static const _enterpriseId = 'scdx';
  static const _clientId = '1371cbeda563697537f28d99b4744a973uDKtgYqL5B';
  static const _autoRenewKey = 'schedule.scu.autoRenew';
  static const _requestTimeout = Duration(seconds: 15);
  static const _maxRedirects = 10;
  static const _maxCaptchaAttempts = 5;

  static Future<ocr_lite.OcrService>? _ocrFuture;

  final http.Client _client;
  final ScuCredentialStore _credentialStore;
  final CaptchaRecognizer _recognizeCaptcha;
  final PasswordEncryptor _encryptPassword;
  SharedPreferences? _preferences;
  final Map<String, _ScuCookie> _cookies = {};

  String? _accessToken;
  int _consecutiveRenewalFailures = 0;
  bool _autoRenewEnabled = false;
  bool _initialized = false;

  bool get autoRenewEnabled => _autoRenewEnabled;

  Future<void> initialize() async {
    if (_initialized) return;
    _preferences ??= await SharedPreferences.getInstance();
    _autoRenewEnabled = _preferences!.getBool(_autoRenewKey) ?? false;
    _initialized = true;
  }

  Future<ScuCredentials?> loadSavedCredentials() => _credentialStore.read();

  Future<void> setAutoRenewEnabled(bool enabled) async {
    await initialize();
    if (enabled && await _credentialStore.read() == null) {
      throw const ScuOnlineScheduleException('请先勾选并保存密码，才能启用自动续期。');
    }
    final saved = await _preferences!.setBool(_autoRenewKey, enabled);
    if (!saved) {
      throw const ScuOnlineScheduleException('无法保存自动续期设置。');
    }
    _autoRenewEnabled = enabled;
  }

  Future<List<ScuSemesterOption>> loginAndFetchSemesters({
    required String username,
    required String password,
    required bool rememberPassword,
    required bool autoRenew,
  }) async {
    await initialize();
    final account = username.trim();
    if (account.isEmpty || password.isEmpty) {
      throw const ScuAuthenticationException('请输入学号和密码。');
    }

    _accessToken = null;
    _cookies.clear();
    await _authenticate(account, password);
    final semesters = await _fetchSemesters();

    if (rememberPassword) {
      await _credentialStore.write(
        ScuCredentials(username: account, password: password),
      );
    } else {
      await _credentialStore.delete();
    }
    await setAutoRenewEnabled(rememberPassword && autoRenew);
    _consecutiveRenewalFailures = 0;

    return semesters;
  }

  Future<List<ScuSemesterOption>> fetchSemesters() async {
    await initialize();
    return _withAutoRenew(_fetchSemesters);
  }

  Future<Map<String, dynamic>> fetchSchedule(String planCode) async {
    await initialize();
    if (!RegExp(r'^\d{4}-\d{4}(?:-\d+)+$').hasMatch(planCode)) {
      throw const ScuOnlineScheduleException('学期编号格式无效。');
    }
    return _withAutoRenew(() => _fetchSchedule(planCode));
  }

  Future<List<ExamInfo>> fetchExamPlan() async {
    await initialize();
    return _withAutoRenew(_fetchExamPlan);
  }

  Future<void> clearSavedCredentials() async {
    await setAutoRenewEnabled(false);
    await _credentialStore.delete();
  }

  Future<void> clearSession({bool clearSavedCredentials = false}) async {
    _accessToken = null;
    _cookies.clear();
    if (clearSavedCredentials) {
      await this.clearSavedCredentials();
    }
  }

  void close() => _client.close();

  Future<T> _withAutoRenew<T>(Future<T> Function() action) async {
    try {
      final result = await action();
      _consecutiveRenewalFailures = 0;
      return result;
    } on ScuSessionExpiredException {
      if (!_autoRenewEnabled) rethrow;
      final credentials = await _credentialStore.read();
      if (credentials == null) {
        await setAutoRenewEnabled(false);
        throw const ScuSessionExpiredException('教务会话已过期，请重新登录；未找到可用于自动续期的凭据。');
      }

      try {
        _accessToken = null;
        _cookies.clear();
        await _authenticate(credentials.username, credentials.password);
      } on ScuAuthenticationException {
        _consecutiveRenewalFailures++;
        if (_consecutiveRenewalFailures >= 3) {
          await setAutoRenewEnabled(false);
          throw const ScuAuthenticationException(
            '自动续期连续失败，已暂停自动续期。请检查账号密码后手动重新登录。',
          );
        }
        throw const ScuAuthenticationException('自动续期失败，请检查网络或稍后重试。');
      }

      try {
        final result = await action();
        _consecutiveRenewalFailures = 0;
        return result;
      } on ScuSessionExpiredException {
        throw const ScuSessionExpiredException(
          '重新登录后教务系统仍拒绝会话，请稍后重试或使用 JSON 导入。',
        );
      }
    }
  }

  Future<void> _authenticate(String username, String password) async {
    for (var attempt = 0; attempt < _maxCaptchaAttempts; attempt++) {
      try {
        final token = await _requestAccessToken(username, password);
        await _bindZhjwSession(token);
        _accessToken = token;
        return;
      } on _ScuCaptchaRejectedException {
        if (attempt + 1 == _maxCaptchaAttempts) {
          throw const ScuAuthenticationException(
            '验证码 OCR 连续识别失败，请稍后重试或使用 JSON 导入。',
          );
        }
      }
    }
  }

  Future<String> _requestAccessToken(String username, String password) async {
    final captcha = await _fetchCaptcha();
    final captchaText = (await _recognizeCaptcha(captcha.image)).trim();
    if (captchaText.isEmpty) {
      throw const ScuAuthenticationException('验证码识别结果为空，请重试。');
    }

    final keyResponse = await _send(
      'POST',
      Uri.parse('$_idBase/api/public/bff/v1.2/sm2_key'),
      headers: _idHeaders,
      body: '{}',
    );
    if (keyResponse.statusCode < 200 || keyResponse.statusCode >= 300) {
      throw const ScuOnlineScheduleException('无法获取统一认证加密公钥。');
    }
    final keyData = _jsonObject(keyResponse.body)['data'];
    if (keyData is! Map<String, dynamic>) {
      throw const ScuOnlineScheduleException('统一认证公钥响应格式无效。');
    }
    final publicKey = keyData['publicKey']?.toString();
    final sm2Code = keyData['code']?.toString();
    if (publicKey == null || sm2Code == null) {
      throw const ScuOnlineScheduleException('统一认证公钥字段缺失。');
    }

    final encryptedPassword = _encryptPassword(password, publicKey);
    final tokenResponse = await _send(
      'POST',
      Uri.parse('$_idBase/api/public/bff/v1.2/rest_token'),
      headers: _idHeaders,
      body: jsonEncode({
        'client_id': _clientId,
        'grant_type': 'password',
        'scope': 'read',
        'username': username,
        'password': encryptedPassword,
        '_enterprise_id': _enterpriseId,
        'sm2_code': sm2Code,
        'cap_code': captcha.code,
        'cap_text': captchaText,
      }),
    );
    if (tokenResponse.statusCode == 400 ||
        tokenResponse.statusCode == 401 ||
        tokenResponse.statusCode == 403) {
      if (tokenResponse.body.toLowerCase().contains('invalid_captcha')) {
        throw const _ScuCaptchaRejectedException();
      }
      throw const ScuAuthenticationException('账号或密码未通过。');
    }
    if (tokenResponse.statusCode < 200 || tokenResponse.statusCode >= 300) {
      throw const ScuOnlineScheduleException('统一认证服务暂不可用。');
    }
    final tokenResult = tokenResponse.body.isEmpty
        ? const <String, dynamic>{}
        : _jsonObject(tokenResponse.body);
    if (_isInvalidCaptcha(tokenResult, tokenResponse.body)) {
      throw const _ScuCaptchaRejectedException();
    }
    final tokenData = tokenResult['data'];
    final token = tokenData is Map<String, dynamic>
        ? tokenData['access_token']?.toString()
        : null;
    if (tokenResult['success'] != true || token == null || token.isEmpty) {
      throw const ScuAuthenticationException('账号、密码或验证码未通过。');
    }
    return token;
  }

  Future<_Captcha> _fetchCaptcha() async {
    final uri = Uri.parse('$_idBase/api/public/bff/v1.2/one_time_login/captcha')
        .replace(
          queryParameters: {
            '_enterprise_id': _enterpriseId,
            'timestamp': DateTime.now().millisecondsSinceEpoch.toString(),
          },
        );
    final response = await _send('GET', uri, headers: _idHeaders);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw const ScuOnlineScheduleException('无法获取登录验证码。');
    }
    final data = _jsonObject(response.body)['data'];
    if (data is! Map<String, dynamic>) {
      throw const ScuOnlineScheduleException('验证码响应格式无效。');
    }
    final encoded =
        (data['captcha'] ??
                data['image'] ??
                data['img'] ??
                data['captchaImage'])
            ?.toString();
    final code = data['code']?.toString();
    if (encoded == null || code == null || code.isEmpty) {
      throw const ScuOnlineScheduleException('验证码字段缺失。');
    }
    final comma = encoded.indexOf(',');
    final base64Data = comma < 0 ? encoded : encoded.substring(comma + 1);
    try {
      return _Captcha(code: code, image: base64Decode(base64Data));
    } on FormatException {
      throw const ScuOnlineScheduleException('验证码图片数据无效。');
    }
  }

  Future<void> _bindZhjwSession(String token) async {
    var current = Uri.parse(
      '$_idBase/enduser/sp/sso/scdxplugin_jwt23'
      '?enterpriseId=$_enterpriseId&target_url=index',
    );
    for (var hop = 0; hop <= _maxRedirects; hop++) {
      if (!_isAllowedSsoUri(current)) {
        throw const ScuOnlineScheduleException('教务 SSO 重定向地址不受信任。');
      }
      final headers = <String, String>{
        'Accept': 'text/html,application/xhtml+xml,*/*',
        'User-Agent': _userAgent,
        if (current.host == 'id.scu.edu.cn') 'Authorization': 'Bearer $token',
      };
      final response = await _send('GET', current, headers: headers);
      if (response.statusCode >= 300 && response.statusCode < 400) {
        final location = response.headers['location'];
        if (location == null) {
          throw const ScuOnlineScheduleException('教务 SSO 重定向缺少目标地址。');
        }
        current = current.resolve(location);
        continue;
      }
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw const ScuAuthenticationException('统一认证会话已失效。');
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw const ScuOnlineScheduleException('建立教务会话失败。');
      }
      return;
    }
    throw const ScuOnlineScheduleException('教务 SSO 重定向次数超出限制。');
  }

  Future<List<ScuSemesterOption>> _fetchSemesters() async {
    if (_accessToken == null) {
      throw const ScuSessionExpiredException('请先登录统一认证。');
    }
    final response = await _send(
      'GET',
      Uri.parse(
        '$_zhjwBase/student/courseSelect/calendarSemesterCurriculum/index',
      ),
      headers: {
        'Accept': 'text/html,*/*',
        'Referer': '$_zhjwBase/',
        'User-Agent': _userAgent,
      },
    );
    _checkZhjwResponse(response);
    final semesters = parseSemesterOptions(response.body);
    if (semesters.isEmpty) {
      if (_looksLikeLoginPage(response.body)) {
        throw const ScuSessionExpiredException('教务会话已过期。');
      }
      throw const ScuOnlineScheduleException('教务页面没有可选学期。');
    }
    return semesters;
  }

  Future<Map<String, dynamic>> _fetchSchedule(String planCode) async {
    if (_accessToken == null) {
      throw const ScuSessionExpiredException('请先登录统一认证。');
    }
    final response = await _send(
      'POST',
      Uri.parse(
        '$_zhjwBase/student/courseSelect/thisSemesterCurriculum/'
        'ajaxStudentSchedule/callback',
      ),
      headers: {
        'Accept': 'application/json, text/javascript, */*; q=0.01',
        'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
        'Referer':
            '$_zhjwBase/student/courseSelect/calendarSemesterCurriculum/index',
        'User-Agent': _userAgent,
        'X-Requested-With': 'XMLHttpRequest',
      },
      body: Uri(queryParameters: {'planCode': planCode}).query,
    );
    _checkZhjwResponse(response);
    if (_looksLikeLoginPage(response.body)) {
      throw const ScuSessionExpiredException('教务会话已过期。');
    }
    final data = _jsonObject(response.body);
    if (data['xkxx'] is! List) {
      throw const ScuOnlineScheduleException('教务课表响应缺少 xkxx 数据。');
    }
    return data;
  }

  Future<List<ExamInfo>> _fetchExamPlan() async {
    final response = await _send(
      'GET',
      Uri.parse('$_zhjwBase/student/examinationManagement/examPlan/index'),
      headers: {
        'Accept':
            'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
        'Referer': '$_zhjwBase/',
        'User-Agent': _userAgent,
      },
    );
    _checkZhjwResponse(response);
    final exams = parseExamCardsHtml(response.body);
    if (exams.isNotEmpty) {
      return exams;
    }
    if (hasExamPlanPrerequisite(response.body)) {
      throw const ScuExamPlanPrerequisiteException();
    }
    final isExamPage =
        response.body.contains('examPlan') ||
        response.body.contains('考试安排') ||
        response.body.contains('widget-box');
    if (!isExamPage && _looksLikeLoginPage(response.body)) {
      throw const ScuSessionExpiredException('教务会话已过期。');
    }
    return exams;
  }

  Future<http.Response> _send(
    String method,
    Uri uri, {
    Map<String, String> headers = const {},
    String? body,
  }) async {
    final request = http.Request(method, uri)
      ..followRedirects = false
      ..headers.addAll(headers);
    if (body != null) request.body = body;

    final cookie = _cookieHeader(uri);
    if (cookie.isNotEmpty) request.headers['Cookie'] = cookie;

    try {
      final streamed = await _client.send(request).timeout(_requestTimeout);
      final response = await http.Response.fromStream(
        streamed,
      ).timeout(_requestTimeout);
      _storeCookies(uri, response);
      return response;
    } on TimeoutException {
      throw const ScuOnlineScheduleException('网络请求超时，请检查网络后重试。');
    } on http.ClientException {
      throw const ScuOnlineScheduleException('网络请求失败，请检查网络后重试。');
    }
  }

  void _storeCookies(Uri uri, http.Response response) {
    for (final header
        in response.headersSplitValues['set-cookie'] ?? const []) {
      final parts = header.split(';').map((part) => part.trim()).toList();
      if (parts.isEmpty) continue;
      final pair = parts.first;
      final equals = pair.indexOf('=');
      if (equals <= 0) continue;

      final name = pair.substring(0, equals).trim();
      final value = pair.substring(equals + 1).trim();
      var path = '/';
      var secure = false;
      var maxAgeZero = false;
      var allowedDomain = true;
      for (final attribute in parts.skip(1)) {
        final separator = attribute.indexOf('=');
        final key =
            (separator < 0 ? attribute : attribute.substring(0, separator))
                .toLowerCase();
        final attributeValue = separator < 0
            ? ''
            : attribute.substring(separator + 1);
        if (key == 'domain' && attributeValue.isNotEmpty) {
          final domain = attributeValue.replaceFirst(RegExp(r'^\.'), '');
          if (domain.toLowerCase() != uri.host.toLowerCase()) {
            allowedDomain = false;
            break;
          }
        } else if (key == 'path' && attributeValue.startsWith('/')) {
          path = attributeValue;
        } else if (key == 'secure') {
          secure = true;
        } else if (key == 'max-age' && attributeValue == '0') {
          maxAgeZero = true;
        }
      }
      if (!allowedDomain) continue;

      final key = '${uri.host}|$path|$name';
      if (maxAgeZero || value.isEmpty) {
        _cookies.remove(key);
      } else {
        _cookies[key] = _ScuCookie(
          host: uri.host,
          path: path,
          name: name,
          value: value,
          secure: secure,
        );
      }
    }
  }

  String _cookieHeader(Uri uri) {
    final matching = _cookies.values.where(
      (cookie) =>
          cookie.host == uri.host &&
          _cookiePathMatches(uri.path, cookie.path) &&
          (!cookie.secure || uri.scheme == 'https'),
    );
    return matching
        .map((cookie) => '${cookie.name}=${cookie.value}')
        .join('; ');
  }

  static bool _cookiePathMatches(String requestPath, String cookiePath) =>
      requestPath == cookiePath ||
      requestPath.startsWith(
        cookiePath.endsWith('/') ? cookiePath : '$cookiePath/',
      );

  void _checkZhjwResponse(http.Response response) {
    if (response.statusCode == 401 ||
        response.statusCode == 403 ||
        (response.statusCode >= 300 && response.statusCode < 400) ||
        response.body.trim().isEmpty) {
      throw const ScuSessionExpiredException('教务会话已过期。');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw const ScuOnlineScheduleException('教务系统暂时无法响应请求。');
    }
  }

  static List<ScuSemesterOption> parseSemesterOptions(String html) {
    final options = RegExp(
      r'<option\b([^>]*)>(.*?)</option\s*>',
      caseSensitive: false,
      dotAll: true,
    ).allMatches(html);
    final semesters = <ScuSemesterOption>[];
    for (final option in options) {
      final attributes = option.group(1)!;
      final valueMatch = RegExp(
        r'''value\s*=\s*["']?([^"'>\s]+)''',
        caseSensitive: false,
      ).firstMatch(attributes);
      if (valueMatch == null) continue;
      final label = _decodeHtml(
        option.group(2)!.replaceAll(RegExp(r'<[^>]*>'), '').trim(),
      );
      if (label.isEmpty) continue;
      semesters.add(
        ScuSemesterOption(
          value: valueMatch.group(1)!,
          label: label,
          selected: RegExp(
            r'\bselected(?:\s|=|$)',
            caseSensitive: false,
          ).hasMatch(attributes),
        ),
      );
    }
    return semesters;
  }

  static String _decodeHtml(String value) => value
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&#160;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>');

  static bool _isInvalidCaptcha(Map<String, dynamic> response, String body) {
    const errorFields = ['error', 'error_code', 'code', 'message', 'msg'];
    final values = [
      for (final key in errorFields)
        if (response[key] != null) response[key].toString().toLowerCase(),
    ];
    return values.contains('invalid_captcha') ||
        body.toLowerCase().contains('invalid_captcha');
  }

  static bool _looksLikeLoginPage(String body) {
    final lower = body.toLowerCase();
    if (lower.contains('id.scu.edu.cn') ||
        body.contains('统一身份认证') ||
        body.contains('请先登录')) {
      return true;
    }
    return lower.contains('<form') &&
        (lower.contains('password') ||
            lower.contains('login') ||
            body.contains('密码'));
  }

  static bool _isAllowedSsoUri(Uri uri) =>
      (uri.scheme == 'https' &&
          uri.host == 'id.scu.edu.cn' &&
          (uri.port == 443 || uri.hasPort == false)) ||
      (uri.scheme == 'http' &&
          uri.host == 'zhjw.scu.edu.cn' &&
          (uri.port == 80 || uri.hasPort == false));

  static Map<String, dynamic> _jsonObject(String source) {
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException {
      throw const ScuOnlineScheduleException('服务器返回了无效 JSON 数据。');
    }
    if (decoded is Map<String, dynamic>) return decoded;
    throw const ScuOnlineScheduleException('服务器返回了无法识别的数据。');
  }

  static final _idHeaders = <String, String>{
    'Accept': 'application/json, text/plain, */*',
    'Content-Type': 'application/json;charset=UTF-8',
    'Origin': _idBase,
    'Referer': '$_idBase/frontend/login',
    'User-Agent': _userAgent,
  };

  static const _userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
      'AppleWebKit/537.36 (KHTML, like Gecko) '
      'Chrome/131.0.0.0 Safari/537.36 Edg/131.0.0.0';

  static Future<ocr_lite.OcrService> _loadOcr() async {
    final model = await rootBundle.load(
      'packages/scu_ocr_lite/assets/model.scuocr',
    );
    final service = ocr_lite.OcrService();
    await service.initializeFromBytes(model.buffer.asUint8List());
    return service;
  }

  static Future<String> _recognizeCaptchaLocally(Uint8List image) async {
    final service = await (_ocrFuture ??= _loadOcr());
    return service.recognizeAsync(image);
  }

  static String _encryptWithSm2(String password, String publicKeyBase64) {
    final publicKeyBytes = base64Decode(publicKeyBase64);
    if (publicKeyBytes.length != 64 &&
        !(publicKeyBytes.length == 65 && publicKeyBytes.first == 0x04)) {
      throw const FormatException('SM2 公钥长度无效。');
    }
    final point = publicKeyBytes.first == 0x04
        ? publicKeyBytes
        : <int>[0x04, ...publicKeyBytes];
    final publicKeyHex = point
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    final cipherHex = SM2.encrypt(password, publicKeyHex, cipherMode: C1C2C3);
    final cipherBytes = <int>[0x04];
    for (var index = 0; index < cipherHex.length; index += 2) {
      cipherBytes.add(
        int.parse(cipherHex.substring(index, index + 2), radix: 16),
      );
    }
    return base64Encode(cipherBytes);
  }
}

class _Captcha {
  const _Captcha({required this.code, required this.image});

  final String code;
  final Uint8List image;
}

class _ScuCookie {
  const _ScuCookie({
    required this.host,
    required this.path,
    required this.name,
    required this.value,
    required this.secure,
  });

  final String host;
  final String path;
  final String name;
  final String value;
  final bool secure;
}
