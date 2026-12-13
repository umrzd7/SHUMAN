import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme.dart';
import '../widgets.dart';
import 'admin_widgets.dart';

SupabaseClient get _db => Supabase.instance.client;

/// Хатогиҳое, ки барнома дар телефонҳои мизоҷон худаш фиристодааст.
class AdminErrors extends StatefulWidget {
  const AdminErrors({super.key});

  @override
  State<AdminErrors> createState() => _AdminErrorsState();
}

class _AdminErrorsState extends State<AdminErrors> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await _db.from('client_errors').select().order('created_at', ascending: false).limit(200);
      if (!mounted) return;
      setState(() {
        _rows = rows;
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

  Future<void> _clear() async {
    if (!await confirmDialog(context, 'Ҳамаи хатогиҳо тоза шаванд?', 'Ин танҳо журналро тоза мекунад.')) return;
    if (!mounted) return;
    final ok = await adminRun(context, () => _db.from('client_errors').delete().gt('id', 0), ok: 'Тоза шуд');
    if (ok) _load();
  }

  @override
  Widget build(BuildContext context) {
    // хатогиҳои якхеларо якҷоя мекунем
    final groups = <String, List<Map<String, dynamic>>>{};
    for (final r in _rows) {
      final key = '${r['place']}|${'${r['message']}'.split('\n').first}';
      groups.putIfAbsent(key, () => []).add(r);
    }
    final list = groups.values.toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Хатогиҳои барнома'),
        actions: [
          if (_rows.isNotEmpty)
            IconButton(onPressed: _clear, tooltip: 'Тоза кардан', icon: const Icon(Icons.delete_sweep_outlined, color: C.danger)),
        ],
      ),
      body: AdminLoad(
        loading: _loading,
        error: _error,
        onRetry: _load,
        child: RefreshIndicator(
          color: C.primary,
          onRefresh: _load,
          child: list.isEmpty
              ? ListView(children: const [
                  SizedBox(height: 60),
                  EmptyState(Icons.verified_outlined, 'Хатогӣ нест', 'Барнома дар телефонҳои мизоҷон бе хатогӣ кор мекунад.'),
                ])
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final g = list[i];
                    final r = g.first;
                    return CardBox(
                      padding: const EdgeInsets.all(12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(child: Text('${r['place']}', style: const TextStyle(fontWeight: FontWeight.w800))),
                          if (g.length > 1) Pill('×${g.length}', color: C.danger, filled: true),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: '${r['place']} · ${r['platform']} ${r['version']}\n${r['message']}'));
                              toast(context, 'Нусха гирифта шуд');
                            },
                            icon: const Icon(Icons.copy_rounded, size: 18, color: C.sub),
                          ),
                        ]),
                        Text('${r['platform']} · v${r['version']} · ${adminDate(r['created_at'])}',
                            style: const TextStyle(color: C.sub, fontSize: 11)),
                        const SizedBox(height: 6),
                        Text('${r['message']}', maxLines: 8, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, fontFamily: 'monospace', color: C.text)),
                      ]),
                    );
                  },
                ),
        ),
      ),
    );
  }
}
