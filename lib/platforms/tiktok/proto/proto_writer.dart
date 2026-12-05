import 'dart:convert';
import 'dart:typed_data';

/// Minimal protobuf writer, used for heartbeats/acks (direct transport)
/// and for building test fixtures.
class ProtoWriter {
  final BytesBuilder _out = BytesBuilder(copy: false);

  ProtoWriter varint(int field, int value) {
    _key(field, 0);
    _rawVarint(value);
    return this;
  }

  ProtoWriter boolean(int field, bool value) => varint(field, value ? 1 : 0);

  ProtoWriter string(int field, String value) => bytes(field, utf8.encode(value));

  ProtoWriter bytes(int field, List<int> value) {
    _key(field, 2);
    _rawVarint(value.length);
    _out.add(value);
    return this;
  }

  ProtoWriter message(int field, ProtoWriter child) => bytes(field, child.toBytes());

  Uint8List toBytes() => _out.toBytes();

  void _key(int field, int wireType) => _rawVarint((field << 3) | wireType);

  void _rawVarint(int value) {
    // Treat as unsigned 64-bit (negative ints encode as 10 bytes, like protobuf).
    var v = value;
    for (var i = 0; i < 10; i++) {
      final low = v & 0x7f;
      v = v >>> 7;
      if (v == 0) {
        _out.addByte(low);
        return;
      }
      _out.addByte(low | 0x80);
    }
  }
}
