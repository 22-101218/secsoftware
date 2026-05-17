/// HMAC-SHA256 request signing.
///
/// Mirror of server/middleware/hmacVerify.js so signatures match exactly.
/// Payload format:
///   METHOD + "\n" + PATH + "\n" + JSON_BODY + "\n" + TIMESTAMP_MS
library;

import 'dart:convert';
import 'package:crypto/crypto.dart';

class HmacService {
  /// Computes the hex-encoded HMAC-SHA256 signature for a request.
  /// [path] should be the path without query string (e.g. '/api/users').
  /// [body] is the request body — pass null/empty for GET requests.
  static String sign({
    required String secretHex,
    required String method,
    required String path,
    String? body,
    required int timestampMs,
  }) {
    final secretBytes = _hexDecode(secretHex);
    final payload = '${method.toUpperCase()}\n$path\n${body ?? ''}\n$timestampMs';
    final hmac = Hmac(sha256, secretBytes);
    return hmac.convert(utf8.encode(payload)).toString();
  }

  static List<int> _hexDecode(String hex) {
    final out = <int>[];
    for (var i = 0; i < hex.length; i += 2) {
      out.add(int.parse(hex.substring(i, i + 2), radix: 16));
    }
    return out;
  }
}
