import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'i18n.dart';
import 'models.dart';
import 'store.dart';
import 'theme.dart';

/// Матн бо тарҷумаи худкор.
class T extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextAlign? align;
  const T(this.text, {super.key, this.style, this.maxLines, this.align});

  @override
  Widget build(BuildContext context) => Text(tr(text),
      style: style, maxLines: maxLines, overflow: maxLines == null ? null : TextOverflow.ellipsis, textAlign: align);
}

void toast(BuildContext context, String msg, {bool error = false}) {
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    content: Text(tr(msg), style: TextStyle(color: error ? C.danger : C.text)),
    backgroundColor: error ? C.dangerSoft : C.surface2,
    duration: const Duration(milliseconds: 2200),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
  ));
}

/// Акс: аз шабака (бо кеш) ё аз assets.
class ProductImage extends StatelessWidget {
  final String src;
  final BoxFit fit;
  const ProductImage(this.src, {super.key, this.fit = BoxFit.cover});

  @override
  Widget build(BuildContext context) {
    final ph = Container(color: C.photoBg);
    if (src.startsWith('http')) {
      return CachedNetworkImage(
        imageUrl: src,
        fit: fit,
        fadeInDuration: const Duration(milliseconds: 260),
        placeholder: (_, __) => const Shimmer(),
        errorWidget: (_, __, ___) => Container(
          color: C.photoBg,
          alignment: Alignment.center,
          child: const Icon(Icons.image_not_supported_outlined, color: Color(0x55000000)),
        ),
      );
    }
    return Image.asset(src, fit: fit, gaplessPlayback: true, errorBuilder: (_, __, ___) => ph);
  }
}

/// Тугмаи асосии биринҷӣ бо аниматсияи «пахш».
class PrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool busy;
  final double height;
  const PrimaryButton(this.label, this.onTap, {super.key, this.icon, this.busy = false, this.height = 54});

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: busy ? null : onTap,
      child: AnimatedContainer(
        duration: normal,
        curve: ease,
        height: height,
        decoration: BoxDecoration(
          color: onTap == null ? C.primary.withValues(alpha: 0.45) : C.primary,
          borderRadius: BorderRadius.circular(8),
        ),
        alignment: Alignment.center,
        child: busy
            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: C.onPrimary))
            : Row(mainAxisSize: MainAxisSize.min, children: [
                if (icon != null) ...[Icon(icon, color: C.onPrimary, size: 20), const SizedBox(width: 10)],
                Flexible(
                  child: Text(tr(label),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: C.onPrimary, fontSize: 15, fontWeight: FontWeight.w700)),
                ),
              ]),
      ),
    );
  }
}

class GhostButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final Color color;
  const GhostButton(this.label, this.onTap, {super.key, this.icon, this.color = C.text});

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Container(
        height: 50,
        decoration: BoxDecoration(border: Border.all(color: C.border), borderRadius: BorderRadius.circular(8)),
        alignment: Alignment.center,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, color: color, size: 18), const SizedBox(width: 8)],
          Text(tr(label), style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.w600)),
        ]),
      ),
    );
  }
}

/// Ҳар чизи ламсшаванда: ҳангоми пахш андаке хурд мешавад (scale 0.96).
class Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  const Pressable({super.key, required this.child, this.onTap, this.scale = 0.96});

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null ? null : (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: widget.onTap,
      child: AnimatedScale(scale: _down ? widget.scale : 1, duration: fast, curve: ease, child: widget.child),
    );
  }
}

/// Пайдошавии нарм (fade + андаке аз поён) бо таъхир барои рӯйхатҳо.
class FadeIn extends StatefulWidget {
  final Widget child;
  final int index;
  const FadeIn({super.key, required this.child, this.index = 0});

  @override
  State<FadeIn> createState() => _FadeInState();
}

class _FadeInState extends State<FadeIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: Duration(milliseconds: 320 + 30 * widget.index.clamp(0, 8)));
  late final Animation<double> _a = CurvedAnimation(parent: _c, curve: ease);

  @override
  void initState() {
    super.initState();
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _a,
      child: widget.child,
      builder: (_, child) => Opacity(
        opacity: _a.value,
        child: Transform.translate(offset: Offset(0, 14 * (1 - _a.value)), child: child),
      ),
    );
  }
}

class Badge2 extends StatelessWidget {
  final String text;
  final Color bg, fg;
  const Badge2(this.text, this.bg, this.fg, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
        child: Text(tr(text),
            style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.8)),
      );
}

class FavButton extends StatefulWidget {
  final String pid;
  final double size;
  const FavButton(this.pid, {super.key, this.size = 36});

  @override
  State<FavButton> createState() => _FavButtonState();
}

class _FavButtonState extends State<FavButton> {
  double _scale = 1;

  @override
  Widget build(BuildContext context) {
    final on = context.select<Store, bool>((s) => s.isFav(widget.pid));
    return GestureDetector(
      onTap: () async {
        final now = context.read<Store>().toggleFav(widget.pid);
        setState(() => _scale = 1.35);
        await Future.delayed(const Duration(milliseconds: 160));
        if (mounted) setState(() => _scale = 1);
        if (context.mounted) toast(context, now ? 'Ба дӯстдоштаҳо илова шуд' : 'Аз дӯстдоштаҳо хориҷ шуд');
      },
      child: AnimatedScale(
        scale: _scale,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutBack,
        child: Container(
          width: widget.size,
          height: widget.size,
          decoration: const BoxDecoration(color: C.surface, shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: C.shadow, blurRadius: 6)]),
          child: AnimatedSwitcher(
            duration: fast,
            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
            child: Icon(on ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                key: ValueKey(on), color: on ? C.danger : C.text, size: widget.size * 0.52),
          ),
        ),
      ),
    );
  }
}

class PriceRow extends StatelessWidget {
  final Product p;
  final double size;
  const PriceRow(this.p, {super.key, this.size = 15});

  @override
  Widget build(BuildContext context) => Wrap(crossAxisAlignment: WrapCrossAlignment.end, spacing: 6, children: [
        // нарх — ҳамеша бо як ҳуруф ва рақамҳои баробар (дар корт, сабад ва саҳифаи маҳсулот)
        Text(money(p.price),
            style: TextStyle(
                fontSize: size, fontWeight: FontWeight.w800, color: p.discount > 0 ? C.danger : C.primary,
                fontFeatures: const [FontFeature.tabularFigures()], height: 1.2)),
        if (p.discount > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 1),
            child: Text(money(p.oldPrice!),
                style: TextStyle(
                    fontSize: size - 3, color: C.muted, decoration: TextDecoration.lineThrough, height: 1.2)),
          ),
      ]);
}

class ProductCard extends StatelessWidget {
  final Product p;
  final double imageHeight;
  final double? width;
  const ProductCard(this.p, {super.key, this.imageHeight = 200, this.width});

  @override
  Widget build(BuildContext context) {
    final out = context.select<Store, bool>((s) => s.soldOut(p.id));
    Widget? tag;
    if (out) {
      tag = const Badge2('Тамом шуд', C.surface2, C.sub);
    } else if (p.discount > 0) {
      tag = Badge2('−${p.discount}%', C.dangerFill, C.text);
    } else if (p.tags.contains('new')) {
      tag = const Badge2('НАВ', C.primary, C.onPrimary);
    } else if (p.tags.contains('hit')) {
      tag = const Badge2('ХИТ', C.cognac, C.text);
    }
    return Pressable(
      onTap: () => Navigator.of(context).pushNamed('/product', arguments: p.id),
      child: SizedBox(
        width: width,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 14, offset: Offset(0, 6))],
            ),
            child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: imageHeight,
              child: Stack(fit: StackFit.expand, children: [
                Hero(
                  tag: 'img-${p.id}',
                  child: out
                      // тамомшуда — хокистарранг ва хира, то харидор фавран бинад
                      ? Opacity(
                          opacity: 0.5,
                          child: ColorFiltered(
                            colorFilter: const ColorFilter.matrix([
                              0.33, 0.59, 0.08, 0, 0, 0.33, 0.59, 0.08, 0, 0, //
                              0.33, 0.59, 0.08, 0, 0, 0, 0, 0, 1, 0,
                            ]),
                            child: ProductImage(p.image()),
                          ),
                        )
                      : ProductImage(p.image()),
                ),
                Positioned(left: 8, top: 8, child: tag ?? const SizedBox()),
                Positioned(right: 8, top: 8, child: FavButton(p.id, size: 34)),
              ]),
            ),
          ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(Catalog.categoryName(p.category), style: const TextStyle(fontSize: 11, color: C.sub), maxLines: 1),
              const SizedBox(height: 2),
              Text(tr(p.name),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: C.text)),
              const SizedBox(height: 3),
              Row(children: [
                Expanded(child: PriceRow(p)),
                for (final c in p.colors.take(4))
                  Container(
                    margin: const EdgeInsets.only(left: 4),
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                        color: hexColor(Catalog.colors[c]?.hex ?? '#000000'),
                        shape: BoxShape.circle,
                        border: Border.all(color: C.border)),
                  ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Скелети кортҳо ҳангоми аввалин боркунӣ (на «маҳсулот нест»).
class ProductSkeletonGrid extends StatelessWidget {
  final int count;
  const ProductSkeletonGrid({super.key, this.count = 4});

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final cols = w >= 1100 ? 4 : (w >= 700 ? 3 : 2);
    Widget bar(double width, double h) => SizedBox(
        width: width, height: h, child: Shimmer(dark: true, radius: BorderRadius.circular(4)));
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(18, 22, 18, 0),
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols, crossAxisSpacing: 14, mainAxisSpacing: 20, mainAxisExtent: 286),
        delegate: SliverChildBuilderDelegate(
          (c, i) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(height: 200, width: double.infinity, child: Shimmer(dark: true, radius: BorderRadius.circular(12))),
            const SizedBox(height: 12),
            bar(60, 10),
            const SizedBox(height: 8),
            bar(120, 14),
            const SizedBox(height: 8),
            bar(70, 14),
          ]),
          childCount: count,
        ),
      ),
    );
  }
}

/// Интернет нест ва ҳанӯз ягон маҳсулот бор нашуд — бо тугмаи «Боз кӯшиш».
class OfflineCard extends StatefulWidget {
  final Future<void> Function() onRetry;
  const OfflineCard({super.key, required this.onRetry});

  @override
  State<OfflineCard> createState() => _OfflineCardState();
}

class _OfflineCardState extends State<OfflineCard> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) => CardBox(
        padding: const EdgeInsets.all(22),
        child: Column(children: [
          const Icon(Icons.wifi_off_rounded, color: C.primary, size: 40),
          const SizedBox(height: 10),
          T('Интернет нест', style: serifStyle(26), align: TextAlign.center),
          const SizedBox(height: 6),
          T('Пайвастро санҷед ва боз кӯшиш кунед.', style: const TextStyle(color: C.sub), align: TextAlign.center),
          const SizedBox(height: 14),
          GhostButton('Боз кӯшиш', _busy
              ? null
              : () async {
                  setState(() => _busy = true);
                  await widget.onRetry();
                  if (mounted) setState(() => _busy = false);
                }, icon: Icons.refresh_rounded),
        ]),
      );
}

class ProductGrid extends StatelessWidget {
  final List<Product> items;
  const ProductGrid(this.items, {super.key});

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final cols = w >= 1100 ? 4 : (w >= 700 ? 3 : 2);
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols, crossAxisSpacing: 14, mainAxisSpacing: 20, mainAxisExtent: 286),
        delegate: SliverChildBuilderDelegate(
          (c, i) => FadeIn(index: i % 8, child: ProductCard(items[i])),
          childCount: items.length,
        ),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final String? sub, action;
  final VoidCallback? onAction;
  const SectionHeader(this.title, {super.key, this.sub, this.action, this.onAction});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 26, 10, 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              T(title, style: serifStyle(24)),
              // хати биринҷӣ зери сарлавҳа ҳангоми пайдо шудан дароз мешавад
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 900),
                curve: Curves.easeOutCubic,
                builder: (_, v, __) => Container(
                  margin: const EdgeInsets.only(top: 3, bottom: 4),
                  width: 34 * v,
                  height: 2,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [C.primary, Color(0x00C29B61)]),
                    borderRadius: BorderRadius.circular(1),
                  ),
                ),
              ),
              if (sub != null) T(sub!, style: const TextStyle(fontSize: 12, color: C.sub)),
            ]),
          ),
          if (action != null)
            TextButton.icon(
              onPressed: onAction,
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.arrow_forward_rounded, size: 16, color: C.primary),
              label: T(action!, style: const TextStyle(color: C.primary, fontWeight: FontWeight.w600)),
            ),
        ]),
      );
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title, sub;
  final String? action;
  final VoidCallback? onAction;
  const EmptyState(this.icon, this.title, this.sub, {super.key, this.action, this.onAction});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 56, horizontal: 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          FadeIn(
            child: Container(
              width: 108,
              height: 108,
              decoration: const BoxDecoration(color: C.primarySoft, shape: BoxShape.circle),
              child: Icon(icon, size: 44, color: C.primary),
            ),
          ),
          const SizedBox(height: 18),
          T(title, style: serifStyle(26), align: TextAlign.center),
          const SizedBox(height: 8),
          T(sub, style: const TextStyle(fontSize: 14, color: C.sub), align: TextAlign.center),
          if (action != null) ...[const SizedBox(height: 22), PrimaryButton(action!, onAction)],
        ]),
      );
}

class CardBox extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  const CardBox({super.key, required this.child, this.padding = const EdgeInsets.all(16)});

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: C.border),
        ),
        child: child,
      );
}

/// Рақами миқдор бо гузариши нарм.
class Counter extends StatelessWidget {
  final int value;
  const Counter(this.value, {super.key});

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 180),
        transitionBuilder: (c, a) => ScaleTransition(scale: a, child: FadeTransition(opacity: a, child: c)),
        child: SizedBox(
          key: ValueKey(value),
          width: 26,
          child: Text('$value',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: C.text)),
        ),
      );
}

class QtyStepper extends StatelessWidget {
  final int value;
  final VoidCallback onMinus, onPlus;
  const QtyStepper(this.value, this.onMinus, this.onPlus, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        height: 44,
        decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(12)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(onPressed: onMinus, icon: const Icon(Icons.remove_rounded, size: 18)),
          Counter(value),
          IconButton(onPressed: onPlus, icon: const Icon(Icons.add_rounded, size: 18)),
        ]),
      );
}


/// Ҷадвали андозаҳо. [pants] null — ҳарду ҷадвал (аз «Профил»).
void showSizeGuide(BuildContext context, {bool? pants}) {
  Widget table(bool isPants) {
    final rows = isPants ? Catalog.sizePants : Catalog.sizeTops;
    final head = isPants ? ['Андоза', 'Камар (см)'] : ['Андоза', 'Сина (см)', 'RU'];
    return Table(children: [
      TableRow(
        decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(8)),
        children: [
          for (final h in head)
            Padding(padding: const EdgeInsets.all(10), child: T(h, style: const TextStyle(fontWeight: FontWeight.w700))),
        ],
      ),
      for (final r in rows) TableRow(children: [for (final c in r) Padding(padding: const EdgeInsets.all(10), child: Text(c))]),
    ]);
  }

  showModalBottomSheet(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          T('Ҷадвали андозаҳо', style: serifStyle(26)),
          const SizedBox(height: 12),
          if (pants != true) ...[
            if (pants == null) T('Футболка, курта, худи, свитер, куртка', style: const TextStyle(color: C.sub, fontSize: 13)),
            const SizedBox(height: 8),
            table(false),
          ],
          if (pants == null) const SizedBox(height: 20),
          if (pants != false) ...[
            if (pants == null) T('Шимҳо', style: const TextStyle(color: C.sub, fontSize: 13)),
            const SizedBox(height: 8),
            table(true),
          ],
        ]),
      ),
    ),
  );
}


/// Тугмаҳои шабакаҳо (WhatsApp, Telegram, Instagram, занг) — танҳо онҳое, ки админ пур кардааст.
class SocialRow extends StatelessWidget {
  final Store s;
  const SocialRow(this.s, {super.key});

  @override
  Widget build(BuildContext context) {
    final items = <(IconData, String, String)>[
      if (s.showContact('whatsapp')) (Icons.chat_outlined, 'WhatsApp', 'https://wa.me/${s.setting('whatsapp')}'),
      if (s.showContact('telegram')) (Icons.send_outlined, 'Telegram', 'https://t.me/${s.setting('telegram')}'),
      if (s.showContact('instagram')) (Icons.camera_alt_outlined, 'Instagram', 'https://instagram.com/${s.setting('instagram')}'),
      if (s.showContact('phone')) (Icons.phone_outlined, 'Занг', 'tel:${s.setting('phone').replaceAll(' ', '')}'),
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      for (final it in items)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Tooltip(
            message: it.$2,
            child: Pressable(
              onTap: () => launchUrl(Uri.parse(it.$3), mode: LaunchMode.externalApplication),
              child: Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(color: C.surface, shape: BoxShape.circle, border: Border.all(color: C.borderFocus)),
                child: Icon(it.$1, color: C.primary, size: 22),
              ),
            ),
          ),
        ),
    ]);
  }
}


/// Ҷои холии «дурахшон» то бор шудани акс.
class Shimmer extends StatefulWidget {
  /// [dark] — барои скелети экран (дар заминаи торик); бе он — барои аксҳо.
  final bool dark;
  final BorderRadius? radius;
  const Shimmer({super.key, this.dark = false, this.radius});

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        final t = _c.value * 3 - 1;
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(t - 1, -0.3),
              end: Alignment(t + 1, 0.3),
              colors: widget.dark
                  ? const [C.surface, C.surface2, C.surface]
                  : const [Color(0xFFE6DFD3), Color(0xFFF5F0E8), Color(0xFFE6DFD3)],
            ),
            borderRadius: widget.radius,
          ),
        );
      },
    );
  }
}
