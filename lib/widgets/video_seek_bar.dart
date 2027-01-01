import 'dart:async';

import 'package:flutter/material.dart';

/// A draggable timeline with the time, and back and forward buttons.
class VideoSeekBar extends StatefulWidget {
  const VideoSeekBar({required this.read, required this.run, super.key});

  /// The playing video as "seconds,duration"; empty when there is none.
  final Future<String> Function() read;

  /// Runs JavaScript in the page that holds the video.
  final Future<void> Function(String js) run;

  @override
  State<VideoSeekBar> createState() => _VideoSeekBarState();
}

class _VideoSeekBarState extends State<VideoSeekBar> {
  Timer? _timer;
  double _position = 0;
  double _duration = 0;

  /// Where the finger is while dragging; null otherwise.
  double? _drag;

  /// When the video was last moved during a drag, to not flood the page.
  DateTime _sent = DateTime(0);

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => _refresh(),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final parts = (await widget.read()).replaceAll('"', '').split(',');
    if (!mounted || parts.length != 2) return;
    final position = double.tryParse(parts[0]);
    final duration = double.tryParse(parts[1]);
    if (position == null || duration == null) return;
    setState(() {
      _position = position;
      // A live video has no end, so it gets no timeline.
      _duration = duration.isFinite ? duration : 0;
    });
  }

  Future<void> _to(double seconds) =>
      widget.run('window.slimVideo&&window.slimVideo.to($seconds);');

  String _time(double seconds) {
    final d = Duration(seconds: seconds.floor());
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    if (d.inHours == 0) return '${d.inMinutes}:$s';
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    return '${d.inHours}:$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    const white = TextStyle(color: Colors.white);
    final shown = (_drag ?? _position).clamp(0.0, _duration).toDouble();
    // A timeline runs left to right, also in Arabic.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_duration > 0)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 12),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                children: [
                  Text(_time(shown), style: white),
                  Expanded(
                    child: Slider(
                      max: _duration,
                      value: shown,
                      onChangeStart: (v) => setState(() => _drag = v),
                      onChanged: (v) {
                        setState(() => _drag = v);
                        final now = DateTime.now();
                        if (now.difference(_sent).inMilliseconds < 200) return;
                        _sent = now;
                        _to(v);
                      },
                      onChangeEnd: (v) async {
                        await _to(v);
                        if (!mounted) return;
                        setState(() {
                          _position = v;
                          _drag = null;
                        });
                      },
                    ),
                  ),
                  Text(_time(_duration), style: white),
                ],
              ),
            ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final (seconds, icon, tip) in const [
                (-10, Icons.replay_10, 'ترجيع 10 ثوانٍ'),
                (-5, Icons.replay_5, 'ترجيع 5 ثوانٍ'),
                (5, Icons.forward_5, 'تقديم 5 ثوانٍ'),
                (10, Icons.forward_10, 'تقديم 10 ثوانٍ'),
              ])
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black54,
                      foregroundColor: Colors.white,
                    ),
                    iconSize: 30,
                    tooltip: tip,
                    icon: Icon(icon),
                    onPressed: () => widget.run(
                      'window.slimVideo&&window.slimVideo.seek($seconds);',
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
