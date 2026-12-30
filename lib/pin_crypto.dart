import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

class PinCrypto {
  static const int iterations = 120000;

  static Uint8List randomSalt() {
    final rng = Random.secure();
    return Uint8List.fromList(List<int>.generate(16, (_) => rng.nextInt(256)));
  }

  static String hashPin(String pin, Uint8List salt) {
    return base64Encode(_pbkdf2(utf8.encode(pin), salt, iterations, 32));
  }

  static bool verifyPin(String pin, String saltBase64, String hashBase64) {
    final salt = base64Decode(saltBase64);
    final expected = base64Decode(hashBase64);
    final actual = _pbkdf2(utf8.encode(pin), salt, iterations, expected.length);
    if (actual.length != expected.length) return false;
    var diff = 0;
    for (var i = 0; i < actual.length; i++) {
      diff |= actual[i] ^ expected[i];
    }
    return diff == 0;
  }

  static bool isFourDigitPin(String pin) => RegExp(r'^\d{4}$').hasMatch(pin);
}

Uint8List _pbkdf2(List<int> password, List<int> salt, int iterations, int dkLen) {
  final hmac = Hmac(sha256, password);
  final block = Uint8List(salt.length + 4);
  block.setAll(0, salt);
  block[salt.length + 3] = 1;
  var u = hmac.convert(block).bytes;
  final t = List<int>.from(u);
  for (var i = 1; i < iterations; i++) {
    u = hmac.convert(u).bytes;
    for (var k = 0; k < t.length; k++) {
      t[k] ^= u[k];
    }
  }
  return Uint8List.fromList(t.sublist(0, dkLen));
}
