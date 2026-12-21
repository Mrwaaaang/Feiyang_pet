import 'dart:convert';

import 'package:feiyang_pet/plugins/plugin_runner.dart';
import 'package:feiyang_pet/plugins/plugin_spec.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parsePluginEventLine', () {
    test('parses a progress event with file and status fields', () {
      final event = parsePluginEventLine(
        jsonEncode({
          'event': 'progress',
          'current': 2,
          'total': 5,
          'file': 'a.pdf',
          'status': 'ok',
          'output': 'out/a_clean.pdf',
          'message': '已清理 3 处水印元素',
        }),
      );
      expect(event, isA<PluginProgressEvent>());
      final progress = event! as PluginProgressEvent;
      expect(progress.current, 2);
      expect(progress.total, 5);
      expect(progress.fileName, 'a.pdf');
      expect(progress.status, 'ok');
      expect(progress.outputPath, 'out/a_clean.pdf');
      expect(progress.message, '已清理 3 处水印元素');
    });

    test('parses a result event with summary and outputs', () {
      final event = parsePluginEventLine(
        jsonEncode({
          'event': 'result',
          'status': 'partial',
          'summary': {'success': 3, 'skipped': 1, 'errors': 1},
          'outputs': ['out/cleaned'],
          'message': '完成',
        }),
      );
      expect(event, isA<PluginResultEvent>());
      final result = event! as PluginResultEvent;
      expect(result.status, 'partial');
      expect(result.summaryInt('success'), 3);
      expect(result.summaryInt('skipped'), 1);
      expect(result.summaryInt('errors'), 1);
      expect(result.outputs, ['out/cleaned']);
      expect(result.message, '完成');
    });

    test('tolerates unknown events, malformed lines, and empty lines', () {
      expect(parsePluginEventLine('{"event": "future_thing", "x": 1}'), isNull);
      expect(parsePluginEventLine('not json at all'), isNull);
      expect(parsePluginEventLine('   '), isNull);
      expect(parsePluginEventLine('{"event": 42}'), isNull);
    });
  });

  group('buildPluginRequest', () {
    test('carries protocol, plugin, action and params', () {
      final request = buildPluginRequest(
        pluginId: 'csmark_remover',
        actionId: 'clean_pdf_watermark',
        inputs: const ['/tmp/a.pdf', '/tmp/b.pdf'],
        outputDir: '/tmp/out',
      );
      expect(request['protocol'], FeiyangPluginManifest.supportedProtocolVersion);
      expect(request['plugin'], 'csmark_remover');
      expect(request['action'], 'clean_pdf_watermark');
      final params = request['params']! as Map<String, Object?>;
      expect(params['inputs'], ['/tmp/a.pdf', '/tmp/b.pdf']);
      expect(params['outputDir'], '/tmp/out');
    });

    test('outputDir defaults to null and extra params pass through', () {
      final request = buildPluginRequest(
        pluginId: 'demo',
        actionId: 'act',
        inputs: const <String>[],
        extraParams: const {'suffix': '_clean'},
      );
      final params = request['params']! as Map<String, Object?>;
      expect(params['outputDir'], isNull);
      expect(params['suffix'], '_clean');
    });
  });
}
