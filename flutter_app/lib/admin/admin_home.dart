import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'admin_banners.dart';
import 'admin_categories.dart';
import 'admin_chats.dart';
import 'admin_customers.dart';
import 'admin_delivery.dart';
import 'admin_errors.dart';
import 'admin_orders.dart';
import 'admin_products.dart';
import 'admin_promos.dart';
import 'admin_report.dart';
import 'admin_settings.dart';
import 'admin_staff.dart';
import 'admin_stock.dart';
import 'admin_widgets.dart';

/// Админи пурра (соҳиб ё супер-админ) — ҳама чиз.
bool isAdminRole(String role) => role == 'owner' || role == 'super_admin';

/// Ҳар корманд (бо корманди оддӣ): панели админро мебинад, вале корманд — танҳо фармоишҳо, чат ва баннерҳо.
bool isStaffRole(String role) => isAdminRole(role) || role == 'marketing';

/// Саҳифаи асосии панели админ: рақамҳои 30 рӯз, графики фурӯш ва ҳамаи бахшҳо.
class AdminHome extends StatefulWidget {
  const AdminHome({super.key});

  @override
  State<AdminHome> createState() => _AdminHomeState();
}

class _AdminHomeState extends State<AdminHome> {
  Map<String, dynamic> _st = {};
  int _unreadChats = 0;
  int _errors = 0;
  bool _loading = true;
  String? _error;
  int _days = 30;
  RealtimeChannel? _live;

  @override
  void initState() {
    super.initState();
    _load();
    _live = adminLive('home-orders', 'orders', () => _load(silent: true));
  }

  @override
  void dispose() {
    adminUnlive(_live);
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = _st.isEmpty;
        _error = null;
      });
    }
    try {
      final now = DateTime.now().toUtc();
      final db = Supabase.instance.client;
      final res = await Future.wait<dynamic>([
        db.rpc('admin_stats', params: {
          'p_from': now.subtract(Duration(days: _days)).toIso8601String(),
          'p_to': now.add(const Duration(minutes: 5)).toIso8601String(),
        }),
        db.rpc('chat_inbox').then<dynamic>((v) => v, onError: (_) => <dynamic>[]),
        db.from('client_errors').select('id').gt('created_at', now.subtract(const Duration(days: 7)).toIso8601String())
            .limit(500).then<dynamic>((v) => v, onError: (_) => <dynamic>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _st = Map<String, dynamic>.from((res[0] as Map?) ?? {});
        _unreadChats = (res[1] as List).where((r) => asInt((r as Map)['staff_unread']) > 0).length;
        _errors = (res[2] as List).length;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_st.isEmpty) _error = adminError(e);
      });
    }
  }

  void _open(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    if (mounted) _load(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Store>();
    if (!isStaffRole(s.role)) {
      return Scaffold(
        appBar: AppBar(title: const Text('Панели админ')),
        body: const EmptyState(Icons.lock_outline, 'Дастрасӣ нест', 'Панели админ танҳо барои кормандони мағоза аст.'),
      );
    }
    if (!isAdminRole(s.role)) return const WorkerHome();
    final byStatus = Map<String, dynamic>.from((_st['by_status'] as Map?) ?? {});
    final newOrders = asInt(byStatus['new']);
    final low = asInt(_st['low_stock']);
    final out = asInt(_st['out_of_stock']);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Панели админ'),
        actions: [IconButton(onPressed: () => _load(), icon: Icon(Icons.refresh_rounded, color: C.primary))],
      ),
      body: AdminLoad(
        loading: _loading,
        error: _error,
        onRetry: _load,
        child: RefreshIndicator(
          color: C.primary,
          onRefresh: () => _load(silent: true),
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 6, 16, 40), children: [
            Text('SHUMAN · ${roleLabels[s.role] ?? 'Админ'}', style: TextStyle(color: C.sub, fontSize: 14)),
            Text(s.email, style: TextStyle(color: C.muted, fontSize: 12)),
            const SizedBox(height: 14),
            _periodChips(),
            const SizedBox(height: 12),
            Row(children: [
              _tile('$newOrders', 'Фармоишҳои нав', Icons.receipt_long_outlined, highlight: newOrders > 0,
                  onTap: () => _open(const AdminOrders(initialStatus: 'new'))),
              const SizedBox(width: 10),
              _tile(money(asInt(_st['collected'])), 'Пули гирифташуда', Icons.payments_outlined),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              _tile('${asInt(_st['orders_total'])}', 'Ҳамаи фармоишҳо', Icons.shopping_bag_outlined,
                  onTap: () => _open(const AdminOrders())),
              const SizedBox(width: 10),
              _tile(money(asInt(_st['avg_order'])), 'Миёнаи фармоиш', Icons.functions_rounded),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              _tile('${asInt(_st['customers_new'])} / ${asInt(_st['customers_total'])}', 'Мизоҷони нав / ҳама',
                  Icons.people_outline, onTap: () => _open(const AdminCustomers())),
              const SizedBox(width: 10),
              _tile('$_unreadChats', 'Чатҳои нохонда', Icons.chat_bubble_outline_rounded,
                  highlight: _unreadChats > 0, onTap: () => _open(const AdminChats())),
            ]),
            if (low + out > 0) ...[
              const SizedBox(height: 10),
              _warn(Icons.warning_amber_rounded, 'Анбор: $out вариант тамом шуд, $low кам монд (1–3 дона)',
                  () => _open(const AdminStock())),
            ],
            if (_errors > 0) ...[
              const SizedBox(height: 10),
              _warn(Icons.bug_report_outlined, '$_errors хатогӣ дар барнома дар 7 рӯз', () => _open(const AdminErrors())),
            ],
            const SizedBox(height: 16),
            SalesChart(List<Map<String, dynamic>>.from(
                ((_st['daily'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)))),
            const SizedBox(height: 12),
            _topProducts(),
            const SizedBox(height: 16),
            PrimaryButton('Илова кардани маҳсулот', () => _open(const ProductEditor()), icon: Icons.add_rounded),
            const SizedBox(height: 16),
            _menu(newOrders),
          ]),
        ),
      ),
    );
  }

  Widget _periodChips() {
    return SizedBox(
      height: 40,
      child: ListView(scrollDirection: Axis.horizontal, children: [
      for (final d in const [1, 7, 30, 90, 365])
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: ChoiceChip(
          label: Text(switch (d) { 1 => 'Имрӯз', 7 => '7 рӯз', 30 => '30 рӯз', 90 => '3 моҳ', _ => 'Сол' }),
          selected: _days == d,
          onSelected: (_) {
            setState(() => _days = d);
            _load(silent: true);
          },
          ),
        ),
      ]),
    );
  }

  Widget _tile(String value, String label, IconData icon, {bool highlight = false, VoidCallback? onTap}) {
    return Expanded(
      child: Pressable(
        onTap: onTap,
        scale: onTap == null ? 1 : 0.97,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: highlight ? C.accentSoft : C.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: highlight ? C.borderFocus : C.border),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(value,
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: C.primary, height: 1.1)),
                ),
              ),
              Icon(icon, size: 18, color: highlight ? C.primary : C.muted),
            ]),
            const SizedBox(height: 2),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: C.sub)),
          ]),
        ),
      ),
    );
  }

  Widget _warn(IconData icon, String text, VoidCallback onTap) {
    return Pressable(
      onTap: onTap,
      scale: 0.98,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: C.dangerSoft, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.border)),
        child: Row(children: [
          Icon(icon, color: C.danger),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
          Icon(Icons.chevron_right_rounded, color: C.sub),
        ]),
      ),
    );
  }

  Widget _topProducts() {
    final top = ((_st['top_products'] as List?) ?? []).take(5).toList();
    if (top.isEmpty) return const SizedBox.shrink();
    return CardBox(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Беҳтарин маҳсулот', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        for (final t in top)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Expanded(child: Text('${(t as Map)['name']}', maxLines: 1, overflow: TextOverflow.ellipsis)),
              Text('${asInt(t['qty'])} дона · ${money(asInt(t['value']))}',
                  style: TextStyle(color: C.sub, fontSize: 12)),
            ]),
          ),
      ]),
    );
  }

  Widget _menu(int newOrders) {
    final items = <(IconData, String, String, Widget, int)>[
      (Icons.receipt_long_outlined, 'Фармоишҳо', 'Ҳолат, пардохт, занг', const AdminOrders(), newOrders),
      (Icons.insights_rounded, 'Ҳисоботи моҳона', 'Фурӯш, пул, муқоиса бо моҳи гузашта', const AdminReport(), 0),
      (Icons.checkroom, 'Маҳсулот', 'Илова, таҳрир, нарх, акс', const AdminProducts(), 0),
      (Icons.inventory_2_outlined, 'Анбор', 'Миқдори ҳар ранг ва андоза', const AdminStock(), 0),
      (Icons.category_outlined, 'Категорияҳо', 'Хомӯш кардан, ном, тартиб', const AdminCategories(), 0),
      (Icons.chat_bubble_outline_rounded, 'Чатҳо', 'Паёмҳои мизоҷон', const AdminChats(), _unreadChats),
      (Icons.people_outline, 'Мизоҷон', 'Рӯйхат, фармоишҳо, тамос', const AdminCustomers(), 0),
      (Icons.local_offer_outlined, 'Рамзҳои тахфиф', 'Сохтан, мӯҳлат, ҳудуд', const AdminPromos(), 0),
      (Icons.local_shipping_outlined, 'Расонидан', 'Шаҳрҳо ва нархҳо', const AdminDelivery(), 0),
      (Icons.campaign_outlined, 'Баннерҳо ва ҷашнҳо', 'Наврӯз, Рамазон, тахфифҳо', const AdminBanners(), 0),
      (Icons.storefront_outlined, 'Маълумоти мағоза', 'Тамос, баннери асосӣ, дар бораи мо', const AdminSettings(), 0),
      (Icons.bug_report_outlined, 'Хатогиҳои барнома', 'Барои ислоҳ', const AdminErrors(), _errors),
      (Icons.badge_outlined, 'Кормандон', 'Супер-админ ва кормандон', const AdminStaff(), 0),
    ];
    return Container(
      decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.border)),
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) Divider(height: 1, color: C.border),
          InkWell(
            onTap: () => _open(items[i].$4),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(color: C.accentSoft, borderRadius: BorderRadius.circular(8)),
                  child: Icon(items[i].$1, color: C.primary, size: 21),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(items[i].$2, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    Text(items[i].$3, style: TextStyle(color: C.sub, fontSize: 12)),
                  ]),
                ),
                if (items[i].$5 > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(color: C.primary, borderRadius: BorderRadius.circular(10)),
                    child: Text('${items[i].$5}',
                        style: TextStyle(color: C.onPrimary, fontSize: 12, fontWeight: FontWeight.w800)),
                  ),
                Icon(Icons.chevron_right_rounded, color: C.sub),
              ]),
            ),
          ),
        ],
      ]),
    );
  }
}

/// Графики сутунии фурӯш (бе китобхонаи иловагӣ).
class SalesChart extends StatelessWidget {
  final List<Map<String, dynamic>> daily;
  const SalesChart(this.daily, {super.key});

  @override
  Widget build(BuildContext context) {
    if (daily.isEmpty) {
      return CardBox(
        child: Text('Дар ин давра фармоиш набуд — график пас аз фармоишҳо пайдо мешавад.',
            style: TextStyle(color: C.sub, fontSize: 13)),
      );
    }
    final values = daily.map((d) => asInt(d['value'])).toList();
    final maxV = math.max(1, values.reduce(math.max));
    final total = values.fold<int>(0, (a, b) => a + b);
    final shown = daily.length > 30 ? daily.sublist(daily.length - 30) : daily;
    return CardBox(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(child: Text('Фурӯш', style: TextStyle(fontWeight: FontWeight.w800))),
          Text(money(total), style: TextStyle(color: C.primary, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 12),
        SizedBox(
          height: 110,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final d in shown)
              Expanded(
                child: Tooltip(
                  message: '${d['day']}: ${money(asInt(d['value']))} · ${asInt(d['orders'])} фармоиш',
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1.5),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: asInt(d['value']) / maxV),
                      duration: const Duration(milliseconds: 600),
                      curve: ease,
                      builder: (_, v, __) => Container(
                        height: math.max(3, 110 * v),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                              colors: [C.primary, C.cognac], begin: Alignment.topCenter, end: Alignment.bottomCenter),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 6),
        Row(children: [
          Text('${shown.first['day']}', style: TextStyle(fontSize: 10, color: C.muted)),
          const Spacer(),
          Text('${shown.last['day']}', style: TextStyle(fontSize: 10, color: C.muted)),
        ]),
      ]),
    );
  }
}


/// Панели корманд: танҳо фармоишҳо, чат бо мизоҷон ва баннерҳо (ҳуқуқҳо дар сервер ҳам ҳамин хел).
class WorkerHome extends StatefulWidget {
  const WorkerHome({super.key});

  @override
  State<WorkerHome> createState() => _WorkerHomeState();
}

class _WorkerHomeState extends State<WorkerHome> {
  int _new = 0;
  int _unread = 0;
  RealtimeChannel? _live;

  @override
  void initState() {
    super.initState();
    _load();
    _live = adminLive('worker-orders', 'orders', _load);
  }

  @override
  void dispose() {
    adminUnlive(_live);
    super.dispose();
  }

  Future<void> _load() async {
    final db = Supabase.instance.client;
    try {
      final res = await Future.wait<dynamic>([
        db.from('orders').select('id').eq('status', 'new').limit(500),
        db.rpc('chat_inbox').then<dynamic>((v) => v, onError: (_) => <dynamic>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _new = (res[0] as List).length;
        _unread = (res[1] as List).where((r) => asInt((r as Map)['staff_unread']) > 0).length;
      });
    } catch (_) {}
  }

  Future<void> _open(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Store>();
    final items = <(IconData, String, String, Widget, int)>[
      (Icons.receipt_long_outlined, 'Фармоишҳо', 'Ҳолат, пардохт, занг ба мизоҷ', const AdminOrders(), _new),
      (Icons.chat_bubble_outline_rounded, 'Чатҳо', 'Ҷавоб ба мизоҷон', const AdminChats(), _unread),
      (Icons.campaign_outlined, 'Баннерҳо ва ҷашнҳо', 'Наврӯз, Рамазон, тахфифҳо', const AdminBanners(), 0),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Панели корманд'),
        actions: [IconButton(onPressed: _load, icon: Icon(Icons.refresh_rounded, color: C.primary))],
      ),
      body: RefreshIndicator(
        color: C.primary,
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 6, 16, 40), children: [
          Text('SHUMAN · Корманд', style: TextStyle(color: C.sub, fontSize: 14)),
          Text(s.email, style: TextStyle(color: C.muted, fontSize: 12)),
          const SizedBox(height: 14),
          for (final it in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Pressable(
                onTap: () => _open(it.$4),
                scale: 0.98,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: it.$5 > 0 ? C.accentSoft : C.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: it.$5 > 0 ? C.borderFocus : C.border),
                  ),
                  child: Row(children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(color: C.accentSoft, borderRadius: BorderRadius.circular(10)),
                      child: Icon(it.$1, color: C.primary),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(it.$2, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        Text(it.$3, style: TextStyle(color: C.sub, fontSize: 12)),
                      ]),
                    ),
                    if (it.$5 > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(color: C.primary, borderRadius: BorderRadius.circular(12)),
                        child: Text('${it.$5}',
                            style: TextStyle(color: C.onPrimary, fontWeight: FontWeight.w800, fontSize: 12)),
                      ),
                    const SizedBox(width: 6),
                    Icon(Icons.chevron_right_rounded, color: C.sub),
                  ]),
                ),
              ),
            ),
          const SizedBox(height: 8),
          Text('Маҳсулот, нархҳо, анбор ва танзимотро танҳо админ иваз мекунад.',
              style: TextStyle(fontSize: 12, color: C.muted)),
        ]),
      ),
    );
  }
}
