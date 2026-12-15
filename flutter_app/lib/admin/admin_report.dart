import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'admin_home.dart';
import 'admin_widgets.dart';

SupabaseClient get _db => Supabase.instance.client;

const _months = [
  'Январ', 'Феврал', 'Март', 'Апрел', 'Май', 'Июн', 'Июл', 'Август', 'Сентябр', 'Октябр', 'Ноябр', 'Декабр'
];

/// Ҳисоботи моҳона: фурӯш, пул, фармоишҳо, муқоиса бо моҳи гузашта, беҳтарин маҳсулот ва категорияҳо.
class AdminReport extends StatefulWidget {
  const AdminReport({super.key});

  @override
  State<AdminReport> createState() => _AdminReportState();
}

class _AdminReportState extends State<AdminReport> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  Map<String, dynamic> _cur = {}, _prev = {};
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  DateTime _shift(DateTime m, int d) => DateTime(m.year, m.month + d);

  Future<Map<String, dynamic>> _stats(DateTime from) async {
    final r = await _db.rpc('admin_stats', params: {
      'p_from': from.toUtc().toIso8601String(),
      'p_to': _shift(from, 1).toUtc().toIso8601String(),
    });
    return Map<String, dynamic>.from((r as Map?) ?? {});
  }

  Future<void> _load() async {
    setState(() {
      _loading = _cur.isEmpty;
      _error = null;
    });
    try {
      final res = await Future.wait([_stats(_month), _stats(_shift(_month, -1))]);
      if (!mounted) return;
      setState(() {
        _cur = res[0];
        _prev = res[1];
        _loading = false;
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

  void _go(int d) {
    final next = _shift(_month, d);
    if (next.isAfter(DateTime.now())) return;
    setState(() => _month = next);
    _load();
  }

  String get _title => '${_months[_month.month - 1]} ${_month.year}';

  int _cancelled(Map s) {
    final by = Map<String, dynamic>.from((s['by_status'] as Map?) ?? {});
    return asInt(by['cancelled']) + asInt(by['returned']);
  }

  /// Тағйир нисбат ба моҳи гузашта: «+12%» / «−5%» / «—».
  (String, Color) _delta(num now, num before) {
    if (before <= 0) return (now > 0 ? 'нав' : '—', C.sub);
    final p = ((now - before) * 100 / before).round();
    if (p == 0) return ('0%', C.sub);
    return (p > 0 ? '+$p%' : '−${p.abs()}%', p > 0 ? C.success : C.danger);
  }

  String _text() {
    final b = StringBuffer('SHUMAN — ҳисобот: $_title\n\n');
    b.writeln('Фармоишҳо: ${asInt(_cur['orders_total'])}');
    b.writeln('Фурӯш: ${money(asInt(_cur['placed_value']))}');
    b.writeln('Расонида шуд: ${money(asInt(_cur['delivered_value']))}');
    b.writeln('Пули гирифташуда: ${money(asInt(_cur['collected']))}');
    b.writeln('Миёнаи фармоиш: ${money(asInt(_cur['avg_order']))}');
    b.writeln('Бекор/баргардонида: ${_cancelled(_cur)}');
    b.writeln('Мизоҷони нав: ${asInt(_cur['customers_new'])}');
    final top = (_cur['top_products'] as List?) ?? [];
    if (top.isNotEmpty) {
      b.writeln('\nБеҳтарин маҳсулот:');
      for (final t in top.take(5)) {
        b.writeln('• ${(t as Map)['name']} — ${asInt(t['qty'])} дона, ${money(asInt(t['value']))}');
      }
    }
    return b.toString();
  }

  @override
  Widget build(BuildContext context) {
    final isCurrent = _shift(_month, 1).isAfter(DateTime.now());
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ҳисоботи моҳона'),
        actions: [
          IconButton(
            tooltip: 'Нусха (барои WhatsApp/Telegram)',
            icon: Icon(Icons.copy_all_rounded, color: C.primary),
            onPressed: _cur.isEmpty
                ? null
                : () async {
                    await Clipboard.setData(ClipboardData(text: _text()));
                    if (context.mounted) toast(context, 'Ҳисобот нусха шуд — дар WhatsApp/Telegram гузоред');
                  },
          ),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: Row(children: [
            IconButton(onPressed: () => _go(-1), icon: Icon(Icons.chevron_left_rounded, color: C.text)),
            Expanded(
              child: AnimatedSwitcher(
                duration: normal,
                child: Text(_title,
                    key: ValueKey(_title),
                    textAlign: TextAlign.center,
                    style: serifStyle(26)),
              ),
            ),
            IconButton(
              onPressed: isCurrent ? null : () => _go(1),
              icon: Icon(Icons.chevron_right_rounded, color: isCurrent ? C.muted : C.text),
            ),
          ]),
        ),
        Expanded(
          child: AdminLoad(
            loading: _loading,
            error: _error,
            onRetry: _load,
            child: RefreshIndicator(
              color: C.primary,
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 40), children: [
                if (isCurrent)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text('Моҳ ҳанӯз тамом нашудааст — рақамҳо то имрӯз.',
                        style: TextStyle(fontSize: 12, color: C.sub)),
                  ),
                Row(children: [
                  _kpi('Фурӯш', money(asInt(_cur['placed_value'])), _delta(asInt(_cur['placed_value']), asInt(_prev['placed_value']))),
                  const SizedBox(width: 10),
                  _kpi('Пули гирифташуда', money(asInt(_cur['collected'])), _delta(asInt(_cur['collected']), asInt(_prev['collected']))),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  _kpi('Фармоишҳо', '${asInt(_cur['orders_total'])}', _delta(asInt(_cur['orders_total']), asInt(_prev['orders_total']))),
                  const SizedBox(width: 10),
                  _kpi('Миёнаи фармоиш', money(asInt(_cur['avg_order'])), _delta(asInt(_cur['avg_order']), asInt(_prev['avg_order']))),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  _kpi('Мизоҷони нав', '${asInt(_cur['customers_new'])}', _delta(asInt(_cur['customers_new']), asInt(_prev['customers_new']))),
                  const SizedBox(width: 10),
                  _kpi('Бекор / баргашт', '${_cancelled(_cur)}', _delta(_cancelled(_cur), _cancelled(_prev)), invert: true),
                ]),
                const SizedBox(height: 16),
                SalesChart(List<Map<String, dynamic>>.from(
                    ((_cur['daily'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)))),
                const SizedBox(height: 12),
                _top('Беҳтарин маҳсулот', (_cur['top_products'] as List?) ?? [], (t) => '${t['name']}',
                    (t) => '${asInt(t['qty'])} дона · ${money(asInt(t['value']))}'),
                const SizedBox(height: 12),
                _top('Категорияҳо', (_cur['top_categories'] as List?) ?? [],
                    (t) => Catalog.categoryName('${t['category']}'), (t) => '${asInt(t['qty'])} дона'),
                const SizedBox(height: 16),
                PrimaryButton('Нусха кардани ҳисобот', _cur.isEmpty
                    ? null
                    : () async {
                        await Clipboard.setData(ClipboardData(text: _text()));
                        if (context.mounted) toast(context, 'Ҳисобот нусха шуд — дар WhatsApp/Telegram гузоред');
                      }, icon: Icons.copy_all_rounded),
              ]),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _kpi(String label, String value, (String, Color) delta, {bool invert = false}) {
    // барои «бекор» афзоиш бад аст — рангҳо иваз мешаванд
    var color = delta.$2;
    if (invert && color != C.sub) color = color == C.success ? C.danger : C.success;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: C.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: C.primary)),
          ),
          const SizedBox(height: 2),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: C.sub)),
          const SizedBox(height: 6),
          Row(children: [
            Text(delta.$1, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: color)),
            const SizedBox(width: 4),
            Expanded(
              child: Text('аз моҳи гузашта',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: C.muted)),
            ),
          ]),
        ]),
      ),
    );
  }

  Widget _top(String title, List rows, String Function(Map) name, String Function(Map) value) {
    if (rows.isEmpty) return const SizedBox.shrink();
    final maxQ = rows.map((r) => asInt((r as Map)['qty'])).fold<int>(1, (a, b) => b > a ? b : a);
    return CardBox(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        for (final r in rows.take(8))
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(name(r as Map), maxLines: 1, overflow: TextOverflow.ellipsis)),
                Text(value(r), style: TextStyle(color: C.sub, fontSize: 12)),
              ]),
              const SizedBox(height: 5),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: asInt(r['qty']) / maxQ),
                  duration: const Duration(milliseconds: 600),
                  curve: ease,
                  builder: (_, v, __) => LinearProgressIndicator(
                    value: v,
                    minHeight: 5,
                    backgroundColor: C.surface2,
                    color: C.primary,
                  ),
                ),
              ),
            ]),
          ),
      ]),
    );
  }
}
