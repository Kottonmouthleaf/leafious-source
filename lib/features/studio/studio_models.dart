import 'dart:math';

/// One slice of a wheel. When the wheel lands on it, [action] (an action's
/// id or name) runs.
class WheelSegment {
  WheelSegment({required this.label, this.action = '', this.color = ''});
  String label;
  String action;
  String color;

  Map<String, dynamic> toJson() => {'label': label, 'action': action, 'color': color};
  factory WheelSegment.fromJson(Map<String, dynamic> j) => WheelSegment(
        label: j['label'] as String? ?? '?',
        action: j['action'] as String? ?? '',
        color: j['color'] as String? ?? '',
      );
}

/// Wheel of Actions.
class Wheel {
  Wheel({String? id, required this.name, required this.segments})
      : id = id ?? 'w${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';
  final String id;
  String name;
  List<WheelSegment> segments;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'segments': segments.map((s) => s.toJson()).toList()};
  factory Wheel.fromJson(Map<String, dynamic> j) => Wheel(
        id: j['id'] as String?,
        name: j['name'] as String? ?? 'Wheel',
        segments: [for (final s in (j['segments'] as List? ?? const [])) WheelSegment.fromJson(s as Map<String, dynamic>)],
      );

  static Wheel starter() => Wheel(name: 'Wheel of Actions', segments: [
        WheelSegment(label: 'Air horn', color: '#39ff14'),
        WheelSegment(label: 'Shout-out', color: '#b04cff'),
        WheelSegment(label: '10 push-ups', color: '#25F4EE'),
        WheelSegment(label: 'Sing a song', color: '#ffd35a'),
        WheelSegment(label: 'Try again', color: '#ff4fd8'),
        WheelSegment(label: 'Jackpot!', color: '#ff8a5b'),
      ]);

  int pick([Random? r]) => segments.isEmpty ? 0 : (r ?? Random()).nextInt(segments.length);
}

/// Subathon timer: counts down; gifts, follows and subs add time.
class Subathon {
  bool running = false;
  DateTime? endsAt;
  Duration remaining = const Duration(hours: 1);

  // Automatic time per event (seconds). 0 = off.
  int perCoin = 6;
  int perFollow = 30;
  int perSub = 300;
  int perShare = 0;

  Duration get left => running && endsAt != null ? endsAt!.difference(DateTime.now()) : remaining;

  void start() {
    if (running) return;
    running = true;
    endsAt = DateTime.now().add(remaining.isNegative ? Duration.zero : remaining);
  }

  void pause() {
    if (!running) return;
    remaining = left.isNegative ? Duration.zero : left;
    running = false;
    endsAt = null;
  }

  void add(int seconds) {
    if (running) {
      endsAt = (endsAt ?? DateTime.now()).add(Duration(seconds: seconds));
    } else {
      remaining += Duration(seconds: seconds);
      if (remaining.isNegative) remaining = Duration.zero;
    }
  }

  void set(Duration d) {
    remaining = d;
    if (running) endsAt = DateTime.now().add(d);
  }

  Map<String, dynamic> overlay({int added = 0}) => {
        'type': 'subathon',
        'running': running,
        'endsAt': endsAt?.millisecondsSinceEpoch ?? 0,
        'remaining': remaining.inMilliseconds,
        if (added != 0) 'added': added,
      };

  Map<String, dynamic> toJson() => {
        'perCoin': perCoin,
        'perFollow': perFollow,
        'perSub': perSub,
        'perShare': perShare,
        'remaining': left.isNegative ? 0 : left.inSeconds,
      };

  void load(Map<String, dynamic>? j) {
    if (j == null) return;
    perCoin = (j['perCoin'] as num?)?.toInt() ?? perCoin;
    perFollow = (j['perFollow'] as num?)?.toInt() ?? perFollow;
    perSub = (j['perSub'] as num?)?.toInt() ?? perSub;
    perShare = (j['perShare'] as num?)?.toInt() ?? perShare;
    remaining = Duration(seconds: (j['remaining'] as num?)?.toInt() ?? remaining.inSeconds);
  }
}
