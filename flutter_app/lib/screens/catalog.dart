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
  final _focus = FocusNode();
  String _sort = 'popular';
  late final Store _store;

  @override
  void initState() {
    super.initState();
    _store = context.read<Store>();
    _store.searchFocus.addListener(_focusSearch);
    _focus.addListener(() => setState(() {}));
  }

  void _focusSearch() {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  void _search(String q) {
    _q.text = q;
    _q.selection = TextSelection.collapsed(offset: q.length);
    _store.addRecentSearch(q);
    _focus.unfocus();
    setState(() {});
  }

  static const _sorts = {
    'popular': 'Маъмул',
    'new': 'Навтарин',
    'cheap': 'Арзонтар',
    'expensive': 'Гаронтар',
    'sale': 'Тахфифи калон',
  };

  @override
  void dispose() {
    _store.searchFocus.removeListener(_focusSearch);
    _focus.dispose();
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

  Widget _suggestions(Store s) {
    final q = _q.text.trim().toLowerCase();
    if (q.isNotEmpty) {
      final hits = s.products
          .where((p) => '${p.name} ${tr(p.name)} ${Catalog.categoryName(p.category)}'.toLowerCase().contains(q))
          .take(5)
          .toList();
      if (hits.isEmpty) return const SizedBox(width: double.infinity);
      return Padding(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
        child: CardBox(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(children: [
            for (final p in hits)
              InkWell(
                onTap: () {
                  s.addRecentSearch(_q.text);
                  _focus.unfocus();
                  Navigator.pushNamed(context, '/product', arguments: p.id);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  child: Row(children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(width: 40, height: 44, child: ProductImage(p.image())),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        _highlight(tr(p.name), q),
                        Text(Catalog.categoryName(p.category), style: TextStyle(fontSize: 11, color: C.sub)),
                      ]),
                    ),
                    Text(money(p.price), style: TextStyle(fontWeight: FontWeight.w700, color: C.primary)),
                    const SizedBox(width: 4),
                    Icon(Icons.north_west_rounded, size: 16, color: C.muted),
                  ]),
                ),
              ),
          ]),
        ),
      );
    }
    final popular = <String>{
      for (final c in s.shopCategories.take(4)) tr(c.name),
      if (s.products.any((p) => p.discount > 0)) tr('Тахфиф'),
      for (final c in s.products.expand((p) => p.colors).toSet().take(3)) Catalog.colorName(c),
    }.toList();
    Widget chip(String t, {IconData? icon}) => Padding(
          padding: const EdgeInsets.only(right: 8, bottom: 8),
          child: Pressable(
            onTap: () {
              if (t == tr('Тахфиф')) {
                _focus.unfocus();
                setState(() => s.catTag = 'sale');
              } else {
                _search(t);
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                  color: C.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: C.border)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (icon != null) ...[Icon(icon, size: 15, color: C.sub), const SizedBox(width: 6)],
                Text(t, style: const TextStyle(fontSize: 13)),
              ]),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (s.recentSearches.isNotEmpty) ...[
          Row(children: [
            Expanded(child: T('Охирин ҷустуҷӯҳо', style: TextStyle(fontSize: 12, color: C.sub, fontWeight: FontWeight.w600))),
            GestureDetector(
              onTap: s.clearRecentSearches,
              child: T('Тоза кардан', style: TextStyle(fontSize: 12, color: C.primary)),
            ),
          ]),
          const SizedBox(height: 8),
          Wrap(children: [for (final r in s.recentSearches) chip(r, icon: Icons.history_rounded)]),
          const SizedBox(height: 4),
        ],
        if (popular.isNotEmpty) ...[
          T('Маъмул', style: TextStyle(fontSize: 12, color: C.sub, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Wrap(children: [for (final p in popular) chip(p, icon: Icons.trending_up_rounded)]),
        ],
      ]),
    );
  }

  /// Қисми мувофиқи ном ғафс.
  Widget _highlight(String text, String q) {
    final i = text.toLowerCase().indexOf(q);
    final base = TextStyle(fontSize: 14, color: C.text);
    if (i < 0) return Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: base);
    return Text.rich(
      TextSpan(style: base, children: [
        TextSpan(text: text.substring(0, i)),
        TextSpan(
            text: text.substring(i, i + q.length),
            style: TextStyle(fontWeight: FontWeight.w800, color: C.primary)),
        TextSpan(text: text.substring(i + q.length)),
      ]),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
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
            focusNode: _focus,
            onChanged: (_) => setState(() {}),
            onSubmitted: (v) => _search(v.trim()),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: tr('Ҷустуҷӯи либос, ранг, категория…'),
              prefixIcon: Icon(Icons.search_rounded, color: C.sub),
              suffixIcon: _q.text.isEmpty
                  ? null
                  : IconButton(
                      icon: Icon(Icons.close_rounded, color: C.sub),
                      onPressed: () => setState(_q.clear),
                    ),
            ),
          ),
        ),
      ),
      // подсказкаҳо: ҳангоми навиштан — маҳсулоти мувофиқ; майдони холӣ — охирин ва маъмул
      SliverToBoxAdapter(
        child: AnimatedSize(
          duration: normal,
          curve: ease,
          alignment: Alignment.topCenter,
          child: _focus.hasFocus ? _suggestions(s) : const SizedBox(width: double.infinity),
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
                  style: TextStyle(color: C.sub, fontSize: 13)),
            ),
            if (s.catTag.isNotEmpty)
              IconButton(
                tooltip: tr('Тоза кардан'),
                icon: Icon(Icons.close_rounded, size: 18, color: C.sub),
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
                  Icon(Icons.tune_rounded, size: 18, color: C.text),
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
