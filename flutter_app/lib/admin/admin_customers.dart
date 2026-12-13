import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'admin_widgets.dart';

SupabaseClient get _db => Supabase.instance.client;

/// Мизоҷон: кӣ сабт шуд, чанд фармоиш дод, барои чанд пул. Ҷустуҷӯ дар сервер.
class AdminCustomers extends StatefulWidget {
  const AdminCustomers({super.key});

  @override
  State<AdminCustomers> createState() => _AdminCustomersState();
}

class _AdminCustomersState extends State<AdminCustomers> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String? _error;
  String _q = '';
  String _sort = 'new';
  final _debounce = Debounce();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rows = await _db.rpc('admin_list_customers', params: {'p_search': _q.trim()}) as List;
      if (!mounted) return;
      setState(() {
        _rows = rows.map((e) => Map<String, dynamic>.from(e as Map)).toList();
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

  @override
  Widget build(BuildContext context) {
    final list = [..._rows];
    if (_sort == 'value') list.sort((a, b) => asInt(b['orders_value']).compareTo(asInt(a['orders_value'])));
    if (_sort == 'orders') list.sort((a, b) => asInt(b['orders_count']).compareTo(asInt(a['orders_count'])));
    return Scaffold(
      appBar: AppBar(title: const Text('Мизоҷон')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
          child: TextField(
            onChanged: (v) {
              _q = v;
              _debounce(_load);
            },
            decoration: const InputDecoration(hintText: 'Ном, почта ё телефон', prefixIcon: Icon(Icons.search_rounded)),
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
            for (final s in const [('new', 'Навтарин'), ('value', 'Бештар харид'), ('orders', 'Бештар фармоиш')])
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ChoiceChip(label: Text(s.$2), selected: _sort == s.$1, onSelected: (_) => setState(() => _sort = s.$1)),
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
              child: list.isEmpty
                  ? ListView(children: const [
                      SizedBox(height: 60),
                      EmptyState(Icons.people_outline, 'Мизоҷ нест', 'Пас аз сабти ном мизоҷон дар ин ҷо пайдо мешаванд.'),
                    ])
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
                      itemCount: list.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, i) => _row(list[i]),
                    ),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _row(Map<String, dynamic> r) {
    final name = '${r['name'] ?? ''}'.trim();
    final phone = '${r['phone'] ?? ''}'.trim();
    final orders = asInt(r['orders_count']);
    return Pressable(
      scale: 0.98,
      onTap: () => _actions(r),
      child: CardBox(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          CircleAvatar(
            backgroundColor: C.accentSoft,
            child: Text(_initial(name.isNotEmpty ? name : '${r['email'] ?? ''}'),
                style: const TextStyle(color: C.primary, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name.isEmpty ? 'бе ном' : name, style: TextStyle(fontWeight: FontWeight.w700, color: name.isEmpty ? C.muted : C.text)),
              Text('${r['email'] ?? ''}${phone.isEmpty ? '' : ' · $phone'}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: C.sub, fontSize: 12)),
              Text('аз ${adminDate(r['created_at'], time: false)}${r['last_order'] == null ? '' : ' · охирин фармоиш ${adminDate(r['last_order'], time: false)}'}',
                  style: const TextStyle(color: C.muted, fontSize: 11)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(money(asInt(r['orders_value'])), style: const TextStyle(color: C.primary, fontWeight: FontWeight.w700)),
            Text('$orders фармоиш', style: const TextStyle(color: C.sub, fontSize: 11)),
          ]),
        ]),
      ),
    );
  }

  String _initial(String s) => s.trim().isEmpty ? '?' : String.fromCharCode(s.trim().runes.first).toUpperCase();

  void _actions(Map<String, dynamic> r) {
    var digits = '${r['phone'] ?? ''}'.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 9) digits = '992$digits';
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: C.surface,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            title: Text('${r['name'] ?? ''}'.trim().isEmpty ? '${r['email']}' : '${r['name']}',
                style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text('${r['email']}', style: const TextStyle(color: C.sub)),
          ),
          if (digits.isNotEmpty) ...[
            ListTile(
              leading: const Icon(Icons.phone_outlined, color: C.primary),
              title: Text('Занг · +$digits'),
              onTap: () => launchUrl(Uri.parse('tel:+$digits')),
            ),
            ListTile(
              leading: const Icon(Icons.chat_outlined, color: C.primary),
              title: const Text('WhatsApp'),
              onTap: () => launchUrl(Uri.parse('https://wa.me/$digits'), mode: LaunchMode.externalApplication),
            ),
          ],
          ListTile(
            leading: const Icon(Icons.copy_rounded, color: C.primary),
            title: const Text('Нусхаи почта'),
            onTap: () {
              Clipboard.setData(ClipboardData(text: '${r['email']}'));
              Navigator.pop(ctx);
              toast(context, 'Нусха гирифта шуд');
            },
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }
}
