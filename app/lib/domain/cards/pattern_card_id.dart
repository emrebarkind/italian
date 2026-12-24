import 'dart:convert';
import 'dart:typed_data';

/// Card id for a pattern sentence: `p_` and the first 12 hex digits of the
/// SHA-1 of the trimmed text. Same as `patternCardId` in
/// functions/src/chat/postCallWebhook.ts, so a sentence saved from a lesson
/// and the same sentence corrected in chat are one card.
String patternCardId(String sentence) =>
    'p_${sha1Hex(sentence.trim()).substring(0, 12)}';

/// SHA-1 of the UTF-8 bytes of [text], as 40 lowercase hex digits. Written
/// out here because the app takes no extra package for one hash.
String sha1Hex(String text) {
  final bytes = utf8.encode(text);
  final bitLength = bytes.length * 8;
  // Message, 0x80, zero padding, then the 64-bit length: a multiple of 64.
  final padded = Uint8List(((bytes.length + 8) ~/ 64 + 1) * 64)
    ..setAll(0, bytes);
  padded[bytes.length] = 0x80;
  final view = ByteData.sublistView(padded);
  view.setUint32(padded.length - 8, bitLength ~/ 0x100000000);
  view.setUint32(padded.length - 4, bitLength & 0xffffffff);

  int rotl(int x, int n) => ((x << n) | (x >> (32 - n))) & 0xffffffff;
  var h0 = 0x67452301;
  var h1 = 0xefcdab89;
  var h2 = 0x98badcfe;
  var h3 = 0x10325476;
  var h4 = 0xc3d2e1f0;
  final w = List<int>.filled(80, 0);
  for (var block = 0; block < padded.length; block += 64) {
    for (var i = 0; i < 16; i++) {
      w[i] = view.getUint32(block + i * 4);
    }
    for (var i = 16; i < 80; i++) {
      w[i] = rotl(w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16], 1);
    }
    var a = h0, b = h1, c = h2, d = h3, e = h4;
    for (var i = 0; i < 80; i++) {
      final int f, k;
      if (i < 20) {
        f = (b & c) | ((~b & 0xffffffff) & d);
        k = 0x5a827999;
      } else if (i < 40) {
        f = b ^ c ^ d;
        k = 0x6ed9eba1;
      } else if (i < 60) {
        f = (b & c) | (b & d) | (c & d);
        k = 0x8f1bbcdc;
      } else {
        f = b ^ c ^ d;
        k = 0xca62c1d6;
      }
      final temp = (rotl(a, 5) + f + e + k + w[i]) & 0xffffffff;
      e = d;
      d = c;
      c = rotl(b, 30);
      b = a;
      a = temp;
    }
    h0 = (h0 + a) & 0xffffffff;
    h1 = (h1 + b) & 0xffffffff;
    h2 = (h2 + c) & 0xffffffff;
    h3 = (h3 + d) & 0xffffffff;
    h4 = (h4 + e) & 0xffffffff;
  }
  return [
    h0,
    h1,
    h2,
    h3,
    h4,
  ].map((h) => h.toRadixString(16).padLeft(8, '0')).join();
}
