import 'package:flutter/material.dart';

import '../i18n.dart';
import '../theme.dart';

/// Экрани оғоз (ҳамон тарҳи барномаи пешина): эспрессо, ҳалқаҳои биринҷӣ, логотип,
/// «SHUMAN.», «ЛИБОСИ МАРДОНА · ДУШАНБЕ» ва хати биринҷии пуршаванда. Баъд — нарм ба барнома.
class SplashGate extends StatefulWidget {
  final Widget child;
  const SplashGate({super.key, required this.child});

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate> with TickerProviderStateMixin {
  late final AnimationController _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500))
    ..forward();
  late final AnimationController _out = AnimationController(vsync: this, duration: const Duration(milliseconds: 450));
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _in.addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) _out.forward();
    });
    _out.addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) setState(() => _done = true);
    });
  }

  @override
  void dispose() {
    _in.dispose();
    _out.dispose();
    super.dispose();
  }

  Animation<double> _seg(double a, double b) =>
      CurvedAnimation(parent: _in, curve: Interval(a, b, curve: Curves.easeOutCubic));

  @override
  Widget build(BuildContext context) {
    if (_done) return widget.child;
    final logo = _seg(0.0, 0.45);
    final name = _seg(0.18, 0.6);
    final tag = _seg(0.35, 0.75);
    final bar = _seg(0.25, 1.0);
    return Stack(children: [
      // барнома дар паси экрани оғоз аллакай сохта мешавад — пас аз он фавран тайёр аст
      Positioned.fill(child: widget.child),
      Positioned.fill(
        child: FadeTransition(
          opacity: ReverseAnimation(_out),
          child: ScaleTransition(
            scale: Tween(begin: 1.0, end: 1.04).animate(CurvedAnimation(parent: _out, curve: Curves.easeIn)),
            // Material — то матн услуби дуруст дошта бошад (бе хатҳои зарди «debug»)
            child: Material(
              type: MaterialType.transparency,
              child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [C.surface2, C.bg, Color(0xFF0A0907)],
                ),
              ),
              child: Stack(children: [
                const Positioned(right: -170, top: -150, child: _Ring(420)),
                const Positioned(left: -170, bottom: -120, child: _Ring(340)),
                Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    FadeTransition(
                      opacity: logo,
                      child: ScaleTransition(
                        scale: Tween(begin: 0.9, end: 1.0).animate(logo),
                        child: Container(
                          width: 144,
                          height: 144,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: C.surface,
                            shape: BoxShape.circle,
                            border: Border.all(color: C.borderFocus),
                            boxShadow: const [BoxShadow(color: Color(0x40C29B61), blurRadius: 40, spreadRadius: -8)],
                          ),
                          child: Image.asset('assets/images/logo_light.png', width: 72, height: 72),
                        ),
                      ),
                    ),
                    const SizedBox(height: 30),
                    FadeTransition(
                      opacity: name,
                      child: SlideTransition(
                        position: Tween(begin: const Offset(0, 0.25), end: Offset.zero).animate(name),
                        child: Text.rich(
                          TextSpan(children: [
                            TextSpan(text: 'SHUMAN', style: serifStyle(48).copyWith(letterSpacing: 5)),
                            TextSpan(text: '.', style: serifStyle(48, color: C.primary)),
                          ]),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    FadeTransition(
                      opacity: tag,
                      child: Text(tr('ЛИБОСИ МАРДОНА  ·  ДУШАНБЕ'),
                          style: const TextStyle(fontSize: 11, color: C.sub, letterSpacing: 3.2, fontWeight: FontWeight.w500)),
                    ),
                    const SizedBox(height: 34),
                    Container(
                      width: 180,
                      height: 1.5,
                      decoration: BoxDecoration(color: C.border, borderRadius: BorderRadius.circular(1)),
                      alignment: Alignment.centerLeft,
                      child: AnimatedBuilder(
                        animation: bar,
                        builder: (_, __) => Container(
                          width: 180 * bar.value,
                          height: 1.5,
                          decoration: BoxDecoration(color: C.primary, borderRadius: BorderRadius.circular(1)),
                        ),
                      ),
                    ),
                  ]),
                ),
              ]),
            ),
            ),
          ),
        ),
      ),
    ]);
  }
}

class _Ring extends StatelessWidget {
  final double size;
  const _Ring(this.size);

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0x1AC29B61))),
      );
}
