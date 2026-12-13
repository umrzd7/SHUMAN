import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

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
    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        height: 72,
        decoration: BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: C.border),
          boxShadow: const [BoxShadow(color: C.shadow, blurRadius: 18, offset: Offset(0, 6))],
        ),
        child: Row(children: [
          for (var i = 0; i < _items.length; i++)
            Expanded(
              child: i == 2 ? _cartButton(count) : _item(i),
            ),
        ]),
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
                decoration: BoxDecoration(color: C.primary, borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.shopping_bag_outlined, color: C.onPrimary, size: 23),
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
        AnimatedContainer(
          duration: normal,
          curve: ease,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
          decoration: BoxDecoration(color: on ? C.accentSoft : Colors.transparent, borderRadius: BorderRadius.circular(12)),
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
