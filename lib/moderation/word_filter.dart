import '../core/live_event.dart';

/// Flags chat messages containing blocked terms.
///
/// Today this only *flags* (highlights + counts) because TikTok mod actions
/// (mute/ban/delete) require a logged-in session. When authenticated
/// connectors land, a flag can trigger a real mod action per platform.
class WordFilter {
  List<String> _terms = const [];
  List<RegExp> _patterns = const [];

  List<String> get terms => _terms;

  set terms(List<String> value) {
    _terms = value.map((t) => t.trim()).where((t) => t.isNotEmpty).toList();
    _patterns = [
      for (final t in _terms)
        // Whole-word, case-insensitive; tolerate simple leetspeak/spacing tricks.
        RegExp(r'(^|\W)' + _fuzzy(t) + r'($|\W)', caseSensitive: false),
    ];
  }

  /// Returns the matched term, or null.
  String? check(ChatEvent e) {
    for (var i = 0; i < _patterns.length; i++) {
      if (_patterns[i].hasMatch(e.message)) return _terms[i];
    }
    return null;
  }

  static const _subs = {
    'a': '[a@4]',
    'e': '[e3]',
    'i': '[i1!|]',
    'o': '[o0]',
    's': r'[s$5]',
    't': '[t7]',
  };

  static String _fuzzy(String term) {
    final buf = StringBuffer();
    final chars = term.toLowerCase().split('');
    for (var i = 0; i < chars.length; i++) {
      final c = chars[i];
      buf.write(_subs[c] ?? RegExp.escape(c));
      if (i < chars.length - 1) buf.write(r'[\s._-]*');
    }
    return buf.toString();
  }
}
