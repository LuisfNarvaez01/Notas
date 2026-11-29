import 'dart:async';

import 'package:flutter/material.dart';

import '../theme.dart';

class HilvaSplashOverlay extends StatefulWidget {
  final Widget child;
  const HilvaSplashOverlay({super.key, required this.child});

  @override
  State<HilvaSplashOverlay> createState() => _HilvaSplashOverlayState();
}

class _HilvaSplashOverlayState extends State<HilvaSplashOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _dismissed = false;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 680),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _dismissed = true;
      return;
    }
    unawaited(_play());
  }

  Future<void> _play() async {
    await _controller.forward();
    if (mounted) {
      setState(() => _dismissed = true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_dismissed) return widget.child;
    final colors = context.hilva;
    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final t = _controller.value;
              final drawProgress = Curves.easeOutCubic.transform(
                (t / 0.58).clamp(0.0, 1.0),
              );
              final fadeOut = t < 0.72
                  ? 1.0
                  : 1.0 - Curves.easeOut.transform(((t - 0.72) / 0.28).clamp(0.0, 1.0));
              return IgnorePointer(
                ignoring: fadeOut < 0.3,
                child: Opacity(
                  opacity: fadeOut,
                  child: ColoredBox(
                    color: colors.canvas,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          HilvaMark(
                            size: 72,
                            badged: true,
                            progress: drawProgress,
                          ),
                          const SizedBox(height: 14),
                          Text(
                            'hilva',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.8,
                              color: colors.onSurface,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
