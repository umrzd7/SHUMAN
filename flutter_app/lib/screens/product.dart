import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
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

    final related = s.products.where((x) => x.category == p.category && x.id != p.id).take(4).toList();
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
          title: Text(Catalog.categoryName(p.category), style: const TextStyle(fontSize: 14, color: C.sub)),
          actions: [Padding(padding: const EdgeInsets.only(right: 12), child: FavButton(p.id, size: 40))],
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                height: (w * 0.95).clamp(300, 460).toDouble(),
                child: Hero(
                  tag: 'img-${p.id}',
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 320),
                    child: ProductImage(p.image(_color), key: ValueKey(_color)),
                  ),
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
                    style: const TextStyle(fontSize: 11, letterSpacing: 1.6, color: C.primary, fontWeight: FontWeight.w600)),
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
              Text(Catalog.colorName(_color), style: const TextStyle(color: C.sub, fontSize: 13)),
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
                icon: const Icon(Icons.straighten_rounded, size: 16, color: C.primary),
                label: T('Ҷадвали андозаҳо', style: const TextStyle(color: C.primary, fontSize: 13)),
              ),
            ]),
            const SizedBox(height: 4),
            Wrap(spacing: 8, runSpacing: 8, children: [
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
                      height: 46,
                      constraints: const BoxConstraints(minWidth: 54),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: z == _size ? C.primary : C.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: z == _size ? C.primary : C.border, width: 1.2),
                      ),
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
            ]),
            AnimatedSize(
              duration: normal,
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: _sizeHint
                    ? T('Аввал андозаро интихоб кунед', style: const TextStyle(color: C.danger, fontSize: 12))
                    : _stockHint(stock, p),
              ),
            ),
            if (p.desc.isNotEmpty) ...[
              const SizedBox(height: 18),
              T('Тавсиф', style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(tr(p.desc), style: const TextStyle(color: C.sub, fontSize: 14, height: 1.5)),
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
            GhostButton('Ҳозир харидан', () => _add(context, p, buy: true), icon: Icons.bolt_rounded),
            if (s.setting('whatsapp').isNotEmpty) ...[
              const SizedBox(height: 10),
              GhostButton('Пурсидан дар WhatsApp', () {
                final msg =
                    '${tr('Салом!')} ${tr(p.name)} (${Catalog.colorName(_color)}${_size == null ? '' : ', $_size'}) — ${money(p.price)}';
                launchUrl(Uri.parse('https://wa.me/${s.setting('whatsapp')}?text=${Uri.encodeComponent(msg)}'),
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
          decoration: const BoxDecoration(
            color: C.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            boxShadow: [BoxShadow(color: C.shadow, blurRadius: 20, offset: Offset(0, -4))],
          ),
          child: Row(children: [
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
                child: PrimaryButton(
                  _added ? 'Илова шуд' : 'Ба сабад',
                  () => _add(context, p),
                  key: ValueKey(_added),
                  icon: _added ? Icons.check_rounded : Icons.shopping_bag_outlined,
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
      return T('Ин ранг ҳоло тамом шуд', style: const TextStyle(color: C.danger, fontSize: 12));
    }
    if (_size == null) return T('Хатзада — тамом шуд', style: const TextStyle(color: C.sub, fontSize: 12));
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
      setState(() => _sizeHint = true);
      toast(context, 'Аввал андозаро интихоб кунед', error: true);
      return;
    }
    final added = s.addToCart(p.id, _color, _size!, _qty);
    if (added == 0 && !buy) {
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
    await Future.delayed(const Duration(milliseconds: 1400));
    if (mounted) setState(() => _added = false);
  }

  void _sizeGuide(BuildContext context, Product p) {
    final rows = p.isPants ? Catalog.sizePants : Catalog.sizeTops;
    final head = p.isPants ? ['Андоза', 'Камар (см)'] : ['Андоза', 'Сина (см)', 'RU'];
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          T('Ҷадвали андозаҳо', style: serifStyle(26)),
          const SizedBox(height: 12),
          Table(children: [
            TableRow(
              decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(8)),
              children: [for (final h in head) Padding(padding: const EdgeInsets.all(10), child: T(h, style: const TextStyle(fontWeight: FontWeight.w700)))],
            ),
            for (final r in rows)
              TableRow(children: [for (final c in r) Padding(padding: const EdgeInsets.all(10), child: Text(c))]),
          ]),
        ]),
      ),
    );
  }
}
