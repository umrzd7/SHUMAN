import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../fx.dart';
import '../i18n.dart';
import '../store.dart';
import '../theme.dart';
import 'cart.dart';
import 'catalog.dart';
import 'favorites.dart';
import 'home.dart';
import 'profile.dart';

/// Пояи барнома: 5 таб, ки ҳамеша зинда мемонанд (IndexedStack) — гузариш фаврӣ, scroll нигоҳ дошта мешавад.
/// Танҳо таби кушода ба тағйироти Store ҷавоб медиҳад (_TabGate).
class Shell extends StatelessWidget {
  const Shell({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.read<Store>();
    return ValueListenableBuilder<int>(
      valueListenable: store.tab,
      builder: (context, tab, _) => PopScope(
        canPop: tab == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) store.goTab(0); // «бозгашт» аз таби дигар → ба Асосӣ
        },
        child: Scaffold(
          extendBody: true,
          body: SafeArea(
            bottom: false,
            child: IndexedStack(index: tab, children: [
              _TabGate(active: tab == 0, child: const HomeTab()),
              _TabGate(active: tab == 1, child: const CatalogTab()),
              _TabGate(active: tab == 2, child: const CartTab()),
              _TabGate(active: tab == 3, child: const FavoritesTab()),
              _TabGate(active: tab == 4, child: const ProfileTab()),
            ]),
          ),
          bottomNavigationBar: _NavBar(tab: tab, onTap: store.goTab),
        ),
      ),
    );
  }
}

/// Табҳои пинҳон зинда мемонанд (scroll нигоҳ дошта мешавад), аммо ҳангоми ҳар тағйири Store
/// аз нав кашида намешаванд: тағйир «дар навбат» мемонад ва ҳангоми кушодани таб як бор татбиқ мешавад.
class _TabGate extends StatefulWidget {
  final bool active;
  final Widget child;
  const _TabGate({required this.active, required this.child});

  @override
  State<_TabGate> createState() => _TabGateState();
}

class _TabGateState extends State<_TabGate> {
  bool _pending = false;

  @override
  Widget build(BuildContext context) {
    final store = context.read<Store>();
    return TickerMode(
      enabled: widget.active,
      // кушодани таб: хира → равшан ва каме аз поён (220 мс)
      child: AnimatedOpacity(
        opacity: widget.active ? 1 : 0,
        duration: const Duration(milliseconds: 220),
        curve: ease,
        child: AnimatedSlide(
          offset: widget.active ? Offset.zero : const Offset(0, 0.015),
          duration: const Duration(milliseconds: 260),
          curve: ease,
          child: InheritedProvider<Store>.value(
        value: store,
        startListening: (element, value) {
          void listener() {
            if (widget.active) {
              element.markNeedsNotifyDependents();
            } else {
              _pending = true;
            }
          }

          value.addListener(listener);
          return () => value.removeListener(listener);
        },
        updateShouldNotify: (_, __) {
          if (widget.active && _pending) {
            _pending = false;
            return true;
          }
          return false;
        },
        child: widget.child,
          ),
        ),
      ),
    );
  }
}

class _NavBar extends StatelessWidget {
  final int tab;
  final ValueChanged<int> onTap;
  const _NavBar({required this.tab, required this.onTap});

  static const _items = [
    (Icons.home_outlined, Icons.home_rounded, 'Асосӣ'),
    (Icons.grid_view_outlined, Icons.grid_view_rounded, 'Каталог'),
    (Icons.shopping_bag_outlined, Icons.shopping_bag_outlined, 'Сабад'),
    (Icons.favorite_border, Icons.favorite_rounded, 'Дӯстдошта'),
    (Icons.person_outline, Icons.person_rounded, 'Профил'),
  ];

  @override
  Widget build(BuildContext context) {
    final count = context.select<Store, int>((s) => s.cartCount);
    // «шиша»: мундариҷа аз паси навбар хира намоён аст; нишондиҳандаи биринҷӣ ба таби фаъол мелағжад
    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        height: 72,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          boxShadow: [BoxShadow(color: C.light ? const Color(0x263B2A17) : const Color(0x66000000), blurRadius: 24, offset: const Offset(0, 8))],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              decoration: BoxDecoration(
                color: C.surface.withValues(alpha: 0.82),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: C.border),
              ),
              child: Stack(children: [
                if (tab != 2)
                  AnimatedAlign(
                    duration: const Duration(milliseconds: 380),
                    curve: Curves.easeOutBack,
                    alignment: Alignment(-1 + 2 * tab / (_items.length - 1), 0),
                    child: FractionallySizedBox(
                      widthFactor: 1 / _items.length,
                      child: Center(
                        child: Container(
                          width: 58,
                          height: 54,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [C.primary.withValues(alpha: 0.22), C.accentSoft.withValues(alpha: 0.4)],
                            ),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: C.borderFocus),
                          ),
                        ),
                      ),
                    ),
                  ),
                Row(children: [
                  for (var i = 0; i < _items.length; i++)
                    Expanded(
                      child: i == 2 ? _cartButton(count) : _item(i),
                    ),
                ]),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _cartButton(int count) {
    final on = tab == 2;
    return GestureDetector(
      onTap: () => onTap(2),
      behavior: HitTestBehavior.opaque,
      child: Center(
        child: AnimatedScale(
          scale: on ? 1.06 : 1,
          duration: normal,
          curve: Curves.easeOutBack,
          child: Badge(
            isLabelVisible: count > 0,
            label: TweenAnimationBuilder<double>(
              key: ValueKey(count), // ҳар бор, ки миқдор иваз мешавад — «ҷаҳиш»
              tween: Tween(begin: 1.6, end: 1),
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutBack,
              builder: (_, v, child) => Transform.scale(scale: v, child: child),
              child: Text(count > 99 ? '99+' : '$count'),
            ),
            backgroundColor: C.text,
            textColor: C.onPrimary,
            child: Container(
              key: cartTargetKey,
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: C.bg,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: C.borderFocus),
              ),
              alignment: Alignment.center,
              child: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                      begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFD9B57A), C.primary, C.primary2]),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [BoxShadow(color: C.primary.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 3))],
                ),
                child: Icon(Icons.shopping_bag_outlined, color: C.onPrimary, size: 23),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _item(int i) {
    final (ic, icOn, label) = _items[i];
    final on = tab == i;
    return GestureDetector(
      onTap: () => onTap(i),
      behavior: HitTestBehavior.opaque,
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
          child: AnimatedScale(
            scale: on ? 1.08 : 1,
            duration: normal,
            curve: Curves.easeOutBack,
            child: Icon(on ? icOn : ic, size: 23, color: on ? C.primary : C.muted),
          ),
        ),
        const SizedBox(height: 3),
        AnimatedDefaultTextStyle(
          duration: normal,
          style: TextStyle(
              fontSize: 10,
              fontFamily: sans,
              letterSpacing: 0.4,
              fontWeight: on ? FontWeight.w700 : FontWeight.w600,
              color: on ? C.primary : C.muted),
          child: Text(tr(label), maxLines: 1),
        ),
      ]),
    );
  }
}
