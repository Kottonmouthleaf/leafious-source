import 'dart:convert';
import 'dart:typed_data';

/// Minimal, schema-less protobuf reader.
///
/// TikTok changes its LIVE protobuf schema often. Instead of generated code
/// (which breaks on every change), we read fields by number and pick only
/// what we need. Unknown fields are skipped, so new TikTok fields never crash
/// decoding.
class ProtoMessage {
  ProtoMessage._(this._fields);

  final Map<int, List<_Field>> _fields;

  static ProtoMessage decode(List<int> data) {
    final bytes = data is Uint8List ? data : Uint8List.fromList(data);
    final fields = <int, List<_Field>>{};
    var pos = 0;
    while (pos < bytes.length) {
      final (key, keyLen) = _readVarint(bytes, pos);
      pos += keyLen;
      final number = key >>> 3;
      final wireType = key & 0x7;
      if (number == 0) throw const FormatException('protobuf field number 0');
      _Field field;
      switch (wireType) {
        case 0: // varint
          final (v, len) = _readVarint(bytes, pos);
          pos += len;
          field = _Field(wireType, varint: v);
        case 1: // fixed64
          _need(bytes, pos, 8);
          final v = ByteData.sublistView(bytes, pos, pos + 8).getInt64(0, Endian.little);
          pos += 8;
          field = _Field(wireType, varint: v);
        case 2: // length-delimited
          final (len, lenLen) = _readVarint(bytes, pos);
          pos += lenLen;
          if (len < 0) throw const FormatException('negative length');
          _need(bytes, pos, len);
          field = _Field(wireType, bytes: Uint8List.sublistView(bytes, pos, pos + len));
          pos += len;
        case 5: // fixed32
          _need(bytes, pos, 4);
          final v = ByteData.sublistView(bytes, pos, pos + 4).getInt32(0, Endian.little);
          pos += 4;
          field = _Field(wireType, varint: v);
        default:
          throw FormatException('unsupported wire type $wireType');
      }
      (fields[number] ??= []).add(field);
    }
    return ProtoMessage._(fields);
  }

  /// Like [decode] but returns null instead of throwing.
  static ProtoMessage? tryDecode(List<int>? data) {
    if (data == null) return null;
    try {
      return decode(data);
    } on FormatException {
      return null;
    } on RangeError {
      return null;
    }
  }

  bool has(int n) => _fields.containsKey(n);
  Iterable<int> get fieldNumbers => _fields.keys;

  int int64(int n, [int fallback = 0]) {
    final f = _last(n);
    return (f != null && f.varint != null) ? f.varint! : fallback;
  }

  bool boolean(int n) => int64(n) != 0;

  String str(int n, [String fallback = '']) {
    final f = _last(n);
    if (f?.bytes == null) return fallback;
    return utf8.decode(f!.bytes!, allowMalformed: true);
  }

  List<String> strs(int n) => [
        for (final f in _fields[n] ?? const <_Field>[])
          if (f.bytes != null) utf8.decode(f.bytes!, allowMalformed: true),
      ];

  Uint8List? bytes(int n) => _last(n)?.bytes;

  ProtoMessage? msg(int n) => tryDecode(_last(n)?.bytes);

  List<ProtoMessage> msgs(int n) {
    final out = <ProtoMessage>[];
    for (final f in _fields[n] ?? const <_Field>[]) {
      final m = tryDecode(f.bytes);
      if (m != null) out.add(m);
    }
    return out;
  }

  /// Every length-delimited field value, for schema-less probing.
  Iterable<Uint8List> allBytes() sync* {
    for (final list in _fields.values) {
      for (final f in list) {
        if (f.bytes != null) yield f.bytes!;
      }
    }
  }

  /// Reads a `map<string,string>` field (entries are {1: key, 2: value}).
  Map<String, String> stringMap(int n) => {
        for (final e in msgs(n)) e.str(1): e.str(2),
      };

  _Field? _last(int n) {
    final list = _fields[n];
    return (list == null || list.isEmpty) ? null : list.last;
  }

  static void _need(Uint8List b, int pos, int len) {
    if (pos + len > b.length) throw const FormatException('truncated protobuf');
  }

  static (int, int) _readVarint(Uint8List b, int pos) {
    var result = 0;
    var shift = 0;
    var i = pos;
    while (true) {
      if (i >= b.length) throw const FormatException('truncated varint');
      final byte = b[i++];
      if (shift < 64) result |= (byte & 0x7f) << shift;
      if (byte & 0x80 == 0) break;
      shift += 7;
      if (shift > 70) throw const FormatException('varint too long');
    }
    return (result, i - pos);
  }
}

class _Field {
  _Field(this.wireType, {this.varint, this.bytes});
  final int wireType;
  final int? varint;
  final Uint8List? bytes;
}
