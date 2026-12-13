"""Шаблони Flutter-и Flet-ро барои SHUMAN тағйир медиҳад: дар оғози барнома экрани сафед нест.

Flet 0.28 то оғози Python экрани холӣ бо мавзӯи равшан (сафед) нишон медиҳад. Ин скрипт:
  1) ҳамаи MaterialApp-ҳои шаблонро бо мавзӯи торики SHUMAN (#110F0D) месозад;
  2) болои барнома экрани оғози SHUMAN-ро мегузорад (эспрессо, ҳалқаҳо, номи SHUMAN., хати биринҷӣ),
     ки то он даме мемонад, ки Python экрани худро нишон диҳад (файли-нишона shuman_ui_ready
     дар FLET_APP_STORAGE_TEMP), баъд нарм нопадид мешавад. Ҳимоя: ҳадди аксар 25 сония.

Истифода: python tools/patch_template.py "<template>/{{cookiecutter.out_dir}}/lib/main.dart"
Агар шаблон дигар шуда бошад ва нишонаҳо ёфт нашаванд, файл бетағйир мемонад (сохтан вайрон намешавад).
"""
import sys

MARK = "// [shuman] dark start screen"

DART = r'''
// [shuman] dark start screen
const Color _shumanBg = Color(0xFF110F0D);
const Color _shumanBrass = Color(0xFFC29B61);
const Color _shumanText = Color(0xFFF3ECE1);
const Color _shumanSub = Color(0xFFB5A895);
final ThemeData _shumanTheme = ThemeData(
  brightness: Brightness.dark,
  scaffoldBackgroundColor: _shumanBg,
  canvasColor: _shumanBg,
  colorScheme: const ColorScheme.dark(primary: _shumanBrass, surface: _shumanBg),
);
final ValueNotifier<bool> _shumanPrepared = ValueNotifier<bool>(false);

// Python пас аз нишон додани экрани оғози худ ин файлро месозад (src/shop/app.py → _mark_ui_ready)
File? _shumanMarker() {
  final tmp = environmentVariables["FLET_APP_STORAGE_TEMP"];
  if (tmp == null || tmp.isEmpty) return null;
  return File(path.join(tmp, "shuman_ui_ready"));
}

class _ShumanSplash extends StatefulWidget {
  final Widget child;
  const _ShumanSplash({required this.child});

  @override
  State<_ShumanSplash> createState() => _ShumanSplashState();
}

class _ShumanSplashState extends State<_ShumanSplash> {
  bool _hide = false;
  bool _gone = false;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _shumanPrepared.addListener(_onPrepared);
    if (_shumanPrepared.value) _onPrepared();
    Future.delayed(const Duration(seconds: 30), _fade); // ҳимоя: ҳеҷ гоҳ абадӣ намемонад
  }

  void _onPrepared() {
    // Python экрани худро нишон дод → файли-нишона менависад; то он вақт ин экран мемонад (бе сафедӣ)
    final marker = _shumanMarker();
    if (marker == null) {
      Future.delayed(const Duration(milliseconds: 2200), _fade);
      return;
    }
    _poll ??= Timer.periodic(const Duration(milliseconds: 120), (t) {
      if (marker.existsSync()) {
        t.cancel();
        _fade();
      }
    });
  }

  void _fade() {
    _poll?.cancel();
    if (mounted && !_hide) setState(() => _hide = true);
  }

  @override
  void dispose() {
    _poll?.cancel();
    _shumanPrepared.removeListener(_onPrepared);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: _shumanBg,
        child: Stack(fit: StackFit.expand, children: [
          widget.child,
          if (!_gone)
            IgnorePointer(
              ignoring: _hide,
              child: AnimatedOpacity(
                opacity: _hide ? 0 : 1,
                duration: const Duration(milliseconds: 420),
                curve: Curves.easeOutQuint,
                onEnd: () {
                  if (_hide && mounted) setState(() => _gone = true);
                },
                child: const _ShumanSplashView(),
              ),
            ),
        ]),
      ),
    );
  }
}

class _ShumanRing extends StatelessWidget {
  final double size;
  const _ShumanRing(this.size);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0x1AC29B61), width: 1),
      ),
    );
  }
}

class _ShumanSplashView extends StatelessWidget {
  const _ShumanSplashView();

  @override
  Widget build(BuildContext context) {
    const none = TextDecoration.none;
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF231E18), _shumanBg, Color(0xFF0A0907)],
        ),
      ),
      child: Stack(fit: StackFit.expand, children: [
        const Positioned(right: -170, top: -150, child: _ShumanRing(420)),
        const Positioned(left: -170, bottom: -120, child: _ShumanRing(340)),
        Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            RichText(
              text: const TextSpan(children: [
                TextSpan(
                    text: 'SHUMAN',
                    style: TextStyle(
                        color: _shumanText, fontSize: 40, fontWeight: FontWeight.w600,
                        letterSpacing: 4, decoration: none, fontFamily: 'serif')),
                TextSpan(
                    text: '.',
                    style: TextStyle(
                        color: _shumanBrass, fontSize: 40, fontWeight: FontWeight.w600,
                        decoration: none, fontFamily: 'serif')),
              ]),
            ),
            const SizedBox(height: 10),
            const Text('ЛИБОСИ МАРДОНА  ·  ДУШАНБЕ',
                style: TextStyle(
                    color: _shumanSub, fontSize: 11, letterSpacing: 3.2, decoration: none,
                    fontWeight: FontWeight.w500)),
            const SizedBox(height: 34),
            const SizedBox(
              width: 180,
              child: LinearProgressIndicator(
                minHeight: 1.5,
                backgroundColor: Color(0x24D6C3A5),
                valueColor: AlwaysStoppedAnimation<Color>(_shumanBrass),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}
'''

EDITS = [
    # 1) тамоми дарахт зери экрани оғоз
    ("runApp(FutureBuilder(", "runApp(_ShumanSplash(child: FutureBuilder("),
    ("      }));\n}\n\nFuture prepareApp() async {", "      })));\n}\n\nFuture prepareApp() async {"),
    # 2) prepareApp тамом шуд → ҳисоби вақт сар мешавад
    ('  return "";\n}\n\nFuture<String?> runPythonApp',
     '  try { _shumanMarker()?.deleteSync(); } catch (_) {}\n  _shumanPrepared.value = true;\n  return "";\n}\n\nFuture<String?> runPythonApp'),
]


def patch(src):
    if MARK in src:
        return src, "already patched"
    for old, _new in EDITS:
        if src.count(old) != 1:
            return None, f"anchor not found exactly once: {old[:40]!r}"
    for old, new in EDITS:
        src = src.replace(old, new, 1)
    n = src.count("MaterialApp(")
    if n < 1:
        return None, "MaterialApp not found"
    src = src.replace("MaterialApp(", "MaterialApp(theme: _shumanTheme, darkTheme: _shumanTheme, ")
    return src + DART, f"patched ({n} MaterialApp)"


def main():
    path = sys.argv[1]
    with open(path, encoding="utf-8") as f:
        src = f.read()
    out, msg = patch(src)
    if out is None:
        print(f"::warning::SHUMAN start screen not applied: {msg}")
        return 0
    with open(path, "w", encoding="utf-8") as f:
        f.write(out)
    print(f"✓ SHUMAN start screen: {msg}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
