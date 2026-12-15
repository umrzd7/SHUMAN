import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../fx.dart';
import '../i18n.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

class ProductScreen extends StatefulWidget {
  final String id;
  const ProductScreen({super.key, required this.id});

  @override
  State<ProductScreen> createState() => _ProductScreenState();
}

class _ProductScreenState extends State<ProductScreen> {
  late String _color;
  String? _size;
  int _qty = 1;
  bool _added = false;
  bool _sizeHint = false;
  int _shake = 0; // ҳар бор, ки андоза интихоб нашудааст — андозаҳо меларзанд
  final _imgKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    final p = context.read<Store>().byId[widget.id];
    _color = p?.colors.first ?? 'black';
    _size = (p != null && p.sizes.length == 1) ? p.sizes.first : null;
    context.read<Store>().loadStock(widget.id);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Store>();
    final p = s.byId[widget.id];
    if (p == null) {
      return Scaffold(
        appBar: AppBar(),
        body: EmptyState(Icons.search_off_rounded, 'Ёфт нашуд', 'Ин маҳсулот дигар фурӯхта намешавад.'),
      );
    }
    final stock = s.stockOf(p.id);
    bool soldOut(String z) => stock != null && (stock['$_color|$z'] ?? 0) <= 0;
    if (_size != null && soldOut(_size!)) _size = null;
    int left() {
      if (_size == null) return AppConfig.maxQty;
      final cap = stock == null ? AppConfig.maxQty : (stock['$_color|$_size'] ?? 0).clamp(0, AppConfig.maxQty);
      return (cap - s.qtyInCart(p.id, _color, _size!)).clamp(0, AppConfig.maxQty);
    }

    // ҳама ранг ва андоза тамом шуд — тугмаи харид ба «пурсидан» иваз мешавад
    final allOut = stock != null && p.colors.every((c) => p.sizes.every((z) => (stock['$c|$z'] ?? 0) <= 0));
    final related = s.products
        .where((x) => x.category == p.category && x.id != p.id && !s.soldOut(x.id))
        .take(4)
        .toList();
    final w = MediaQuery.sizeOf(context).width;
    return Scaffold(
      body: CustomScrollView(slivers: [
        SliverAppBar(
          pinned: true,
          backgroundColor: C.bg,
          leading: Padding(
            padding: const EdgeInsets.only(left: 8),
            child: IconButton.filledTonal(
              style: IconButton.styleFrom(backgroundColor: C.surface),
              icon: const Icon(Icons.arrow_back_rounded),
              onPressed: () => Navigator.pop(context),
            ),
          ),
          title: Text(Catalog.categoryName(p.category), style: TextStyle(fontSize: 14, color: C.sub)),
          actions: [Padding(padding: const EdgeInsets.only(right: 12), child: FavButton(p.id, size: 40))],
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                height: (w * 0.95).clamp(300, 460).toDouble(),
                key: _imgKey,
                child: _Gallery(
                  key: ValueKey(_color),
                  heroTag: 'img-${p.id}',
                  images: [p.image(_color), ...p.images.where((u) => u != p.image(_color))],
                ),
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
          sliver: SliverList.list(children: [
            FadeIn(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(Catalog.categoryName(p.category).toUpperCase(),
                    style: TextStyle(fontSize: 11, letterSpacing: 1.6, color: C.primary, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Text(tr(p.name), style: serifStyle(32, height: 1.1)),
                const SizedBox(height: 6),
                PriceRow(p, size: 20),
              ]),
            ),
            const SizedBox(height: 20),
            Row(children: [
              T('Ранг', style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(width: 8),
              Text(Catalog.colorName(_color), style: TextStyle(color: C.sub, fontSize: 13)),
            ]),
            const SizedBox(height: 10),
            Wrap(spacing: 12, children: [
              for (final c in p.colors)
                GestureDetector(
                  onTap: () => setState(() {
                    _color = c;
                    _qty = 1;
                  }),
                  child: AnimatedContainer(
                    duration: fast,
                    width: 44,
                    height: 44,
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: c == _color ? C.primary : C.border, width: 2),
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                          shape: BoxShape.circle, color: hexColor(Catalog.colors[c]?.hex ?? '#000000')),
                    ),
                  ),
                ),
            ]),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(child: T('Андоза', style: const TextStyle(fontWeight: FontWeight.w700))),
              TextButton.icon(
                onPressed: () => _sizeGuide(context, p),
                icon: Icon(Icons.straighten_rounded, size: 16, color: C.primary),
                label: T('Ҷадвали андозаҳо', style: TextStyle(color: C.primary, fontSize: 13)),
              ),
            ]),
            const SizedBox(height: 4),
            TweenAnimationBuilder<double>(
              key: ValueKey('shake$_shake'),
              tween: Tween(begin: _shake == 0 ? 1 : 0, end: 1),
              duration: const Duration(milliseconds: 520),
              builder: (_, v, child) => Transform.translate(
                offset: Offset(math.sin(v * math.pi * 6) * 10 * (1 - v), 0),
                child: child,
              ),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final z in p.sizes)
                GestureDetector(
                  onTap: soldOut(z)
                      ? null
                      : () => setState(() {
                            _size = z;
                            _sizeHint = false;
                            _qty = _qty.clamp(1, left() == 0 ? 1 : left());
                          }),
                  child: AnimatedScale(
                    scale: z == _size ? 1.06 : 1,
                    duration: normal,
                    curve: Curves.easeOutBack,
                    child: AnimatedContainer(
                      duration: normal,
                      curve: ease,
                      // андозаи тугма аз рӯи матн (на дар тамоми паҳнӣ)
                      constraints: const BoxConstraints(minWidth: 56, minHeight: 46),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: z == _size ? C.primary : C.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: z == _size ? C.primary : C.border, width: 1.2),
                      ),
                      child: Center(
                        widthFactor: 1,
                        heightFactor: 1,
                        child: Opacity(
                        opacity: soldOut(z) ? 0.4 : 1,
                        child: Text(z,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: z == _size ? C.onPrimary : C.text,
                              decoration: soldOut(z) ? TextDecoration.lineThrough : null,
                            )),
                        ),
                      ),
                    ),
                  ),
                ),
            ]),
            ),
            AnimatedSize(
              duration: normal,
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: _sizeHint
                    ? T('Аввал андозаро интихоб кунед', style: TextStyle(color: C.danger, fontSize: 12))
                    : _stockHint(stock, p),
              ),
            ),
            if (p.videoUrl.startsWith('http')) ...[
              const SizedBox(height: 16),
              _VideoButton(p.videoUrl),
            ],
            if (p.desc.isNotEmpty) ...[
              const SizedBox(height: 18),
              T('Тавсиф', style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(tr(p.desc), style: TextStyle(color: C.sub, fontSize: 14, height: 1.5)),
            ],
            const SizedBox(height: 18),
            CardBox(
              child: Column(children: [
                _perk(Icons.local_shipping_outlined, _deliveryText(s)),
                const SizedBox(height: 12),
                _perk(Icons.cached_rounded, tr('Иваз ё баргардонидан дар давоми 14 рӯз')),
                const SizedBox(height: 12),
                _perk(Icons.verified_outlined, tr('Пардохт ҳангоми гирифтан — бе пешпардохт')),
              ]),
            ),
            const SizedBox(height: 14),
            if (!allOut) GhostButton('Ҳозир харидан', () => _add(context, p, buy: true), icon: Icons.bolt_rounded),
            if (s.showContact('whatsapp')) ...[
              const SizedBox(height: 10),
              GhostButton('Пурсидан дар WhatsApp', () {
                final msg =
                    '${tr('Салом!')} ${tr(p.name)} (${Catalog.colorName(_color)}${_size == null ? '' : ', $_size'}) — ${money(p.price)}';
                final wa = s.setting('whatsapp').replaceAll(RegExp(r'\D'), '');
                launchUrl(Uri.parse('https://wa.me/$wa?text=${Uri.encodeComponent(msg)}'),
                    mode: LaunchMode.externalApplication);
              }, icon: Icons.chat_outlined),
            ],
          ]),
        ),
        if (related.isNotEmpty) ...[
          SliverToBoxAdapter(child: SectionHeader('Шояд писанд ояд')),
          ProductGrid(related),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 110)),
      ]),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
          decoration: BoxDecoration(
            color: C.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            boxShadow: [BoxShadow(color: C.shadow, blurRadius: 20, offset: Offset(0, -4))],
          ),
          child: allOut
              ? Row(children: [
                  Expanded(
                    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      T('Ҳоло тамом шуд', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                      T('Пурсед — кай боз меояд', style: TextStyle(color: C.sub, fontSize: 12)),
                    ]),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: GhostButton('Пурсидан', () => Navigator.pushNamed(context, '/chat'),
                        icon: Icons.chat_bubble_outline_rounded),
                  ),
                ])
              : Row(children: [
            QtyStepper(_qty, () => setState(() => _qty = (_qty - 1).clamp(1, AppConfig.maxQty)), () {
              final cap = left();
              if (_qty >= cap.clamp(1, AppConfig.maxQty)) {
                toast(context,
                    stock != null && _size != null && cap < AppConfig.maxQty
                        ? tr('Дар анбор ҳамагӣ {} дона').replaceFirst('{}', '${stock['$_color|$_size'] ?? 0}')
                        : tr('Ҳадди аксар ${AppConfig.maxQty} дона аз як маҳсулот'),
                    error: true);
                return;
              }
              setState(() => _qty++);
            }),
            const SizedBox(width: 12),
            Expanded(
              child: AnimatedSwitcher(
                duration: normal,
                transitionBuilder: (c, a) => ScaleTransition(scale: Tween(begin: 0.85, end: 1.0).animate(a), child: FadeTransition(opacity: a, child: c)),
                child: Sheen(
                  key: ValueKey(_added),
                  radius: BorderRadius.circular(8),
                  child: PrimaryButton(
                    _added ? 'Илова шуд' : 'Ба сабад',
                    () => _add(context, p),
                    icon: _added ? Icons.check_rounded : Icons.shopping_bag_outlined,
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  String _deliveryText(Store s) {
    final z = s.zones.isEmpty ? null : s.zones.first;
    if (z == null) return tr('Расонидан дар тамоми Тоҷикистон');
    final base = tr('Расонидан дар ${z.name} — ${money(z.fee)}');
    return z.freeFrom > 0 ? '$base${tr(', аз ${money(z.freeFrom)} ройгон')}' : base;
  }

  Widget _stockHint(Map<String, int>? stock, Product p) {
    if (stock == null) return const SizedBox(height: 0);
    if (p.sizes.every((z) => (stock['$_color|$z'] ?? 0) <= 0)) {
      return T('Ин ранг ҳоло тамом шуд', style: TextStyle(color: C.danger, fontSize: 12));
    }
    if (_size == null) {
      // шарҳ танҳо агар ягон андозаи ин ранг воқеан тамом шуда бошад
      return p.sizes.any((z) => (stock['$_color|$z'] ?? 0) <= 0)
          ? T('Хатзада — тамом шуд', style: TextStyle(color: C.sub, fontSize: 12))
          : const SizedBox(width: double.infinity);
    }
    final n = stock['$_color|$_size'] ?? 0;
    return Text(n <= 3 ? tr('Дар анбор кам монд: $n дона') : tr('Дар анбор ҳаст'),
        style: TextStyle(color: n <= 3 ? C.primary : C.sub, fontSize: 12));
  }

  Widget _perk(IconData ic, String text) => Row(children: [
        Icon(ic, size: 20, color: C.primary),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
      ]);

  Future<void> _add(BuildContext context, Product p, {bool buy = false}) async {
    final s = context.read<Store>();
    if (_size == null) {
      setState(() {
        _sizeHint = true;
        _shake++;
      });
      HapticFeedback.heavyImpact();
      toast(context, 'Аввал андозаро интихоб кунед', error: true);
      return;
    }
    // на зиёда аз он чи дар анбор монд (бо назардошти он чи аллакай дар сабад аст)
    var want = _qty;
    final stock = s.stockOf(p.id);
    if (stock != null) {
      final cap = ((stock['$_color|$_size'] ?? 0) - s.qtyInCart(p.id, _color, _size!)).clamp(0, AppConfig.maxQty);
      if (want > cap) want = cap;
    }
    final added = want > 0 ? s.addToCart(p.id, _color, _size!, want) : 0;
    if (added > 0 && added < _qty && mounted) {
      toast(context, tr('Дар анбор ҳамагӣ {} дона').replaceFirst('{}', '${stock?['$_color|$_size'] ?? added}'));
    }
    if (_qty > 1 && mounted) setState(() => _qty = 1);
    if (added == 0 && (!buy || s.qtyInCart(p.id, _color, _size!) == 0)) {
      toast(context, tr('Дар сабад аллакай ҳадди аксар (${AppConfig.maxQty} дона) ё ҳамаи бақия ҳаст'), error: true);
      return;
    }
    if (buy) {
      if (!s.loggedIn) {
        Navigator.pushNamed(context, '/login', arguments: '/checkout');
      } else {
        Navigator.pushNamed(context, '/checkout');
      }
      return;
    }
    setState(() => _added = true);
    flyToCart(context, _imgKey, p.image(_color));
    await Future.delayed(const Duration(milliseconds: 1400));
    if (mounted) setState(() => _added = false);
  }

  void _sizeGuide(BuildContext context, Product p) => showSizeGuide(context, pants: p.isPants);

}


/// Аксҳои маҳсулот: варақ задан, нуқтаҳо, ламс — экрани пурра бо калон кардан.
class _Gallery extends StatefulWidget {
  final List<String> images;
  final String heroTag;
  const _Gallery({super.key, required this.images, required this.heroTag});

  @override
  State<_Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<_Gallery> {
  final _pc = PageController();
  int _i = 0;

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  void _full() {
    Navigator.of(context).push(PageRouteBuilder(
      opaque: false,
      barrierColor: Colors.black,
      transitionDuration: const Duration(milliseconds: 280),
      pageBuilder: (ctx, anim, __) => FadeTransition(
        opacity: anim,
        child: _FullScreen(images: widget.images, initial: _i, heroTag: widget.heroTag),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final imgs = widget.images;
    return Stack(children: [
      Positioned.fill(
        child: GestureDetector(
          onTap: _full,
          child: PageView.builder(
            controller: _pc,
            itemCount: imgs.length,
            onPageChanged: (i) => setState(() => _i = i),
            itemBuilder: (_, i) => i == 0
                ? Hero(tag: widget.heroTag, child: FadeIn(child: ProductImage(imgs[i])))
                : ProductImage(imgs[i]),
          ),
        ),
      ),
      if (imgs.length > 1)
        Positioned(
          bottom: 12,
          left: 0,
          right: 0,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var j = 0; j < imgs.length; j++)
              AnimatedContainer(
                duration: normal,
                curve: ease,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: j == _i ? 20 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: j == _i ? C.primary : Colors.white.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
          ]),
        ),
      Positioned(
        right: 10,
        bottom: 10,
        child: IgnorePointer(
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.35), shape: BoxShape.circle),
            child: const Icon(Icons.zoom_out_map_rounded, size: 16, color: Colors.white),
          ),
        ),
      ),
    ]);
  }
}

class _FullScreen extends StatefulWidget {
  final List<String> images;
  final int initial;
  final String heroTag;
  const _FullScreen({required this.images, required this.initial, required this.heroTag});

  @override
  State<_FullScreen> createState() => _FullScreenState();
}

class _FullScreenState extends State<_FullScreen> with SingleTickerProviderStateMixin {
  late final _pc = PageController(initialPage: widget.initial);
  late int _i = widget.initial;
  final _tc = <int, TransformationController>{};
  bool _zoomed = false;
  double _drag = 0; // кашидан ба поён — пӯшидан
  Offset _tapAt = Offset.zero;
  late final AnimationController _zoomAnim =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 240));
  Animation<Matrix4>? _zoomTween;

  TransformationController _ctl(int i) => _tc.putIfAbsent(i, () {
        final c = TransformationController();
        c.addListener(() {
          final z = c.value.getMaxScaleOnAxis() > 1.01;
          if (z != _zoomed && i == _i) setState(() => _zoomed = z);
        });
        return c;
      });

  @override
  void initState() {
    super.initState();
    _zoomAnim.addListener(() {
      final t = _zoomTween;
      if (t != null) _ctl(_i).value = t.value;
    });
  }

  @override
  void dispose() {
    _pc.dispose();
    _zoomAnim.dispose();
    for (final c in _tc.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// Ду бор зарба — калон (2.5×) дар ҳамон ҷо ё баргаштан ба андозаи аслӣ.
  void _doubleTap() {
    final c = _ctl(_i);
    final Matrix4 end;
    if (c.value.getMaxScaleOnAxis() > 1.01) {
      end = Matrix4.identity();
    } else {
      const k = 2.5;
      end = Matrix4.identity()
        ..translateByDouble(-_tapAt.dx * (k - 1), -_tapAt.dy * (k - 1), 0, 1)
        ..scaleByDouble(k, k, 1, 1);
    }
    _zoomTween = Matrix4Tween(begin: c.value, end: end).animate(CurvedAnimation(parent: _zoomAnim, curve: ease));
    _zoomAnim.forward(from: 0);
    HapticFeedback.selectionClick();
  }

  void _go(int i) => _pc.animateToPage(i, duration: normal, curve: ease);

  @override
  Widget build(BuildContext context) {
    final imgs = widget.images;
    final fade = (1 - (_drag.abs() / 400)).clamp(0.0, 1.0);
    return Scaffold(
      backgroundColor: Colors.black.withValues(alpha: fade),
      body: Stack(children: [
        GestureDetector(
          // кашидан ба боло/поён (вақте калон нест) — экран пӯшида мешавад
          onVerticalDragUpdate: _zoomed ? null : (d) => setState(() => _drag += d.delta.dy),
          onVerticalDragEnd: _zoomed
              ? null
              : (d) {
                  if (_drag.abs() > 120 || (d.primaryVelocity ?? 0).abs() > 900) {
                    Navigator.pop(context);
                  } else {
                    setState(() => _drag = 0);
                  }
                },
          child: AnimatedContainer(
            duration: _drag == 0 ? normal : Duration.zero,
            curve: ease,
            transform: Matrix4.translationValues(0, _drag, 0),
            child: PageView.builder(
              controller: _pc,
              physics: _zoomed ? const NeverScrollableScrollPhysics() : const BouncingScrollPhysics(),
              itemCount: imgs.length,
              onPageChanged: (i) {
                _ctl(_i).value = Matrix4.identity(); // саҳифаи пешина ба андозаи аслӣ
                setState(() {
                  _i = i;
                  _zoomed = false;
                });
              },
              itemBuilder: (_, i) => GestureDetector(
                onDoubleTapDown: (d) => _tapAt = d.localPosition,
                onDoubleTap: _doubleTap,
                child: InteractiveViewer(
                  transformationController: _ctl(i),
                  minScale: 1,
                  maxScale: 5,
                  child: Center(
                    child: i == widget.initial
                        ? Hero(tag: '${widget.heroTag}-full', child: ProductImage(imgs[i], fit: BoxFit.contain))
                        : ProductImage(imgs[i], fit: BoxFit.contain),
                  ),
                ),
              ),
            ),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              IconButton.filledTonal(
                style: IconButton.styleFrom(backgroundColor: Colors.white12),
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded, color: Colors.white),
              ),
              const Spacer(),
              if (imgs.length > 1)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: Colors.white12, borderRadius: BorderRadius.circular(20)),
                  child: Text('${_i + 1} / ${imgs.length}',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                ),
              const SizedBox(width: 8),
            ]),
          ),
        ),
        // аксҳои хурд дар поён — бо як зарба ба акси дилхоҳ
        if (imgs.length > 1)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: AnimatedOpacity(
                duration: normal,
                opacity: _zoomed ? 0 : fade,
                child: SizedBox(
                  height: 76,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    itemCount: imgs.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, j) => GestureDetector(
                      onTap: () => _go(j),
                      child: AnimatedContainer(
                        duration: normal,
                        width: 52,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: j == _i ? C.primary : Colors.white24, width: j == _i ? 2 : 1),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Opacity(opacity: j == _i ? 1 : 0.6, child: ProductImage(imgs[j])),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (imgs.length == 1 || !_zoomed)
          Positioned(
            left: 0,
            right: 0,
            bottom: imgs.length > 1 ? 92 : 24,
            child: SafeArea(
              top: false,
              child: AnimatedOpacity(
                duration: normal,
                opacity: _zoomed ? 0 : 0.7 * fade,
                child: Text(tr('Ду бор зарба — калон · ба поён кашед — пӯшидан'),
                    textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ),
            ),
          ),
      ]),
    );
  }
}


/// Тугмаи «Видеоро тамошо кунед» — видеои маҳсулот дар Instagram / TikTok / YouTube.
class _VideoButton extends StatelessWidget {
  final String url;
  const _VideoButton(this.url);

  String get _source {
    final u = url.toLowerCase();
    if (u.contains('instagram')) return 'Instagram';
    if (u.contains('tiktok')) return 'TikTok';
    if (u.contains('youtu')) return 'YouTube';
    return '';
  }

  @override
  Widget build(BuildContext context) {
    return Pressable(
      scale: 0.98,
      onTap: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
      child: Sheen(
        radius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: C.tones(const [Color(0xFF2E1F10), Color(0xFF6E472B)])),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: C.borderFocus),
          ),
          child: Row(children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: C.primary, shape: BoxShape.circle),
              child: Icon(Icons.play_arrow_rounded, color: C.onPrimary, size: 30),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                T('Видеоро тамошо кунед', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                if (_source.isNotEmpty) Text(_source, style: TextStyle(color: C.sub, fontSize: 12)),
              ]),
            ),
            Icon(Icons.open_in_new_rounded, color: C.primary, size: 20),
          ]),
        ),
      ),
    );
  }
}
