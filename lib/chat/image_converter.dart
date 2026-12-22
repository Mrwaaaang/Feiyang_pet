import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'web_search_client.dart';

/// 判断文件头/扩展名是否 Apple HEIC/HEIF（llama.cpp 多模态不能直接解码）。
bool isHeicImageBytes(Uint8List bytes, {String? name}) {
  final ext = name == null ? '' : p.extension(name).toLowerCase();
  if (ext == '.heic' || ext == '.heif') return true;
  if (bytes.length < 12) return false;
  final brand = String.fromCharCodes(bytes.sublist(8, 12)).toLowerCase();
  final box = String.fromCharCodes(bytes.sublist(4, 8)).toLowerCase();
  return box == 'ftyp' &&
      const {'heic', 'heix', 'hevc', 'hevx', 'heim', 'heis', 'hevm', 'hevs', 'mif1', 'msf1'}.contains(brand);
}

Future<bool> isHeicImageFile(String path) async {
  final ext = p.extension(path).toLowerCase();
  if (ext == '.heic' || ext == '.heif') return true;
  // 常见光栅格式无需读取文件头，直接原样交给多模态后端。
  if (const {'.png', '.jpg', '.jpeg', '.webp', '.bmp', '.gif'}.contains(ext)) return false;
  try {
    final raf = await File(path).open();
    try {
      final head = await raf.read(16);
      return isHeicImageBytes(head, name: path);
    } finally {
      await raf.close();
    }
  } catch (_) {
    return false;
  }
}

/// 在送入多模态模型前把 HEIC/HEIF 转成缩放后的 JPEG 临时文件；其他格式原样返回。
Future<String> prepareImageForVision(String path, {String? bridgePath}) async {
  if (!await isHeicImageFile(path)) return path;
  final bridge = resolveChatBridge(explicitPath: bridgePath);
  if (bridge == null) {
    throw const FormatException('HEIC 图片转换组件缺失，请重新安装/更新程序。');
  }
  final base = p.basenameWithoutExtension(path);
  final stamp = DateTime.now().microsecondsSinceEpoch;
  final outDir = await Directory.systemTemp.createTemp('feiyang_vision_');
  final output = p.join(outDir.path, '${stamp}_$base.jpg');
  final result = await Process.run(
    bridge,
    <String>['--convert-image', path, output],
    workingDirectory: File(bridge).parent.path,
    stdoutEncoding: utf8,
    stderrEncoding: utf8,
    runInShell: false,
  ).timeout(const Duration(seconds: 60));
  final stdout = (result.stdout ?? '').toString().trim();
  Map<String, dynamic>? decoded;
  for (final line in stdout.split(RegExp(r'\r?\n')).reversed) {
    if (line.trim().isEmpty) continue;
    try {
      final raw = jsonDecode(line);
      if (raw is Map) {
        decoded = Map<String, dynamic>.from(raw);
        break;
      }
    } catch (_) {}
  }
  if (decoded == null || decoded['ok'] != true || !await File(output).exists()) {
    final message = decoded?['error'] ?? (stdout.isEmpty ? '转换组件没有返回结果（退出码 ${result.exitCode}）' : stdout);
    throw FormatException('HEIC 图片转换失败：$message');
  }
  return output;
}
