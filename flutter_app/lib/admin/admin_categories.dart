import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'admin_widgets.dart';

SupabaseClient get _db => Supabase.instance.client;

/// Категорияҳо: хомӯш кардан (мас., футболка нест — мизоҷон онро намебинанд), ном бо се забон, тартиб.
class AdminCategories extends StatefulWidget {
  const AdminCategories({super.key});

  @override
  State<AdminCategories> createState() => _AdminCategoriesState();
}

class _AdminCategoriesState extends State<AdminCategories> {
  List<Map<String, dynamic>> _rows = [];
  Map<String, int> _count = {};
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await Future.wait<List<Map<String, dynamic>>>([
        _db.from('categories').select().order('sort'),
        _db.from('products').select('category,active'),
      ]);
      final count = <String, int>{};
      for (final p in res[1]) {
        if (p['active'] == false) continue;
        count['${p['category']}'] = (count['${p['category']}'] ?? 0) + 1;
      }
      if (!mounted) return;
      setState(() {
        _rows = res[0];
        _count = count;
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

  void _changed() {
    _load();
    unawaited(context.read<Store>().sync()); // витрина дар ҳамин телефон ҳам фавран
  }

  Future<void> _toggle(Map<String, dynamic> c, bool v) async {
    final ok = await adminRun(context, () => _db.from('categories').update({'active': v}).eq('id', '${c['id']}'),
        ok: v ? '«${c['name']}» ба мизоҷон нишон дода мешавад' : '«${c['name']}» пинҳон шуд');
    if (ok && mounted) _changed();
  }

  Future<void> _move(int i, int d) async {
    final j = i + d;
    if (j < 0 || j >= _rows.length) return;
    final list = [..._rows];
    final x = list.removeAt(i);
    list.insert(j, x);
    final ok = await adminRun(context, () async {
      for (var k = 0; k < list.length; k++) {
        final want = (k + 1) * 10;
        if (asInt(list[k]['sort']) != want) await _db.from('categories').update({'sort': want}).eq('id', '${list[k]['id']}');
      }
    });
    if (ok && mounted) _changed();
  }

  Future<void> _rename(Map<String, dynamic> c) async {
    final tg = TextEditingController(text: '${c['name'] ?? ''}');
    final ru = TextEditingController(text: '${c['name_ru'] ?? ''}');
    final en = TextEditingController(text: '${c['name_en'] ?? ''}');
    final save = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Номи категория'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          AdminField(tg, 'Тоҷикӣ'),
          const SizedBox(height: 10),
          AdminField(ru, 'Русский'),
          const SizedBox(height: 10),
          AdminField(en, 'English'),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Бекор')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Нигоҳ доштан')),
        ],
      ),
    );
    final vals = {'name': tg.text.trim(), 'name_ru': ru.text.trim(), 'name_en': en.text.trim()};
    tg.dispose();
    ru.dispose();
    en.dispose();
    if (save != true || !mounted) return;
    if ((vals['name'] ?? '').length < 2) {
      toast(context, 'Номи тоҷикиро нависед', error: true);
      return;
    }
    final ok = await adminRun(context, () => _db.from('categories').update(vals).eq('id', '${c['id']}'), ok: 'Нигоҳ дошта шуд ✓');
    if (ok && mounted) _changed();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Категорияҳо')),
      body: AdminLoad(
        loading: _loading,
        error: _error,
        onRetry: _load,
        child: RefreshIndicator(
          color: C.primary,
          onRefresh: _load,
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
            const Text(
              'Хомӯш — категория ва ҳамаи маҳсулоти он аз мизоҷон пинҳон мешавад (масалан, вақте футболка нест). '
              'Категорияе, ки маҳсулот надорад, худаш пинҳон аст.',
              style: TextStyle(color: C.sub, fontSize: 12, height: 1.4),
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < _rows.length; i++) FadeIn(index: i, child: _row(_rows[i], i)),
          ]),
        ),
      ),
    );
  }

  Widget _row(Map<String, dynamic> c, int i) {
    final on = c['active'] != false;
    final n = _count['${c['id']}'] ?? 0;
    final visible = on && n > 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: CardBox(
        padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
        child: Row(children: [
          Column(mainAxisSize: MainAxisSize.min, children: [
            InkWell(
              onTap: i == 0 ? null : () => _move(i, -1),
              child: Icon(Icons.keyboard_arrow_up_rounded, color: i == 0 ? C.border : C.sub),
            ),
            InkWell(
              onTap: i == _rows.length - 1 ? null : () => _move(i, 1),
              child: Icon(Icons.keyboard_arrow_down_rounded, color: i == _rows.length - 1 ? C.border : C.sub),
            ),
          ]),
          const SizedBox(width: 8),
          Expanded(
            child: InkWell(
              onTap: () => _rename(c),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Flexible(
                      child: Text('${c['name']}',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: on ? C.text : C.muted)),
                    ),
                    const SizedBox(width: 6),
                    const Icon(Icons.edit_outlined, size: 14, color: C.muted),
                  ]),
                  const SizedBox(height: 4),
                  Row(children: [
                    Pill(visible ? 'дар мағоза' : (on ? 'маҳсулот нест' : 'пинҳон'),
                        color: visible ? C.success : C.muted, filled: visible),
                    const SizedBox(width: 8),
                    Text('$n маҳсулот', style: const TextStyle(color: C.sub, fontSize: 12)),
                  ]),
                ]),
              ),
            ),
          ),
          Switch(value: on, onChanged: (v) => _toggle(c, v)),
        ]),
      ),
    );
  }
}
