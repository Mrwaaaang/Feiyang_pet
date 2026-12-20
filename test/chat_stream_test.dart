import 'dart:convert';

import 'package:feiyang_pet/chat/chat_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ChatStreamAccumulator', () {
    test('逐行累积 SSE 正文、usage，并在 [DONE] 结束', () {
      final acc = ChatStreamAccumulator();
      expect(acc.addLine(': keep-alive'), isEmpty);
      expect(
        acc.addLine(
          'data: ${jsonEncode({
            'choices': [
              {
                'delta': {'role': 'assistant', 'content': '你'},
              },
            ],
          })}',
        ),
        ['你'],
      );
      expect(
        acc.addLine(
          'data: ${jsonEncode({
            'choices': [
              {
                'delta': {'content': '好！'},
              },
            ],
          })}',
        ),
        ['好！'],
      );
      expect(
        acc.addLine(
          'data: ${jsonEncode({
            'choices': <Object>[],
            'usage': {'prompt_tokens': 21, 'completion_tokens': 9},
          })}',
        ),
        isEmpty,
      );
      expect(acc.promptTokens, 21);
      expect(acc.completionTokens, 9);
      expect(acc.addLine('data: [DONE]'), isEmpty);
      expect(acc.done, isTrue);
      expect(acc.text, '你好！');
      expect(acc.addLine('data: {broken json'), isEmpty);
    });

    test('兼容多段 content 数组、reasoning 兜底、上下文 delta 与错误事件', () {
      final acc = ChatStreamAccumulator();
      acc.addLine(
        'data: ${jsonEncode({
          'choices': [
            {
              'delta': {
                'reasoning_content': '先思考',
                'content': [
                  {'type': 'text', 'text': '正文'},
                ],
              },
            },
          ],
        })}',
      );
      expect(acc.text, '正文');

      final reasoningOnly = ChatStreamAccumulator();
      reasoningOnly.addLine(
        'data: ${jsonEncode({
          'choices': [
            {
              'delta': {'reasoning_content': '只有思考'},
            },
          ],
        })}',
      );
      reasoningOnly.addLine(
        'data: ${jsonEncode({
          'choices': [
            {
              'delta': {'content': '\n'},
            },
          ],
        })}',
      );
      expect(reasoningOnly.text, '只有思考');

      final contextOnly = ChatStreamAccumulator();
      expect(
        contextOnly.addLine(
          'data: ${jsonEncode({
            'choices': [
              {
                'delta': {'role': 'assistant'},
              },
            ],
          })}',
        ),
        isEmpty,
      );

      expect(
        () => acc.addLine(
          'data: ${jsonEncode({
            'error': {'message': '上下文超长'},
          })}',
        ),
        throwsA(
          isA<ChatException>().having(
            (error) => error.message,
            'message',
            contains('上下文超长'),
          ),
        ),
      );
    });
  });
}
