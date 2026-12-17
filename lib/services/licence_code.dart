import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:cryptography/cryptography.dart';

/// The maths behind unit codes and licence keys. Plain Dart with no Flutter,
/// so the launcher and tool/licence_key.dart share exactly the same code.
///
/// A key is an Ed25519 signature of the unit code, so it only fits one unit
/// and can be checked without internet. Keys are made with the private key in
/// ~/car_launcher_keys: never put that in the project, the app or on GitHub.
/// The app only holds the public key, which can check keys but not make them.

/// No I, L, O or U: they are too easy to mix up on a small screen.
const _letters = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

const unitCodeLength = 8;

/// A signature's 64 bytes, five bits to a letter.
const licenceKeyLength = 103;
const _signatureLength = 64;

/// The first [length] letters of [bytes], five bits each.
String _encode(List<int> bytes, int length) {
  final out = StringBuffer();
  var buffer = 0, bits = 0;
  for (final b in bytes) {
    buffer = (buffer << 8) | b;
    bits += 8;
    while (bits >= 5 && out.length < length) {
      bits -= 5;
      out.write(_letters[(buffer >> bits) & 31]);
    }
    buffer &= (1 << bits) - 1;
    if (out.length == length) break;
  }
  if (bits > 0 && out.length < length) {
    out.write(_letters[(buffer << (5 - bits)) & 31]);
  }
  return out.toString();
}

/// The bytes of a cleaned licence key, or null when it can't be one.
Uint8List? _decodeKey(String key) {
  if (key.length != licenceKeyLength) return null;
  final out = BytesBuilder();
  var buffer = 0, bits = 0;
  for (final l in key.split('')) {
    final v = _letters.indexOf(l);
    if (v < 0) return null;
    buffer = (buffer << 5) | v;
    bits += 5;
    if (bits >= 8) {
      bits -= 8;
      out.addByte(buffer >> bits);
      buffer &= (1 << bits) - 1;
    }
  }
  // The last letter has spare bits, which are always zero.
  return buffer == 0 ? out.takeBytes() : null;
}

/// What was typed, without spaces and dashes and with look-alikes fixed.
String cleanCode(String typed) => typed
    .toUpperCase()
    .replaceAll(RegExp('[^0-9A-Z]'), '')
    .replaceAll(RegExp('[IL]'), '1')
    .replaceAll('O', '0');

/// "7KQ2M9XT" → "7KQ2-M9XT".
String groupCode(String code) => [
  for (var i = 0; i < code.length; i += 4)
    code.substring(i, i + 4 > code.length ? code.length : i + 4),
].join('-');

String _checkLetter(String body) =>
    _encode(sha256.convert(utf8.encode('valkry-check:$body')).bytes, 1);

/// The short code a unit shows. The last letter catches typing mistakes.
String unitCodeFor(String unitId) {
  final body = _encode(
    sha256.convert(utf8.encode('valkry-unit:$unitId')).bytes,
    unitCodeLength - 1,
  );
  return body + _checkLetter(body);
}

bool isUnitCode(String typed) {
  final c = cleanCode(typed);
  if (c.length != unitCodeLength) return false;
  final body = c.substring(0, unitCodeLength - 1);
  return _checkLetter(body) == c[unitCodeLength - 1];
}

final _ed25519 = Ed25519();

List<int> _message(String unitCode) =>
    utf8.encode('valkry-key-2:${cleanCode(unitCode)}');

/// The public key, for the app, that belongs to [privateKey].
Future<String> publicKeyOf(String privateKey) async {
  final pair = await _ed25519.newKeyPairFromSeed(base64Url.decode(privateKey));
  return base64Url.encode((await pair.extractPublicKey()).bytes);
}

/// The licence key for one unit. Only tool/licence_key.dart can make one, as
/// the app never has the private key.
Future<String> licenceKeyFor(String unitCode, String privateKey) async {
  final pair = await _ed25519.newKeyPairFromSeed(base64Url.decode(privateKey));
  final s = await _ed25519.sign(_message(unitCode), keyPair: pair);
  return _encode(s.bytes, licenceKeyLength);
}

Future<bool> isLicenceKey(
  String typed, {
  required String unitCode,
  required String publicKey,
}) async {
  final signature = _decodeKey(cleanCode(typed));
  if (publicKey.isEmpty || signature?.length != _signatureLength) return false;
  try {
    return await _ed25519.verify(
      _message(unitCode),
      signature: Signature(
        signature!,
        publicKey: SimplePublicKey(
          base64Url.decode(publicKey),
          type: KeyPairType.ed25519,
        ),
      ),
    );
  } on Exception {
    return false; // A public key that isn't one.
  } on ArgumentError {
    return false;
  }
}
