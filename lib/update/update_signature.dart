import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'update_models.dart';

/// 更新清单签名密钥 ID 与 Ed25519 公钥（base64 的 32 字节 raw 公钥）。
const String kUpdateKeyId = 'feiyang-local-v1';
const String kUpdatePublicKeyBase64 =
    'e43v4RfO/2xtdhXxGpdnhRxZ1TgckdZzt0SPsfdOXI8=';

/// 验证 `{keyId, payload(base64), signature(base64)}` 形式的清单封装。
///
/// 签名覆盖的是 payload 的原始字节，客户端先验签再解析 JSON，避免 JSON
/// 重新序列化造成规范不一致。测试可以传入自定义公钥表。
class UpdateEnvelopeVerifier {
  const UpdateEnvelopeVerifier({
    this.publicKeys = const <String, String>{
      kUpdateKeyId: kUpdatePublicKeyBase64,
    },
  });

  final Map<String, String> publicKeys;

  Future<Map<String, dynamic>> verify(String rawEnvelope) async {
    final Object? wrapper;
    try {
      wrapper = jsonDecode(rawEnvelope);
    } on FormatException {
      throw const UpdateException('更新清单不是有效的 JSON。');
    }
    if (wrapper is! Map<String, dynamic>) {
      throw const UpdateException('更新清单格式无效。');
    }
    final keyId = wrapper['keyId'];
    final payloadText = wrapper['payload'];
    final signatureText = wrapper['signature'];
    if (keyId is! String ||
        payloadText is! String ||
        signatureText is! String) {
      throw const UpdateException('更新清单缺少签名信息。');
    }
    final publicKeyText = publicKeys[keyId];
    if (publicKeyText == null) {
      throw UpdateException('更新清单使用了未知签名密钥：$keyId');
    }

    final Uint8List payload;
    final Uint8List signatureBytes;
    final Uint8List publicKeyBytes;
    try {
      payload = base64Decode(payloadText);
      signatureBytes = base64Decode(signatureText);
      publicKeyBytes = base64Decode(publicKeyText);
    } on FormatException {
      throw const UpdateException('更新清单签名编码无效。');
    }
    if (publicKeyBytes.length != 32 || signatureBytes.length != 64) {
      throw const UpdateException('更新清单签名长度无效。');
    }

    final bool valid;
    try {
      valid = await Ed25519().verify(
        payload,
        signature: Signature(
          signatureBytes,
          publicKey: SimplePublicKey(publicKeyBytes, type: KeyPairType.ed25519),
        ),
      );
    } catch (_) {
      throw const UpdateException('更新清单签名校验失败。');
    }
    if (!valid) {
      throw const UpdateException('更新清单签名校验失败，已拒绝该清单。');
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(payload));
    } on FormatException {
      throw const UpdateException('更新清单正文不是有效的 JSON。');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const UpdateException('更新清单正文格式无效。');
    }
    return decoded;
  }
}
