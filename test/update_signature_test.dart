import 'dart:convert';

import 'package:feiyang_pet/update/update_models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'update_test_support.dart';

void main() {
  test('Ed25519 签名清单通过校验并返回原始载荷', () async {
    final signer = await TestSigner.create();
    final verifier = await signer.verifier();
    final envelope = await signer.envelope({
      'version': '0.4.0',
      'build': 4,
      'notes': ['测试更新'],
    });
    final payload = await verifier.verify(envelope);
    expect(payload['version'], '0.4.0');
    expect(payload['build'], 4);
  });

  test('篡改载荷、非 JSON 与未知密钥都会被拒绝', () async {
    final signer = await TestSigner.create();
    final verifier = await signer.verifier();
    final envelope =
        jsonDecode(await signer.envelope({'version': '0.4.0', 'build': 4}))
            as Map<String, dynamic>;

    final tampered = Map<String, dynamic>.from(envelope)
      ..['payload'] = base64Encode(
        utf8.encode(jsonEncode({'version': '9.9.9', 'build': 99})),
      );
    await expectLater(
      verifier.verify(jsonEncode(tampered)),
      throwsA(
        isA<UpdateException>().having(
          (error) => error.message,
          'message',
          contains('签名校验失败'),
        ),
      ),
    );

    await expectLater(
      verifier.verify('not-json'),
      throwsA(isA<UpdateException>()),
    );

    final unknown = Map<String, dynamic>.from(envelope)..['keyId'] = 'other';
    await expectLater(
      verifier.verify(jsonEncode(unknown)),
      throwsA(
        isA<UpdateException>().having(
          (error) => error.message,
          'message',
          contains('未知签名密钥'),
        ),
      ),
    );
  });

  test('表单里的服务器地址规范化并拒绝非 HTTP(S) 或带身份信息的 URL', () {
    expect(
      normalizeUpdateServerUrl(' 192.168.1.20:8787/  ').toString(),
      'http://192.168.1.20:8787',
    );
    expect(
      normalizeUpdateServerUrl('https://updates.example.com:9443/').toString(),
      'https://updates.example.com:9443',
    );
    expect(
      () => normalizeUpdateServerUrl('ftp://192.168.1.20/'),
      throwsA(isA<UpdateException>()),
    );
    expect(
      () => normalizeUpdateServerUrl('http://user:pass@192.168.1.20:8787'),
      throwsA(isA<UpdateException>()),
    );
    expect(
      () => normalizeUpdateServerUrl('   '),
      throwsA(isA<UpdateException>()),
    );
  });
}
