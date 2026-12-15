import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../i18n.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    final s = context.read<Store>();
    s.loadOrders();
    // ҳолат фавран тавассути Realtime меояд; ин танҳо эҳтиёт аст (агар пайвасти зинда канда шавад)
    _poll = Timer.periodic(const Duration(seconds: 60), (_) => s.loadOrders(silent: true));
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Store>();
    return Scaffold(
      appBar: AppBar(title: T('Фармоишҳои ман')),
      body: !s.loggedIn
          ? EmptyState(Icons.lock_outline, 'Аввал ворид шавед',
              'Фармоишҳо ба ҳисоби шумо баста шудаанд. Ворид шавед, то онҳо ва ҳолаташонро бинед.',
              action: 'Ворид шудан / Сабт шудан',
              onAction: () => Navigator.pushReplacementNamed(context, '/login', arguments: '/orders'))
          : s.orders.isEmpty
              ? (s.loadingOrders
                  ? const Center(child: CircularProgressIndicator(color: C.primary))
                  : EmptyState(Icons.receipt_long_outlined, 'Ҳоло фармоиш нест',
                      'Пас аз харид фармоишҳои шумо ва ҳолати онҳо дар ин ҷо нишон дода мешаванд.',
                      action: 'Ба каталог', onAction: () {
                      s.openCategory('all');
                      Navigator.popUntil(context, (r) => r.isFirst);
                    }))
              : RefreshIndicator(
                  color: C.primary,
                  onRefresh: s.loadOrders,
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
                    itemCount: s.orders.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (_, i) => FadeIn(index: i, child: _OrderCard(s.orders[i])),
                  ),
                ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  final Order o;
  const _OrderCard(this.o);

  @override
  Widget build(BuildContext context) {
    final idx = stepIndex(o.status);
    return Pressable(
      scale: 0.98,
      onTap: () => _details(context),
      child: CardBox(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text('№ ${o.number}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            ),
            _StatusBadge(o),
          ]),
          const SizedBox(height: 6),
          Text('${fmtDate(o.createdAt)} · ${o.count} ${tr('дона')}', style: const TextStyle(fontSize: 12, color: C.sub)),
          const SizedBox(height: 12),
          Row(children: [
            for (var j = 0; j < customerSteps.length; j++)
              Expanded(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: (o.stopped || j <= idx) ? 1 : 0),
                  duration: Duration(milliseconds: 400 + 120 * j),
                  curve: ease,
                  builder: (_, v, __) => Container(
                    height: 4,
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(2), color: C.surface2),
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: v,
                      child: Container(
                          decoration: BoxDecoration(
                              color: o.stopped ? C.danger : C.primary, borderRadius: BorderRadius.circular(2))),
                    ),
                  ),
                ),
              ),
          ]),
          const SizedBox(height: 6),
          Row(children: [
            for (var j = 0; j < customerSteps.length; j++)
              Expanded(
                child: Column(children: [
                  Text(tr(statusLabels[customerSteps[j]]!),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10, color: j == idx && !o.stopped ? C.primary : C.sub)),
                  if (o.steps[customerSteps[j]] != null)
                    Text(o.steps[customerSteps[j]]!.split(' ').last,
                        style: const TextStyle(fontSize: 9, color: C.muted)),
                ]),
              ),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: Text(o.paymentStatus == 'paid' ? tr('✅ Пардохт шуд') : tr('Пардохт ҳангоми гирифтан'),
                  style: const TextStyle(fontSize: 12, color: C.sub)),
            ),
            Text(money(o.total), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: C.primary)),
          ]),
        ]),
      ),
    );
  }

  void _details(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        builder: (_, sc) => ListView(controller: sc, padding: const EdgeInsets.fromLTRB(20, 0, 20, 30), children: [
          Text('№ ${o.number}', style: serifStyle(28)),
          Text(fmtDate(o.createdAt), style: const TextStyle(color: C.sub)),
          const SizedBox(height: 14),
          for (final it in o.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 46,
                    height: 52,
                    child: '${it['image_url'] ?? ''}'.isNotEmpty
                        ? ProductImage('${it['image_url']}')
                        : const ColoredBox(color: C.photoBg, child: Icon(Icons.checkroom, color: C.muted, size: 20)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(tr('${it['name'] ?? ''}'),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text('${Catalog.colorName('${it['color']}')} · ${it['size']} × ${it['qty']}',
                        style: const TextStyle(fontSize: 12, color: C.sub)),
                  ]),
                ),
                Text(money(asInt(it['line_total'] ?? (asInt(it['unit_price']) * asInt(it['qty'])))),
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ]),
            ),
          const Divider(color: C.border, height: 24),
          _l('Маҳсулот', money(o.subtotal)),
          if (o.discount > 0) _l('${tr('Тахфиф')} (${o.promo})', '−${money(o.discount)}'),
          _l('Расонидан', o.delivery == 0 ? tr('Ройгон') : money(o.delivery)),
          _l('Ҳамагӣ', money(o.total), bold: true),
          const SizedBox(height: 14),
          Text('${o.customer['name'] ?? ''} · ${o.customer['phone'] ?? ''}', style: const TextStyle(color: C.sub)),
          Text('${tr('${o.customer['city'] ?? ''}')}, ${o.customer['address'] ?? ''}', style: const TextStyle(color: C.sub)),
          const SizedBox(height: 18),
          Row(children: [
            Expanded(
              child: GhostButton('Савол', () {
                Navigator.pop(context);
                Navigator.pushNamed(context, '/chat');
              }, icon: Icons.chat_bubble_outline_rounded),
            ),
            const SizedBox(width: 10),
            Expanded(child: PrimaryButton('Боз фармоиш', () => _repeat(context), icon: Icons.replay_rounded)),
          ]),
        ]),
      ),
    );
  }

  /// «Боз фармоиш»: ҳамон маҳсулот (агар ҳоло ҳаст) ба сабад илова мешавад.
  void _repeat(BuildContext context) {
    final s = context.read<Store>();
    var added = 0;
    for (final it in o.items) {
      final pid = '${it['product_id'] ?? ''}';
      if (!s.byId.containsKey(pid) || s.soldOut(pid)) continue;
      added += s.addToCart(pid, '${it['color']}', '${it['size']}', asInt(it['qty'], 1));
    }
    Navigator.pop(context);
    if (added == 0) {
      toast(context, 'Ин маҳсулот ҳоло дастрас нест', error: true);
      return;
    }
    toast(context, tr('Ба сабад илова шуд: {} дона').replaceFirst('{}', '$added'));
    s.goTab(2);
    Navigator.popUntil(context, (r) => r.isFirst);
  }

  Widget _l(String a, String b, {bool bold = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(children: [
          Expanded(child: Text(tr(a), style: TextStyle(color: bold ? C.text : C.sub, fontWeight: bold ? FontWeight.w800 : null))),
          Text(b, style: TextStyle(fontWeight: bold ? FontWeight.w900 : FontWeight.w600, fontSize: bold ? 18 : 14)),
        ]),
      );
}

class _StatusBadge extends StatelessWidget {
  final Order o;
  const _StatusBadge(this.o);

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (o.status) {
      'new' => (C.accentSoft, C.primary),
      'shipped' => (C.cognac, C.text),
      'delivered' => (C.surface2, C.success),
      'cancelled' || 'returned' => (C.dangerSoft, C.danger),
      _ => (C.surface2, C.text),
    };
    return AnimatedContainer(
      duration: normal,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Text(tr(o.statusLabel), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg)),
    );
  }
}
