import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../i18n.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

class CatalogTab extends StatefulWidget {
  const CatalogTab({super.key});

  @override
  State<CatalogTab> createState() => _CatalogTabState();
}

class _CatalogTabState extends State<CatalogTab> {
  final _q = TextEditingController();
  String _sort = 'popular';

  static const _sorts = {
    'popular': 'Маъмул',
    'new': 'Навтарин',
    'cheap': 'Арзонтар',
    'expensive': 'Гаронтар',
    'sale': 'Тахфифи калон',
  };

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  List<Product> _filter(Store s) {
    final q = _q.text.trim().toLowerCase();
    var list = s.products.where((p) {
      if (s.catCategory != 'all' && p.category != s.catCategory) return false;
      if (s.catTag == 'sale' && p.discount == 0) return false;
      if (s.catTag.isNotEmpty && s.catTag != 'sale' && !p.tags.contains(s.catTag)) return false;
      if (q.isEmpty) return true;
      final hay = [
        p.name,
        tr(p.name),
        Catalog.categoryName(p.category),
        ...p.colors.map(Catalog.colorName),
      ].join(' ').toLowerCase();
      return q.split(RegExp(r'\s+')).every(hay.contains);
    }).toList();
    switch (_sort) {
      case 'new':
        list.sort((a, b) => (b.tags.contains('new') ? 1 : 0).compareTo(a.tags.contains('new') ? 1 : 0));
      case 'cheap':
        list.sort((a, b) => a.price.compareTo(b.price));
      case 'expensive':
        list.sort((a, b) => b.price.compareTo(a.price));
      case 'sale':
        list.sort((a, b) => b.discount.compareTo(a.discount));
    }
    // тамомшудаҳо ҳамеша дар охир
    return [...list.where((p) => !s.soldOut(p.id)), ...list.where((p) => s.soldOut(p.id))];
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Store>();
    if (s.catCategory != 'all' && !s.shopCategories.any((c) => c.id == s.catCategory)) s.catCategory = 'all';
    final items = _filter(s);
    return RefreshIndicator(
      color: C.primary,
      backgroundColor: C.surface,
      onRefresh: s.sync,
      child: CustomScrollView(slivers: [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
          child: T('Каталог', style: serifStyle(32)),
        ),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
          child: TextField(
            controller: _q,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: tr('Ҷустуҷӯи либос, ранг, категория…'),
              prefixIcon: const Icon(Icons.search_rounded, color: C.sub),
              suffixIcon: _q.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close_rounded, color: C.sub),
                      onPressed: () => setState(_q.clear),
                    ),
            ),
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: SizedBox(
          height: 56,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
            scrollDirection: Axis.horizontal,
            children: [
              for (final c in [Catalog.categories.first, ...s.shopCategories])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _Chip(tr(c.name), s.catCategory == c.id && s.catTag.isEmpty, () {
                    s.catCategory = c.id;
                    s.catTag = '';
                    setState(() {});
                  }),
                ),
            ],
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 10, 10),
          child: Row(children: [
            Expanded(
              child: Text(
                  '${items.length} ${tr('маҳсулот')}${s.catTag.isEmpty ? '' : ' · ${tr(const {'new': 'Навигариҳо', 'hit': 'Хитҳо', 'sale': 'Тахфифҳо'}[s.catTag] ?? '')}'}',
                  style: const TextStyle(color: C.sub, fontSize: 13)),
            ),
            if (s.catTag.isNotEmpty)
              IconButton(
                tooltip: tr('Тоза кардан'),
                icon: const Icon(Icons.close_rounded, size: 18, color: C.sub),
                onPressed: () => setState(() => s.catTag = ''),
              ),
            PopupMenuButton<String>(
              color: C.surface2,
              initialValue: _sort,
              onSelected: (v) => setState(() => _sort = v),
              itemBuilder: (_) => [
                for (final e in _sorts.entries) PopupMenuItem(value: e.key, child: Text(tr(e.value))),
              ],
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(10)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.tune_rounded, size: 18, color: C.text),
                  const SizedBox(width: 6),
                  Text(tr(_sorts[_sort]!), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                ]),
              ),
            ),
          ]),
        ),
      ),
      if (s.products.isEmpty && !s.synced && !s.syncFailed)
        const ProductSkeletonGrid(count: 6)
      else if (s.products.isEmpty && s.syncFailed)
        SliverToBoxAdapter(
          child: Padding(padding: const EdgeInsets.fromLTRB(18, 10, 18, 0), child: OfflineCard(onRetry: s.sync)),
        )
      else if (items.isEmpty)
        SliverToBoxAdapter(
          child: _q.text.isEmpty && s.catTag.isEmpty && s.catCategory == 'all'
              ? EmptyState(Icons.checkroom, 'Коллексияи нав ба зудӣ', 'Ҳоло маҳсулот омода мешавад.')
              : EmptyState(Icons.search_off_rounded, 'Ҳеҷ чиз ёфт нашуд', 'Калимаи дигар ё категорияи дигарро санҷед.',
                  action: 'Тоза кардан', onAction: () {
                  _q.clear();
                  s.catTag = '';
                  s.catCategory = 'all';
                  setState(() {});
                }),
        )
      else
        ProductGrid(items),
      const SliverToBoxAdapter(child: SizedBox(height: 120)),
    ]),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final bool on;
  final VoidCallback onTap;
  const _Chip(this.label, this.on, this.onTap);

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: normal,
          curve: ease,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? C.primary : C.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: on ? C.primary : C.border),
          ),
          child: Text(label,
              style: TextStyle(color: on ? C.onPrimary : C.text, fontWeight: FontWeight.w600, fontSize: 13)),
        ),
      );
}
