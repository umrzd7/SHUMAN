import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'admin_widgets.dart';

SupabaseClient get _db => Supabase.instance.client;

/// Анбор: миқдори ҳар ранг ва андоза барои ҳамаи маҳсулот. Нигоҳ доштан — алоҳида барои ҳар маҳсулот.
class AdminStock extends StatefulWidget {
  const AdminStock({super.key});

  @override
  State<AdminStock> createState() => _AdminStockState();
}

class _AdminStockState extends State<AdminStock> {
  List<Map<String, dynamic>> _products = [];
  final Map<String, Map<String, TextEditingController>> _ctrls = {};
  final Set<String> _dirty = {};
  final Set<String> _saving = {};
  bool _loading = true;
  String? _error;
  bool _onlyLow = false;
  String _q = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final m in _ctrls.values) {
      for (final c in m.values) {
        c.dispose();
      }
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final res = await Future.wait<dynamic>([
        _db.from('products').select('id,name,colors,sizes,active,sort').order('sort').order('name'),
        _db.from('product_variants').select('product_id,color,size,stock').limit(10000),
      ]);
      final stock = <String, Map<String, int>>{};
      for (final v in res[1] as List) {
        final m = v as Map;
        stock.putIfAbsent('${m['product_id']}', () => {})['${m['color']}|${m['size']}'] = asInt(m['stock']);
      }
      if (!mounted) return;
      for (final m in _ctrls.values) {
        for (final c in m.values) {
          c.dispose();
        }
      }
      _ctrls.clear();
      _dirty.clear();
      final products = List<Map<String, dynamic>>.from((res[0] as List).map((e) => Map<String, dynamic>.from(e as Map)));
      for (final p in products) {
        final id = '${p['id']}';
        final m = <String, TextEditingController>{};
        for (final c in toList(p['colors'])) {
          for (final z in toList(p['sizes'])) {
            m['$c|$z'] = TextEditingController(text: '${stock[id]?['$c|$z'] ?? 0}');
          }
        }
        _ctrls[id] = m;
      }
      setState(() {
        _products = products;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = adminError(e);
        });
      }
    }
  }

  int _n(TextEditingController c) => int.tryParse(c.text.trim()) ?? 0;

  Future<void> _save(Map<String, dynamic> p) async {
    final id = '${p['id']}';
    setState(() => _saving.add(id));
    final items = [
      for (final e in (_ctrls[id] ?? {}).entries)
        {'color': e.key.split('|').first, 'size': e.key.split('|').skip(1).join('|'), 'stock': _n(e.value).clamp(0, 100000)},
    ];
    final ok = await adminRun(context, () => _db.rpc('admin_save_variants', params: {'p_product': id, 'p_items': items}),
        ok: 'Анбор нигоҳ дошта шуд · ${p['name']}');
    if (!mounted) return;
    setState(() {
      _saving.remove(id);
      if (ok) _dirty.remove(id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final list = _products.where((p) {
      if (q.isNotEmpty && !'${p['name']}'.toLowerCase().contains(q)) return false;
      if (_onlyLow) return (_ctrls['${p['id']}'] ?? {}).values.any((c) => _n(c) <= 3);
      return true;
    }).toList();
    return PopScope(
      canPop: _dirty.isEmpty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await confirmDialog(context, 'Тағйирот нигоҳ дошта нашудааст', 'Бе нигоҳ доштан баромадан?', yes: 'Баромадан') &&
            context.mounted) {
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Анбор')),
        body: AdminLoad(
          loading: _loading,
          error: _error,
          onRetry: _load,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: TextField(
                onChanged: (v) => setState(() => _q = v),
                decoration: const InputDecoration(hintText: 'Ҷустуҷӯи маҳсулот', prefixIcon: Icon(Icons.search_rounded)),
              ),
            ),
            SwitchListTile(
              dense: true,
              value: _onlyLow,
              activeThumbColor: C.primary,
              title: const Text('Танҳо кам монда (0–3 дона)'),
              onChanged: (v) => setState(() => _onlyLow = v),
            ),
            Expanded(
              child: RefreshIndicator(
                color: C.primary,
                onRefresh: _load,
                child: list.isEmpty
                    ? ListView(children: const [
                        SizedBox(height: 60),
                        EmptyState(Icons.inventory_2_outlined, 'Ҳамааш хуб аст', 'Маҳсулоте, ки кам монда бошад, нест.'),
                      ])
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
                        itemCount: list.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) => _card(list[i]),
                      ),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _card(Map<String, dynamic> p) {
    final id = '${p['id']}';
    final ctrls = _ctrls[id] ?? {};
    final total = ctrls.values.fold<int>(0, (a, c) => a + _n(c));
    final colors = toList(p['colors']);
    final sizes = toList(p['sizes']);
    return CardBox(
      padding: const EdgeInsets.all(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text('${p['name']}', style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
          if (p['active'] == false) const Padding(padding: EdgeInsets.only(right: 6), child: Pill('пинҳон', color: C.muted)),
          Text('$total дона', style: TextStyle(color: total == 0 ? C.danger : C.sub, fontSize: 12)),
        ]),
        const SizedBox(height: 8),
        if (ctrls.isEmpty) const Text('Ранг ё андоза нест — маҳсулотро таҳрир кунед.', style: TextStyle(color: C.sub, fontSize: 12)),
        for (final c in colors)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Tooltip(
                  message: Catalog.colorName(c),
                  child: CircleAvatar(backgroundColor: hexColor(Catalog.colors[c]?.hex ?? '#888888'), radius: 8),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final z in sizes)
                    if (ctrls['$c|$z'] != null) SizedBox(width: 66, child: _cell(id, z, ctrls['$c|$z']!)),
                ]),
              ),
            ]),
          ),
        AnimatedSize(
          duration: normal,
          curve: ease,
          child: _dirty.contains(id)
              ? Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: PrimaryButton('Нигоҳ доштан', () => _save(p), busy: _saving.contains(id), height: 44, icon: Icons.check_rounded),
                )
              : const SizedBox(width: double.infinity),
        ),
      ]),
    );
  }

  Widget _cell(String id, String size, TextEditingController c) {
    final n = _n(c);
    return TextField(
      controller: c,
      keyboardType: TextInputType.number,
      textAlign: TextAlign.center,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
      onChanged: (_) => setState(() => _dirty.add(id)),
      decoration: InputDecoration(
        labelText: size,
        isDense: true,
        fillColor: n == 0 ? C.dangerSoft : (n <= 3 ? C.accentSoft : C.surface),
      ),
    );
  }
}
