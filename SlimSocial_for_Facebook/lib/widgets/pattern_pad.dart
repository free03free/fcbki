import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// A 3x3 grid the reader joins dots on. [onCompleted] receives the dot indices
/// (0 to 8, row by row) as a string once the finger is lifted.
///
/// The size is fixed rather than measured, because this sits inside an
/// [AlertDialog], whose intrinsic sizing does not allow a [LayoutBuilder].
class PatternPad extends StatefulWidget {
  const PatternPad({required this.onCompleted, super.key});

  static const double size = 240;

  final ValueChanged<String> onCompleted;

  @override
  State<PatternPad> createState() => _PatternPadState();
}

class _PatternPadState extends State<PatternPad> {
  final _dots = <int>[];
  Offset? _finger;
  int? _pointer;

  static Offset _center(int index) {
    const cell = PatternPad.size / 3;
    return Offset(cell * (index % 3 + 0.5), cell * (index ~/ 3 + 0.5));
  }

  void _track(Offset position) {
    setState(() {
      _finger = position;
      for (var i = 0; i < 9; i++) {
        if (_dots.contains(i)) continue;
        if ((position - _center(i)).distance > PatternPad.size / 9) continue;
        //as on the Android lock screen, a dot jumped over is joined too
        if (_dots.isNotEmpty) {
          final last = _dots.last;
          final rows = last ~/ 3 + i ~/ 3;
          final columns = last % 3 + i % 3;
          final middle = (last + i) ~/ 2;
          if (rows.isEven && columns.isEven && !_dots.contains(middle)) {
            _dots.add(middle);
          }
        }
        _dots.add(i);
      }
    });
  }

  void _start(PointerDownEvent event) {
    if (_pointer != null) return;
    _pointer = event.pointer;
    _dots.clear();
    _track(event.localPosition);
  }

  void _end(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    final pattern = _dots.join();
    setState(() {
      _dots.clear();
      _finger = null;
    });
    if (event is PointerUpEvent && pattern.isNotEmpty) {
      widget.onCompleted(pattern);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    //claims the touch at once, so a surrounding scroll view cannot take over
    //a downward stroke halfway through
    return RawGestureDetector(
      gestures: <Type, GestureRecognizerFactory>{
        EagerGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
          EagerGestureRecognizer.new,
          (_) {},
        ),
      },
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _start,
        onPointerMove: (event) {
          if (event.pointer == _pointer) _track(event.localPosition);
        },
        onPointerUp: _end,
        onPointerCancel: _end,
        child: CustomPaint(
          size: const Size.square(PatternPad.size),
          painter: _PatternPainter(
            dots: List.of(_dots),
            finger: _finger,
            active: colors.primary,
            idle: colors.outline,
          ),
        ),
      ),
    );
  }
}

class _PatternPainter extends CustomPainter {
  const _PatternPainter({
    required this.dots,
    required this.finger,
    required this.active,
    required this.idle,
  });

  final List<int> dots;
  final Offset? finger;
  final Color active;
  final Color idle;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = active
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    for (var i = 1; i < dots.length; i++) {
      canvas.drawLine(
        _PatternPadState._center(dots[i - 1]),
        _PatternPadState._center(dots[i]),
        line,
      );
    }
    final end = finger;
    if (dots.isNotEmpty && end != null) {
      canvas.drawLine(_PatternPadState._center(dots.last), end, line);
    }
    for (var i = 0; i < 9; i++) {
      final selected = dots.contains(i);
      canvas.drawCircle(
        _PatternPadState._center(i),
        selected ? 12 : 8,
        Paint()..color = selected ? active : idle,
      );
    }
  }

  @override
  bool shouldRepaint(_PatternPainter old) => true;
}
