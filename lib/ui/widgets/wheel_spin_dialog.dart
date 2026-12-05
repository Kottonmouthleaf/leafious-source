import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../theme.dart';

/// One wheel spin, sent from AppState so Leafious itself can show it
/// (the OBS "Wheel" overlay shows the same spin on stream).
class WheelSpin {
  WheelSpin({required this.name, required this.labels, required this.colors, required this.result, required this.spinMs, this.by});
  final String name;
  final List<String> labels;
  final List<Color> colors;
  final int result;
  final int spinMs;
  final String? by;
}

const _palette = [
  Color(0xFF39FF14),
  Color(0xFFB04CFF),
  Color(0xFF25F4EE),
  Color(0xFFFFD35A),
  Color(0xFFFF4FD8),
  Color(0xFF53FC18),
  Color(0xFFFF8A5B),
  Color(0xFF9146FF),
];

Color wheelColor(String hex, int i) {
  final h = hex.replaceFirst('#', '').trim();
  final v = int.tryParse(h.length == 6 ? 'ff$h' : h, radix: 16);
  return v == null ? _palette[i % _palette.length] : Color(v);
}

Future<void> showWheelSpin(BuildContext context, WheelSpin spin) => showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => _WheelSpinDialog(spin: spin),
    );

class _WheelSpinDialog extends StatefulWidget {
  const _WheelSpinDialog({required this.spin});
  final WheelSpin spin;

  @override
  State<_WheelSpinDialog> createState() => _WheelSpinDialogState();
}

class _WheelSpinDialogState extends State<_WheelSpinDialog> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: Duration(milliseconds: widget.spin.spinMs))..forward();
  late final Animation<double> _t = CurvedAnimation(parent: _c, curve: Curves.easeOutQuart);
  Timer? _close;

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed) {
        setState(() {});
        _close = Timer(const Duration(seconds: 4), () {
          if (mounted) Navigator.of(context).maybePop();
        });
      }
    });
  }

  @override
  void dispose() {
    _close?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.spin;
    final n = s.labels.length;
    final seg = 2 * pi / n;
    // Land the middle of the winning slice under the pointer at the top.
    final target = -pi / 2 - (s.result + 0.5) * seg + 2 * pi * 6;
    final done = _c.isCompleted;
    return Dialog(
      backgroundColor: LD.bg2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: const BorderSide(color: LD.neon, width: 1.5)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('🎡 ${s.name}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          if (s.by != null) Text('${s.by} spins…', style: const TextStyle(color: LD.muted)),
          const SizedBox(height: 12),
          SizedBox(
            width: 320,
            height: 340,
            child: Stack(alignment: Alignment.topCenter, children: [
              Positioned(
                top: 20,
                child: AnimatedBuilder(
                  animation: _t,
                  builder: (_, __) => CustomPaint(
                    size: const Size(310, 310),
                    painter: _WheelPainter(s.labels, s.colors, target * _t.value),
                  ),
                ),
              ),
              const Text('🔻', style: TextStyle(fontSize: 34)),
            ]),
          ),
          const SizedBox(height: 8),
          AnimatedOpacity(
            opacity: done ? 1 : 0,
            duration: const Duration(milliseconds: 300),
            child: Text('🎉 ${s.labels[s.result]}',
                textAlign: TextAlign.center, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: LD.lime)),
          ),
          const SizedBox(height: 4),
          TextButton(onPressed: () => Navigator.of(context).maybePop(), child: const Text('Close')),
        ]),
      ),
    );
  }
}

class _WheelPainter extends CustomPainter {
  _WheelPainter(this.labels, this.colors, this.rotation);
  final List<String> labels;
  final List<Color> colors;
  final double rotation;

  @override
  void paint(Canvas canvas, Size size) {
    final n = labels.length;
    final r = size.width / 2;
    final c = Offset(r, r);
    final seg = 2 * pi / n;
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(rotation);
    for (var i = 0; i < n; i++) {
      final paint = Paint()..color = colors[i];
      canvas.drawArc(Rect.fromCircle(center: Offset.zero, radius: r), i * seg, seg, true, paint);
      canvas.drawArc(Rect.fromCircle(center: Offset.zero, radius: r), i * seg, seg, true,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = const Color(0xFF07130C));
      canvas.save();
      canvas.rotate((i + 0.5) * seg);
      final tp = TextPainter(
        text: TextSpan(
            text: labels[i].length > 16 ? '${labels[i].substring(0, 16)}…' : labels[i],
            style: const TextStyle(color: Color(0xFF07130C), fontWeight: FontWeight.w900, fontSize: 14)),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: r - 40);
      tp.paint(canvas, Offset(r - 14 - tp.width, -tp.height / 2));
      canvas.restore();
    }
    canvas.drawCircle(Offset.zero, 24, Paint()..color = const Color(0xFF07130C));
    canvas.drawCircle(Offset.zero, 24,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..color = LD.neon);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_WheelPainter old) => old.rotation != rotation;
}
