import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../banner_kit.dart';
import '../fx.dart';
import '../i18n.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

class HomeTab extends StatelessWidget {
  const HomeTab({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Store>();
    final news = s.products.where((p) => p.tags.contains('new')).toList();
    final hits = s.products.where((p) => p.tags.contains('hit')).toList();
    return RefreshIndicator(
      color: C.primary,
      backgroundColor: C.surface,
      onRefresh: s.sync,
      child: CustomScrollView(slivers: [
        SliverToBoxAdapter(child: _Header()),
        SliverToBoxAdapter(child: FadeIn(child: _Hero(slides: _slides(s)))),
        SliverToBoxAdapter(child: FadeIn(index: 1, child: _Categories())),
        if (s.products.isEmpty && !s.synced && !s.syncFailed) const ProductSkeletonGrid(),
        if (s.products.isEmpty && s.syncFailed)
          SliverToBoxAdapter(
            child: Padding(padding: const EdgeInsets.fromLTRB(18, 24, 18, 0), child: OfflineCard(onRetry: s.sync)),
          ),
        if (s.products.isEmpty && s.synced)
          SliverToBoxAdapter(
            child: FadeIn(
              index: 2,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 24, 18, 0),
                child: CardBox(
                  padding: const EdgeInsets.all(22),
                  child: Column(children: [
                    Icon(Icons.checkroom, color: C.primary, size: 40),
                    const SizedBox(height: 10),
                    T('Коллексияи нав ба зудӣ', style: serifStyle(26), align: TextAlign.center),
                    const SizedBox(height: 6),
                    T('Ҳоло маҳсулот омода мешавад. Савол дошта бошед — ба мо нависед.',
                        style: TextStyle(color: C.sub), align: TextAlign.center),
                    const SizedBox(height: 14),
                    GhostButton('Чат бо SHUMAN', () => Navigator.pushNamed(context, '/chat'),
                        icon: Icons.chat_bubble_outline_rounded),
                  ]),
                ),
              ),
            ),
          ),
        if (s.products.isNotEmpty) ...[
        SliverToBoxAdapter(
          child: SectionHeader('Навигариҳо',
              sub: 'Коллексияи охирин', action: 'Ҳама', onAction: () => s.openCategory('all', 'new')),
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 290,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              scrollDirection: Axis.horizontal,
              itemCount: (news.isEmpty ? s.products : news).length,
              separatorBuilder: (_, __) => const SizedBox(width: 14),
              itemBuilder: (_, i) => FadeIn(
                  index: i, child: ProductCard((news.isEmpty ? s.products : news)[i], width: 190, imageHeight: 200)),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SectionHeader('Маъмул',
              sub: 'Интихоби харидорони мо', action: 'Ҳама', onAction: () => s.openCategory('all', 'hit')),
        ),
        ProductGrid(hits.isEmpty ? s.products.take(8).toList() : hits),
        ],
        SliverToBoxAdapter(child: _Perks()),
        SliverToBoxAdapter(child: _Footer(s)),
        const SliverToBoxAdapter(child: SizedBox(height: 110)),
      ]),
    );
  }

  List<_Slide> _slides(Store s) {
    final out = <_Slide>[];
    String loc(Map b, String k) {
      final v = I18n.lang == 'tg' ? '' : '${b['${k}_${I18n.lang}'] ?? ''}';
      return v.isNotEmpty ? v : '${b[k] ?? ''}';
    }

    for (final b in s.banners) {
      final target = '${b['target'] ?? ''}';
      out.add(_Slide(
        badge: loc(b, 'badge'),
        title: loc(b, 'title'),
        sub: loc(b, 'subtitle'),
        cta: loc(b, 'cta').isNotEmpty ? loc(b, 'cta') : (loc(b, 'cta_label').isNotEmpty ? loc(b, 'cta_label') : 'Дидан'),
        image: '${b['image_url'] ?? ''}',
        art: BannerKit.artFor(b),
        colors: BannerKit.styles['${b['style'] ?? ''}'],
        product: s.products.isEmpty ? null : s.products[out.length % s.products.length],
        onTap: () {
          if (target == 'sale') {
            s.openCategory('all', 'sale');
          } else if (target == 'new') {
            s.openCategory('all', 'new');
          } else if (target.startsWith('cat:')) {
            s.openCategory(target.substring(4));
          } else {
            s.openCategory('all');
          }
        },
      ));
    }
    out.add(_Slide(
      badge: s.setting('hero_badge'),
      title: s.setting('hero_title'),
      sub: s.setting('hero_subtitle'),
      cta: 'Харид кардан',
      product: s.products.isEmpty ? null : s.products.first,
      onTap: () => s.openCategory('all'),
    ));
    final sale = s.products.where((p) => p.discount > 0).toList();
    if (sale.isNotEmpty) {
      sale.sort((a, b) => b.discount.compareTo(a.discount));
      out.add(_Slide(
        badge: 'ТАХФИФҲО',
        title: 'То −${sale.first.discount}%\nбарои ${sale.length} маҳсулот',
        sub: 'Нархҳои махсус — то тамом шудани захира.',
        cta: 'Дидан',
        art: BannerKit.templateArt('big_sale'),
        product: sale.first,
        onTap: () => s.openCategory('all', 'sale'),
      ));
    }
    final z = s.zones.isEmpty ? null : s.zones.first;
    if (z != null && z.freeFrom > 0) {
      out.add(_Slide(
        badge: 'РАСОНИДАН',
        title: 'Ройгон\nдар ${z.name}',
        sub: 'Ҳангоми фармоиш аз ${money(z.freeFrom)}. Пардохт — ҳангоми гирифтан.',
        cta: 'Каталог',
        art: BannerKit.templateArt('free_delivery'),
        product: s.products.where((p) => p.category == 'jackets').firstOrNull,
        onTap: () => s.openCategory('all'),
      ));
    }
    return out;
  }
}

/// Поёни саҳифа: шабакаҳо, саҳифаҳои ҳуқуқӣ, ©.
class _Footer extends StatelessWidget {
  final Store s;
  const _Footer(this.s);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 28, 18, 0),
      child: Column(children: [
        Divider(color: C.border),
        const SizedBox(height: 18),
        Text('SHUMAN', style: serifStyle(26).copyWith(letterSpacing: 6)),
        const SizedBox(height: 4),
        T('Либоси мардона · Душанбе', style: TextStyle(color: C.sub, fontSize: 12)),
        const SizedBox(height: 16),
        SocialRow(s),
        const SizedBox(height: 14),
        Wrap(alignment: WrapAlignment.center, spacing: 4, children: [
          TextButton(
              onPressed: () => Navigator.pushNamed(context, '/page', arguments: 'privacy'),
              child: T('Сиёсати махфият', style: TextStyle(color: C.sub, fontSize: 12))),
          TextButton(
              onPressed: () => Navigator.pushNamed(context, '/page', arguments: 'terms'),
              child: T('Шартҳои истифода', style: TextStyle(color: C.sub, fontSize: 12))),
          TextButton(
              onPressed: () => Navigator.pushNamed(context, '/contacts'),
              child: T('Тамос', style: TextStyle(color: C.sub, fontSize: 12))),
        ]),
        Text('© 2026 SHUMAN', style: TextStyle(color: C.muted, fontSize: 11, letterSpacing: 1)),
      ]),
    );
  }
}

class _Header extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final s = context.watch<Store>();
    final name = s.displayName.split(' ').first;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
      child: Row(children: [
        Container(
          width: 44,
          height: 44,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(12)),
          child: Image.asset(C.logo),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            T(name.isEmpty ? 'Хуш омадед' : '${tr('Салом')}, $name', style: TextStyle(fontSize: 13, color: C.sub)),
            Text('SHUMAN',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: C.text)),
          ]),
        ),
        _RoundIcon(Icons.search_rounded, s.openSearch),
      ]),
    );
  }
}

class _RoundIcon extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _RoundIcon(this.icon, this.onTap);

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
              color: C.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.border)),
          child: Icon(icon, color: C.text, size: 22),
        ),
      );
}

class _Slide {
  final String badge, title, sub, cta, image;
  final String? art; // расми пурраи баннер (шаблон ё акси админ)
  final List<Color>? colors; // ранги баннери админ (Наврӯз — заъфаронӣ ва ғ.)
  final Product? product;
  final VoidCallback onTap;
  _Slide({
    required this.badge,
    required this.title,
    required this.sub,
    required this.cta,
    this.image = '',
    this.art,
    this.colors,
    this.product,
    required this.onTap,
  });
}

/// Баннери асосӣ: ҳар 5 сония худкор, ангушт ҳам мекашад.
class _Hero extends StatefulWidget {
  final List<_Slide> slides;
  const _Hero({required this.slides});

  @override
  State<_Hero> createState() => _HeroState();
}

class _HeroState extends State<_Hero> {
  final _pc = PageController();
  Timer? _timer;
  int _i = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || widget.slides.length < 2 || !_pc.hasClients) return;
      if (context.read<Store>().tab.value != 0) return; // дар таби дигар — баннер меистад
      if (ModalRoute.of(context)?.isCurrent == false) return; // экрани дигар болои он кушода аст
      _pc.animateToPage((_i + 1) % widget.slides.length, duration: const Duration(milliseconds: 520), curve: ease);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final slides = widget.slides;
    return Column(children: [
      SizedBox(
        height: 236,
        child: PageView.builder(
          controller: _pc,
          itemCount: slides.length,
          onPageChanged: (i) => setState(() => _i = i),
          itemBuilder: (_, i) => AnimatedBuilder(
            animation: _pc,
            builder: (_, child) {
              var d = 0.0;
              if (_pc.position.haveDimensions) d = ((_pc.page ?? 0) - i).abs().clamp(0, 1).toDouble();
              return Transform.scale(scale: 1 - 0.05 * d, child: Opacity(opacity: 1 - 0.35 * d, child: child));
            },
            child: _slide(slides[i], i),
          ),
        ),
      ),
      const SizedBox(height: 10),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var j = 0; j < slides.length; j++)
          AnimatedContainer(
            duration: normal,
            curve: ease,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: j == _i ? 22 : 6,
            height: 6,
            decoration: BoxDecoration(color: j == _i ? C.primary : C.border, borderRadius: BorderRadius.circular(3)),
          ),
      ]),
    ]);
  }

  /// Баннер бо расм: матн дар чап, ранги матн ҳамеша равшан (расм торик аст).
  Widget _artSlide(_Slide s) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Pressable(
        scale: 0.98,
        onTap: s.onTap,
        child: Sheen(
          radius: BorderRadius.circular(14),
          every: const Duration(seconds: 5),
          child: BannerCanvas(
            art: s.art!,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
              child: LayoutBuilder(
                builder: (context, box) => Align(
                  alignment: Alignment.centerLeft,
                  child: SizedBox(
                    width: box.maxWidth * 0.64,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: SizedBox(
                        width: box.maxWidth * 0.64,
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                          if (s.badge.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: const Color(0x33000000),
                                border: Border.all(color: OnArt.badge.withValues(alpha: 0.7)),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(tr(s.badge).toUpperCase(),
                                  maxLines: 1,
                                  style: const TextStyle(
                                      fontSize: 10, letterSpacing: 1.4, color: OnArt.badge, fontWeight: FontWeight.w700)),
                            ),
                          const SizedBox(height: 10),
                          Text(tr(s.title),
                              maxLines: 3,
                              style: serifStyle(29, height: 1.04, color: OnArt.title).copyWith(
                                  shadows: const [Shadow(color: Color(0x99000000), blurRadius: 12)])),
                          const SizedBox(height: 6),
                          Text(tr(s.sub),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12.5, color: OnArt.sub, height: 1.35)),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                            decoration: BoxDecoration(color: OnArt.button, borderRadius: BorderRadius.circular(8)),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Text(tr(s.cta),
                                  style: const TextStyle(color: OnArt.onButton, fontSize: 13, fontWeight: FontWeight.w800)),
                              const SizedBox(width: 6),
                              const Icon(Icons.arrow_forward_rounded, color: OnArt.onButton, size: 16),
                            ]),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _slide(_Slide s, int i) {
    if (s.art != null) return _artSlide(s);
    final g = C.tones(s.colors ?? heroGradients[i % heroGradients.length]);
    final img = s.image.isNotEmpty ? s.image : s.product?.image();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Pressable(
        scale: 0.98,
        onTap: s.onTap,
        child: Sheen(
          radius: BorderRadius.circular(14),
          every: const Duration(seconds: 5),
          child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: g, begin: Alignment.topLeft, end: Alignment.bottomRight),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: C.border),
          ),
          child: Row(children: [
            Expanded(
              // ҳамаи матн ва тугма ҳамеша дар баннер ҷой мегиранд: агар ҷой нарасад — нарм хурд мешаванд
              child: LayoutBuilder(
                builder: (context, box) => FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: SizedBox(
                    width: box.maxWidth,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min,
                  children: [
                if (s.badge.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                        border: Border.all(color: C.borderFocus), borderRadius: BorderRadius.circular(6)),
                    // матни дароз хурдтар мешавад, на бурида
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(tr(s.badge).toUpperCase(),
                          maxLines: 1,
                          style: TextStyle(
                              fontSize: 10, letterSpacing: 1.2, color: C.primary, fontWeight: FontWeight.w600)),
                    ),
                  ),
                const SizedBox(height: 10),
                Text(tr(s.title), maxLines: 3, style: serifStyle(28, height: 1.05)),
                const SizedBox(height: 6),
                Text(tr(s.sub),
                    maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: C.sub)),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                  decoration: BoxDecoration(color: C.primary, borderRadius: BorderRadius.circular(8)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(tr(s.cta),
                        style: TextStyle(color: C.onPrimary, fontSize: 13, fontWeight: FontWeight.w700)),
                    const SizedBox(width: 6),
                    Icon(Icons.arrow_forward_rounded, color: C.onPrimary, size: 16),
                  ]),
                ),
              ]),
                  ),
                ),
              ),
            ),
            if (img != null) ...[
              const SizedBox(width: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(width: 118, height: 118, child: ProductImage(img)),
              ),
            ],
          ]),
        ),
        ),
      ),
    );
  }
}

class _Categories extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final s = context.watch<Store>();
    final cats = s.shopCategories;
    if (cats.isEmpty) return const SizedBox(height: 8);
    return SizedBox(
      height: 112,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
        scrollDirection: Axis.horizontal,
        itemCount: cats.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (_, i) {
          final c = cats[i];
          final p = s.products.where((x) => x.category == c.id).firstOrNull;
          return Pressable(
            onTap: () => s.openCategory(c.id),
            child: SizedBox(
              width: 72,
              child: Column(children: [
                Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: C.borderFocus),
                    color: C.photoBg,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: p == null ? Icon(Icons.checkroom, color: C.primary) : ProductImage(p.image()),
                ),
                const SizedBox(height: 6),
                Text(tr(c.name),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: C.text, fontWeight: FontWeight.w600)),
              ]),
            ),
          );
        },
      ),
    );
  }
}

class _Perks extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final z = context.select<Store, Zone?>((s) => s.zones.isEmpty ? null : s.zones.first);
    Widget perk(IconData ic, String a, String b) => Expanded(
          child: CardBox(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(ic, color: C.primary, size: 22),
              const SizedBox(height: 8),
              T(a, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              const SizedBox(height: 2),
              Text(b, maxLines: 2, style: TextStyle(fontSize: 11, color: C.sub)),
            ]),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 28, 18, 0),
      child: Row(children: [
        perk(Icons.local_shipping_outlined, 'Расонидан',
            z == null ? tr('Дар тамоми Тоҷикистон') : '${tr(z.name)} — ${money(z.fee)}'),
        const SizedBox(width: 10),
        perk(Icons.payments_outlined, 'Пардохт', tr('Ҳангоми гирифтан')),
        const SizedBox(width: 10),
        perk(Icons.cached_rounded, 'Иваз', tr('Дар давоми 14 рӯз')),
      ]),
    );
  }
}
