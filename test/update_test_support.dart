import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';
import 'package:feiyang_pet/update/update_signature.dart';

class TestSigner {
  TestSigner._(this._keyPair, this.keyId);

  final SimpleKeyPair _keyPair;
  final String keyId;

  static Future<TestSigner> create({String keyId = 'test-key'}) async {
    final keyPair = await Ed25519().newKeyPair();
    return TestSigner._(keyPair, keyId);
  }

  Future<String> get publicKeyBase64 async {
    final publicKey = await _keyPair.extractPublicKey();
    return base64Encode(publicKey.bytes);
  }

  Future<UpdateEnvelopeVerifier> verifier() async {
    return UpdateEnvelopeVerifier(publicKeys: {keyId: await publicKeyBase64});
  }

  Future<String> envelope(Map<String, dynamic> payload) async {
    final raw = utf8.encode(jsonEncode(payload));
    final signature = await Ed25519().sign(raw, keyPair: _keyPair);
    return jsonEncode({
      'schema': 1,
      'keyId': keyId,
      'payload': base64Encode(raw),
      'signature': base64Encode(signature.bytes),
    });
  }
}

Uint8List buildZip(Map<String, List<int>> files) {
  final archive = Archive();
  for (final entry in files.entries) {
    archive.addFile(ArchiveFile.bytes(entry.key, entry.value));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

String sha256Hex(List<int> bytes) => sha256.convert(bytes).toString();

Directory makeTestDir(String prefix) {
  final dir = Directory(
    '${Directory.current.path}${Platform.pathSeparator}build'
    '${Platform.pathSeparator}test_tmp'
    '${Platform.pathSeparator}$prefix-${DateTime.now().microsecondsSinceEpoch}',
  );
  dir.createSync(recursive: true);
  return dir;
}
