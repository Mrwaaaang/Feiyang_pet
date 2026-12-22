import 'package:feiyang_pet/chat/chat_service.dart';
import 'package:flutter_test/flutter_test.dart';

ChatTurn _user(String text, {String? imagePath}) =>
    ChatTurn(fromUser: true, text: text, imagePath: imagePath);
ChatTurn _assistant(String text) => ChatTurn(fromUser: false, text: text);

void main() {
  test('连续失败留下的两条相同 user 消息合并去重', () {
    final out = normalizeAlternatingTurns([
      _user('今天天气怎么样'),
      _user('今天天气怎么样'),
    ]);
    expect(out, hasLength(1));
    expect(out.single.fromUser, isTrue);
    expect(out.single.text, '今天天气怎么样');
  });

  test('连续不同 user 合并为一条，保证严格交替', () {
    final out = normalizeAlternatingTurns([
      _user('第一个问题'),
      _assistant('第一个回答'),
      _user('失败的问题'),
      _user('新问题'),
    ]);
    expect(out.map((t) => t.fromUser).toList(), [true, false, true]);
    expect(out[2].text, '失败的问题\n\n新问题');
  });

  test('丢弃空 assistant 合并相邻 user；丢弃开头孤立 assistant；保留图片', () {
    final out = normalizeAlternatingTurns([
      _assistant('孤立的回答'),
      _user('问题一', imagePath: 'C:/tmp/a.jpg'),
      _assistant('   '),
      _user('问题二'),
      _assistant('回答'),
      _user('问题三'),
    ]);
    expect(out.map((t) => t.fromUser).toList(), [true, false, true]);
    expect(out.first.text, '问题一\n\n问题二');
    expect(out.first.imagePath, 'C:/tmp/a.jpg');
    expect(out.last.text, '问题三');
  });
}
