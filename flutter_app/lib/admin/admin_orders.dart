import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'admin_widgets.dart';

SupabaseClient get _db => Supabase.instance.client;

/// Гузаришҳои иҷозатдодашуда — ҳамон қоидаи сервер (admin_set_order_status).
const nextStatuses = {
  'new': ['confirmed', 'cancelled'],
  'confirmed': ['processing', 'packed', 'shipped', 'cancelled'],
  'processing': ['packed', 'shipped', 'cancelled'],
  'packed': ['shipped', 'cancelled'],
  'shipped': ['delivered', 'returned', 'cancelled'],
  'delivered': ['returned'],
};

String statusName(String s) => statusLabels[s] ?? s;

class AdminOrders extends StatefulWidget {
  final String? initialStatus;
  const AdminOrders({super.key, this.initialStatus});

  @override
  State<AdminOrders> createState() => _AdminOrdersState();
}

class _AdminOrdersState extends State<AdminOrders> {
  static const _page = 50;
  final _rows = <Map<String, dynamic>>[];
  String? _status;
  String _q = '';
  bool _loading = true;
  bool _more = false;
  bool _loadingMore = false;
  String? _error;
  RealtimeChannel? _live;
  final _debounce = Debounce();

  @override
  void initState() {
    super.initState();
    _status = widget.initialStatus;
    _load();
    _live = adminLive('orders', 'orders', () => _load(silent: true));
  }

  @override
  void dispose() {
    adminUnlive(_live);
    _debounce.cancel();
    super.dispose();
  }

  PostgrestTransformBuilder<List<Map<String, dynamic>>> _query(int from) {
    var q = _db.from('orders').select();
    if (_status != null) q = q.eq('status', _status!);
    final s = _q.trim().replaceAll(RegExp(r'[,()%*]'), '');
    if (s.isNotEmpty) q = q.or('number.ilike.%$s%,phone.ilike.%$s%,city.ilike.%$s%');
    return q.order('created_at', ascending: false).range(from, from + _page - 1);
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      // ҳангоми навсозии зинда ҳамон миқдоре, ки аллакай кушода аст
      final n = silent ? (_rows.length < _page ? _page : _rows.length) : _page;
      var q = _db.from('orders').select();
      if (_status != null) q = q.eq('status', _status!);
      final s = _q.trim().replaceAll(RegExp(r'[,()%*]'), '');
      if (s.isNotEmpty) q = q.or('number.ilike.%$s%,phone.ilike.%$s%,city.ilike.%$s%');
      final rows = await q.order('created_at', ascending: false).range(0, n - 1);
      if (!mounted) return;
      setState(() {
        _rows
          ..clear()
          ..addAll(rows);
        _more = rows.length >= n;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (!silent || _rows.isEmpty) _error = adminError(e);
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final rows = await _query(_rows.length);
      if (!mounted) return;
      setState(() {
        _rows.addAll(rows);
        _more = rows.length >= _page;
      });
    } catch (e) {
      if (mounted) toast(context, adminError(e), error: true);
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Фармоишҳо')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
          child: TextField(
            onChanged: (v) {
              _q = v;
              _debounce(() => _load());
            },
            decoration: const InputDecoration(
                hintText: 'Ҷустуҷӯ: рақами фармоиш, телефон, шаҳр', prefixIcon: Icon(Icons.search_rounded)),
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
            for (final s in <String?>[null, 'new', 'confirmed', 'processing', 'packed', 'shipped', 'delivered', 'cancelled', 'returned'])
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ChoiceChip(
                  label: Text(s == null ? 'Ҳама' : statusName(s)),
                  selected: _status == s,
                  onSelected: (_) {
                    setState(() => _status = s);
                    _load();
                  },
                ),
              ),
          ]),
        ),
        Expanded(
          child: AdminLoad(
            loading: _loading,
            error: _error,
            onRetry: _load,
            child: _rows.isEmpty
                ? const EmptyState(Icons.receipt_long_outlined, 'Фармоиш нест', 'Бо ин филтр ҳоло фармоиш нест.')
                : RefreshIndicator(
                    color: C.primary,
                    onRefresh: () => _load(silent: true),
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 40),
                      itemCount: _rows.length + (_more ? 1 : 0),
                      itemBuilder: (_, i) {
                        if (i == _rows.length) {
                          return Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: GhostButton(_loadingMore ? 'Бор шуда истодааст…' : 'Боз нишон додан', _loadMore,
                                icon: Icons.expand_more_rounded),
                          );
                        }
                        return FadeIn(index: i, child: _OrderRow(_rows[i], onChanged: () => _load(silent: true)));
                      },
                    ),
                  ),
          ),
        ),
      ]),
    );
  }
}

class _OrderRow extends StatelessWidget {
  final Map<String, dynamic> o;
  final VoidCallback onChanged;
  const _OrderRow(this.o, {required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final status = '${o['status'] ?? 'new'}';
    final c = Map<String, dynamic>.from((o['customer'] as Map?) ?? {});
    final items = (o['items'] as List?) ?? [];
    final paid = o['payment_status'] == 'paid';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Pressable(
        scale: 0.98,
        onTap: () async {
          final changed = await Navigator.push<bool>(
              context, MaterialPageRoute(builder: (_) => AdminOrderDetails(id: asInt(o['id']))));
          if (changed == true) onChanged();
        },
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: status == 'new' ? C.accentSoft : C.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: status == 'new' ? C.borderFocus : C.border),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text('№ ${o['number']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              const SizedBox(width: 8),
              Pill(statusName(status), color: statusColor(status), filled: true),
              const Spacer(),
              Text(money(asInt(o['total'])), style: const TextStyle(color: C.primary, fontWeight: FontWeight.w800)),
            ]),
            const SizedBox(height: 6),
            Text('${c['name'] ?? ''} · ${o['phone'] ?? c['phone'] ?? ''}',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
            const SizedBox(height: 2),
            Row(children: [
              Expanded(
                child: Text('${o['city'] ?? ''} · ${items.length} мавқеъ · ${adminDate(o['created_at'])}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: C.sub)),
              ),
              if (paid) const Pill('пардохт шуд', color: C.success),
              // занги фаврӣ аз рӯйхат — бе кушодани фармоиш
              if ('${o['phone'] ?? ''}'.replaceAll(RegExp(r'\D'), '').length >= 9)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: InkResponse(
                    radius: 22,
                    onTap: () => launchUrl(Uri.parse('tel:+${'${o['phone']}'.replaceAll(RegExp(r'\D'), '')}')),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(color: C.surface2, borderRadius: BorderRadius.circular(17)),
                      child: const Icon(Icons.phone_rounded, size: 18, color: C.primary),
                    ),
                  ),
                ),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// Тафсилоти фармоиш: мизоҷ, маҳсулот, ҳолат, пардохт, таърих.
class AdminOrderDetails extends StatefulWidget {
  final int id;
  const AdminOrderDetails({super.key, required this.id});

  @override
  State<AdminOrderDetails> createState() => _AdminOrderDetailsState();
}

class _AdminOrderDetailsState extends State<AdminOrderDetails> {
  Map<String, dynamic>? _o;
  List<Map<String, dynamic>> _history = [];
  bool _busy = false;
  bool _changed = false;
  String? _error;
  final _amount = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final res = await Future.wait<dynamic>([
        _db.from('orders').select().eq('id', widget.id).single(),
        _db.from('order_status_history').select().eq('order_id', widget.id).order('created_at'),
      ]);
      if (!mounted) return;
      final o = Map<String, dynamic>.from(res[0] as Map);
      setState(() {
        _o = o;
        _history = List<Map<String, dynamic>>.from((res[1] as List).map((e) => Map<String, dynamic>.from(e as Map)));
        _error = null;
        final paid = asInt(o['amount_collected']);
        _amount.text = '${paid > 0 ? paid : asInt(o['total'])}';
      });
    } catch (e) {
      if (mounted) setState(() => _error = adminError(e));
    }
  }

  Future<void> _setStatus(String to) async {
    final destructive = to == 'cancelled' || to == 'returned';
    if (destructive &&
        !await confirmDialog(context, '${statusName(to)}?',
            'Агар маҳсулот аллакай аз анбор кам шуда бошад, ба анбор бармегардад; рамзи тахфиф озод мешавад.')) {
      return;
    }
    if (!mounted) return;
    setState(() => _busy = true);
    final ok = await adminRun(context,
        () => _db.rpc('admin_set_order_status', params: {'p_order': widget.id, 'p_status': to, 'p_note': ''}),
        ok: 'Ҳолат: ${statusName(to)}');
    if (ok) {
      _changed = true;
      await _load();
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _pay(int amount) async {
    setState(() => _busy = true);
    final ok = await adminRun(context,
        () => _db.rpc('admin_record_payment', params: {'p_order': widget.id, 'p_amount': amount}),
        ok: amount > 0 ? 'Пардохт сабт шуд · маҳсулот аз анбор кам шуд' : 'Пардохт бекор шуд · анбор баргашт');
    if (ok) {
      _changed = true;
      await _load();
    }
    if (mounted) setState(() => _busy = false);
  }

  String _digits(String phone) {
    var d = phone.replaceAll(RegExp(r'\D'), '');
    if (d.length == 9) d = '992$d';
    return d;
  }

  String _text(Map<String, dynamic> o) {
    final c = Map<String, dynamic>.from((o['customer'] as Map?) ?? {});
    final b = StringBuffer('Фармоиш № ${o['number']} · ${adminDate(o['created_at'])}\n');
    b.writeln('${c['name'] ?? ''}, ${o['phone'] ?? c['phone'] ?? ''}');
    b.writeln('${o['city'] ?? c['city'] ?? ''}, ${c['address'] ?? ''}');
    if ('${c['comment'] ?? ''}'.isNotEmpty) b.writeln('Шарҳ: ${c['comment']}');
    b.writeln();
    for (final it in (o['items'] as List?) ?? []) {
      final i = it as Map;
      b.writeln('• ${i['name']} — ${Catalog.colorName('${i['color']}')}, ${i['size']} × ${asInt(i['qty'])} = ${money(asInt(i['line_total']))}');
    }
    b.writeln();
    if (asInt(o['discount']) > 0) b.writeln('Тахфиф (${o['promo']}): −${money(asInt(o['discount']))}');
    b.writeln('Расонидан: ${money(asInt(o['delivery']))}');
    b.write('Ҳамагӣ: ${money(asInt(o['total']))}');
    return b.toString();
  }

  @override
  Widget build(BuildContext context) {
    final o = _o;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(o == null ? 'Фармоиш' : '№ ${o['number']}'),
          actions: [
            if (o != null)
              IconButton(
                tooltip: 'Нусха',
                icon: const Icon(Icons.copy_rounded, color: C.primary),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: _text(o)));
                  toast(context, 'Нусха гирифта шуд');
                },
              ),
          ],
        ),
        body: o == null
            ? AdminLoad(loading: _error == null, error: _error, onRetry: _load, child: const SizedBox())
            : _body(o),
      ),
    );
  }

  Widget _body(Map<String, dynamic> o) {
    final status = '${o['status'] ?? 'new'}';
    final c = Map<String, dynamic>.from((o['customer'] as Map?) ?? {});
    final phone = '${o['phone'] ?? c['phone'] ?? ''}';
    final digits = _digits(phone);
    final paid = o['payment_status'] == 'paid';
    final closed = status == 'cancelled' || status == 'returned';
    final next = nextStatuses[status] ?? const <String>[];
    return AbsorbPointer(
      absorbing: _busy,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 6, 16, 40), children: [
        Row(children: [
          Pill(statusName(status), color: statusColor(status), filled: true),
          const SizedBox(width: 8),
          Text(adminDate(o['created_at']), style: const TextStyle(color: C.sub, fontSize: 12)),
          const Spacer(),
          if (_busy) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: C.primary)),
        ]),
        const SizedBox(height: 14),
        // ------------------------------------------------ мизоҷ
        CardBox(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${c['name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 4),
            SelectableText(phone, style: const TextStyle(color: C.primary)),
            const SizedBox(height: 4),
            Text('${o['city'] ?? c['city'] ?? ''} · ${c['address'] ?? ''}', style: const TextStyle(color: C.sub)),
            if ('${c['comment'] ?? ''}'.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('Шарҳ: ${c['comment']}', style: const TextStyle(fontStyle: FontStyle.italic)),
            ],
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: GhostButton('Занг', digits.isEmpty ? null : () => launchUrl(Uri.parse('tel:+$digits')),
                    icon: Icons.phone_outlined),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: GhostButton(
                  'WhatsApp',
                  digits.isEmpty
                      ? null
                      : () => launchUrl(
                          Uri.parse('https://wa.me/$digits?text=${Uri.encodeComponent('Ассалому алейкум! Дар бораи фармоиши № ${o['number']} аз SHUMAN.')}'),
                          mode: LaunchMode.externalApplication),
                  icon: Icons.chat_outlined,
                ),
              ),
            ]),
          ]),
        ),
        const SizedBox(height: 12),
        // ------------------------------------------------ маҳсулот
        CardBox(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final it in (o['items'] as List?) ?? [])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${(it as Map)['name']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text('${Catalog.colorName('${it['color']}')} · ${it['size']} · ${asInt(it['qty'])} × ${money(asInt(it['unit_price']))}',
                          style: const TextStyle(color: C.sub, fontSize: 12)),
                    ]),
                  ),
                  Text(money(asInt(it['line_total']))),
                ]),
              ),
            const Divider(color: C.border, height: 20),
            _sum('Маҳсулот', asInt(o['subtotal'])),
            if (asInt(o['discount']) > 0) _sum('Тахфиф (${o['promo']})', -asInt(o['discount'])),
            _sum('Расонидан', asInt(o['delivery'])),
            const SizedBox(height: 4),
            _sum('Ҳамагӣ', asInt(o['total']), bold: true),
          ]),
        ),
        const SizedBox(height: 12),
        // ------------------------------------------------ ҳолат
        if (next.isNotEmpty)
          AdminSection('Ҳолатро иваз кардан', [
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final n in next)
                ActionChip(
                  avatar: Icon(n == 'cancelled' || n == 'returned' ? Icons.close_rounded : Icons.arrow_forward_rounded,
                      size: 16, color: statusColor(n)),
                  label: Text(statusName(n)),
                  onPressed: () => _setStatus(n),
                ),
            ]),
          ]),
        // ------------------------------------------------ пардохт
        if (!closed)
          AdminSection('Пардохт', sub: 'Маҳсулот ҳангоми фармоиш аз анбор захира мешавад; бекор ё баргардонидан — бармегардад.', [
            Text(paid ? '✅ Пардохт гирифта шуд: ${money(asInt(o['amount_collected']))} · ${adminDate(o['paid_at'])}' : 'Пардохт ҳоло гирифта нашудааст',
                style: TextStyle(color: paid ? C.success : C.sub)),
            Row(children: [
              Expanded(child: AdminField(_amount, 'Маблағ, смн', number: true, icon: Icons.payments_outlined)),
              const SizedBox(width: 8),
              SizedBox(
                height: 54,
                child: FilledButton(
                  onPressed: () {
                    final v = int.tryParse(_amount.text.trim()) ?? -1;
                    if (v <= 0) {
                      toast(context, 'Маблағро дуруст нависед', error: true);
                      return;
                    }
                    _pay(v);
                  },
                  child: const Text('Гирифта шуд'),
                ),
              ),
            ]),
            if (paid)
              TextButton.icon(
                onPressed: () async {
                  if (await confirmDialog(context, 'Пардохтро бекор кунем?', 'Маҳсулот ба анбор бармегардад.')) _pay(0);
                },
                icon: const Icon(Icons.undo_rounded, color: C.danger),
                label: const Text('Бекор кардани пардохт', style: TextStyle(color: C.danger)),
              ),
          ]),
        // ------------------------------------------------ таърих
        if (_history.isNotEmpty)
          AdminSection('Таърих', [
            for (final h in _history)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.circle, size: 8, color: statusColor('${h['to_status']}')),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                      '${statusName('${h['to_status']}')} · ${adminDate(h['created_at'])}${'${h['actor_email'] ?? ''}'.isEmpty ? '' : ' · ${h['actor_email']}'}',
                      style: const TextStyle(fontSize: 12, color: C.sub)),
                ),
              ]),
          ]),
      ]),
    );
  }

  Widget _sum(String label, int v, {bool bold = false}) {
    final st = TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w400, color: bold ? C.primary : C.text);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(children: [
        Expanded(child: Text(label, style: bold ? st : const TextStyle(color: C.sub))),
        Text(v < 0 ? '−${money(-v)}' : money(v), style: st),
      ]),
    );
  }
}
