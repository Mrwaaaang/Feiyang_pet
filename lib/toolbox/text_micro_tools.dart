import 'dart:convert';

import 'drop_hub_models.dart';

abstract final class TextMicroTools {
  static final _whitespaceRe = RegExp(r'\s');
  static final _cjkRe = RegExp(r'[\u4E00-\u9FFF]');
  static final _enWordRe = RegExp(r'[A-Za-z0-9_]+');

  static TextStats analyze(String text) {
    if (text.isEmpty) {
      return const TextStats(
        totalChars: 0,
        nonWhitespaceChars: 0,
        chineseChars: 0,
        englishWords: 0,
        lines: 0,
      );
    }
    final totalChars = text.length;
    final nonWhitespaceChars = text.replaceAll(_whitespaceRe, '').length;
    final chineseChars = _cjkRe.allMatches(text).length;
    final englishWords = _enWordRe.allMatches(text).length;
    final lines = '\n'.allMatches(text).length + 1;
    return TextStats(
      totalChars: totalChars,
      nonWhitespaceChars: nonWhitespaceChars,
      chineseChars: chineseChars,
      englishWords: englishWords,
      lines: lines,
    );
  }

  static ({bool ok, String output}) formatJson(
    String input, {
    bool pretty = true,
  }) {
    try {
      final decoded = jsonDecode(input);
      final encoded = pretty
          ? const JsonEncoder.withIndent('  ').convert(decoded)
          : jsonEncode(decoded);
      return (ok: true, output: encoded);
    } on FormatException catch (e) {
      return (ok: false, output: 'JSON 语法错误: ${e.message}');
    } catch (e) {
      return (ok: false, output: 'JSON 解析失败: $e');
    }
  }

  static ({bool ok, String output}) unixToLocalString(String input) {
    final trimmed = input.trim();
    final raw = int.tryParse(trimmed);
    if (raw == null) {
      return (ok: false, output: '请输入有效的整数时间戳（秒或毫秒）');
    }
    final isMillis = trimmed.length >= 12;
    final dt = DateTime.fromMillisecondsSinceEpoch(isMillis ? raw : raw * 1000);
    final formatted =
        '${dt.year}-${_two(dt.month)}-${_two(dt.day)} '
        '${_two(dt.hour)}:${_two(dt.minute)}:${_two(dt.second)}';
    return (ok: true, output: '$formatted（${isMillis ? '毫秒级' : '秒级'}）');
  }

  static ({bool ok, String output}) urlEncode(String input) {
    return (ok: true, output: Uri.encodeComponent(input));
  }

  static ({bool ok, String output}) urlDecode(String input) {
    try {
      return (ok: true, output: Uri.decodeComponent(input));
    } on ArgumentError catch (e) {
      return (ok: false, output: 'URL 解码失败: ${e.message}');
    }
  }

  static ({bool ok, String output}) convertRadix(
    String input, {
    required int fromRadix,
    required int toRadix,
  }) {
    final trimmed = input.trim();
    final value = BigInt.tryParse(trimmed, radix: fromRadix);
    if (value == null) {
      return (ok: false, output: '无法按 $fromRadix 进制解析: $trimmed');
    }
    return (ok: true, output: value.toRadixString(toRadix).toUpperCase());
  }

  static String _two(int v) => v < 10 ? '0$v' : '$v';
}
