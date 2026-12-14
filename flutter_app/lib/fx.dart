import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme.dart';
import 'widgets.dart';

/// Эффектҳои «бой»-и барнома: парвози маҳсулот ба сабад, дурахши биринҷӣ, конфетти, заминаи зинда.

/// Ҷойи тугмаи сабад дар навбар — ҳадафи парвоз.
final cartTargetKey = GlobalKey(debugLabel: 'cart-target');

/// Акси маҳсулот аз [from] ба тугмаи сабад «мепарад» (камон, хурдшавӣ, чархиш), баъд [onArrive].
void flyToCart(BuildContext context, GlobalKey from, String image, {VoidCallback? onArrive}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  final fromBox = from.currentContext?.findRenderObject() as RenderBox?;
  final toBox = cartTargetKey.currentContext?.findRenderObject() as RenderBox?;
  if (overlay == null || fromBox == null || !fromBox.attached) {
    onArrive?.call();
    return;
  }
  final start = fromBox.localToGlobal(Offset.zero) & fromBox.size;
  final size = math.min(start.width, start.height).clamp(80.0, 220.0);
  final startRect = Rect.fromCenter(center: start.center, width: size, height: size);
  final mq = MediaQuery.sizeOf(context);
  final end = toBox != null && toBox.attached
      ? toBox.localToGlobal(toBox.size.center(Offset.zero))
      : Offset(mq.width / 2, mq.height - 50);

  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _Flyer(
      start: startRect,
      end: end,
      image: image,
      onDone: () {
        entry.remove();
        onArrive?.call();
      },
    ),
  );
  overlay.insert(entry);
}

class _Flyer extends StatefulWidget {
  final Rect start;
  final Offset end;
  final String image;
  final VoidCallback onDone;
  const _Flyer({required this.start, required this.end, required this.image, required this.onDone});

  @override
  State<_Flyer> createState() => _FlyerState();
}

class _FlyerState extends State<_Flyer> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 720))
    ..forward().whenComplete(widget.onDone);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) {
          final t = Curves.easeInOutCubic.transform(_c.value);
          final a = widget.start.center;
          final b = widget.end;
          // камони квадратӣ: аввал боло, баъд ба сабад
          final ctrl = Offset((a.dx + b.dx) / 2, math.min(a.dy, b.dy) - 140);
          final p = Offset(
            (1 - t) * (1 - t) * a.dx + 2 * (1 - t) * t * ctrl.dx + t * t * b.dx,
            (1 - t) * (1 - t) * a.dy + 2 * (1 - t) * t * ctrl.dy + t * t * b.dy,
          );
          final s = widget.start.width * (1 - 0.82 * t);
          return Stack(children: [
            Positioned(
              left: p.dx - s / 2,
              top: p.dy - s / 2,
              width: s,
              height: s,
              child: Opacity(
                opacity: (1.2 - t).clamp(0.0, 1.0),
                child: Transform.rotate(
                  angle: -0.35 * t,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14 + 30 * t),
                      boxShadow: [BoxShadow(color: C.primary.withValues(alpha: 0.35 * (1 - t)), blurRadius: 24)],
                      border: Border.all(color: C.primary, width: 1.5),
                    ),
                    child: ClipRRect(borderRadius: BorderRadius.circular(13 + 30 * t), child: ProductImage(widget.image)),
                  ),
                ),
              ),
            ),
          ]);
        },
      ),
    );
  }
}

/// Дурахши биринҷӣ, ки ҳар чанд сония аз рӯи кӯдак мегузарад (барои баннер ва тугмаҳои асосӣ).
class Sheen extends StatefulWidget {
  final Widget child;
  final BorderRadius radius;
  final Duration every;
  const Sheen({super.key, required this.child, this.radius = BorderRadius.zero, this.every = const Duration(seconds: 4)});

  @override
  State<Sheen> createState() => _SheenState();
}

class _SheenState extends State<Sheen> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.every)..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      widget.child,
      Positioned.fill(
        child: IgnorePointer(
          child: ClipRRect(
            borderRadius: widget.radius,
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, __) {
                // гузариш танҳо дар 30%-и аввали давра, баъд ором
                final v = (_c.value / 0.3).clamp(0.0, 1.0);
                if (v >= 1) return const SizedBox.shrink();
                final x = -1.6 + 3.2 * Curves.easeInOut.transform(v);
                return DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment(x - 0.5, -1),
                      end: Alignment(x + 0.5, 1),
                      colors: [
                        Colors.white.withValues(alpha: 0),
                        const Color(0xFFFFE9C2).withValues(alpha: 0.16),
                        Colors.white.withValues(alpha: 0),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    ]);
  }
}

/// Конфетти аз заррачаҳои биринҷӣ ва қаймоқӣ (экрани «Фармоиш қабул шуд»).
class Confetti extends StatefulWidget {
  const Confetti({super.key});

  @override
  State<Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<Confetti> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))
    ..forward();
  final _parts = List.generate(70, (i) {
    final r = math.Random(i * 7919);
    return (
      angle: -math.pi / 2 + (r.nextDouble() - 0.5) * math.pi * 1.1,
      speed: 380 + r.nextDouble() * 520,
      spin: (r.nextDouble() - 0.5) * 14,
      size: 5 + r.nextDouble() * 7,
      color: const [C.primary, Color(0xFFE8D3A8), C.cognac, Color(0xFFF3ECE1), C.primary2][i % 5],
      round: r.nextBool(),
    );
  });

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) => CustomPaint(painter: _ConfettiPainter(_c.value, _parts), size: Size.infinite),
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  final double t;
  final List<({double angle, double speed, double spin, double size, Color color, bool round})> parts;
  _ConfettiPainter(this.t, this.parts);

  @override
  void paint(Canvas canvas, Size size) {
    final origin = Offset(size.width / 2, size.height * 0.36);
    final time = t * 2.6;
    for (final p in parts) {
      final x = origin.dx + math.cos(p.angle) * p.speed * time * 0.55;
      final y = origin.dy + math.sin(p.angle) * p.speed * time * 0.55 + 420 * time * time;
      final paint = Paint()..color = p.color.withValues(alpha: (1 - t).clamp(0.0, 1.0));
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.spin * time);
      if (p.round) {
        canvas.drawCircle(Offset.zero, p.size / 2, paint);
      } else {
        canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.45),
                const Radius.circular(1.5)),
            paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}

/// Заминаи торик бо «нур»-ҳои биринҷии оҳиста ҳаракаткунанда (воридшавӣ, экранҳои холӣ).
class AuroraBackground extends StatefulWidget {
  final Widget child;
  const AuroraBackground({super.key, required this.child});

  @override
  State<AuroraBackground> createState() => _AuroraBackgroundState();
}

class _AuroraBackgroundState extends State<AuroraBackground> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 14))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      Positioned.fill(
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) {
            final a = _c.value * 2 * math.pi;
            return CustomPaint(painter: _AuroraPainter(a));
          },
        ),
      ),
      widget.child,
    ]);
  }
}

class _AuroraPainter extends CustomPainter {
  final double a;
  _AuroraPainter(this.a);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = C.bg);
    void glow(Offset c, double r, Color color) {
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: c, radius: r)),
      );
    }

    glow(Offset(size.width * (0.2 + 0.12 * math.sin(a)), size.height * (0.15 + 0.06 * math.cos(a))), size.width * 0.75,
        C.cognac.withValues(alpha: 0.28));
    glow(Offset(size.width * (0.85 + 0.1 * math.cos(a * 1.3)), size.height * (0.55 + 0.08 * math.sin(a))),
        size.width * 0.7, C.primary.withValues(alpha: 0.14));
  }

  @override
  bool shouldRepaint(_AuroraPainter old) => old.a != a;
}
