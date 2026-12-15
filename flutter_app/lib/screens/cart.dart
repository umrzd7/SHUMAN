import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../fx.dart';
import '../i18n.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

void goCheckout(BuildContext context) {
  final s = context.read<Store>();
  if (!s.loggedIn) {
    toast(context, 'Барои фармоиш аввал ворид шавед ё сабт шавед');
    Navigator.pushNamed(context, '/login', arguments: '/checkout');
  } else {
    Navigator.pushNamed(context, '/checkout');
  }
}

class CartTab extends StatefulWidget {
  const CartTab({super.key});

  @override
  State<CartTab> createState() => _CartTabState();
}

class _CartTabState extends State<CartTab> {
  // initState — на «late» бо context: dispose-и табе, ки ҳеҷ гоҳ кушода нашуд, context-ро намехонад
  late final TextEditingController _promo;

  @override
  void initState() {
    super.initState();
    _promo = TextEditingController(text: context.read<Store>().promo);
  }
  String? _promoError;
  bool _checking = false;
  int? _autoFor;

  @override
  void dispose() {
    _promo.dispose();
    super.dispose();
  }

  Future<void> _applyPromo() async {
    final s = context.read<Store>();
    if (!s.loggedIn && _promo.text.trim().isNotEmpty) {
      toast(context, 'Барои рамзи тахфиф аввал ворид шавед');
      Navigator.pushNamed(context, '/login');
      return;
    }
    setState(() => _checking = true);
    try {
      final amount = await s.checkPromo(_promo.text);
      if (!mounted) return;
      setState(() => _promoError = null);
      if (_promo.text.trim().isNotEmpty) toast(context, '${tr('Рамз қабул шуд')}: −${money(amount)}');
    } catch (e) {
      if (mounted) setState(() => _promoError = '$e');
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Store>();
    // сабад иваз шуд — рамз як бор аз нав санҷида мешавад (на дар ҳар кашидани экран)
    if (s.promoStale && s.loggedIn && !_checking && _autoFor != s.subtotal) {
      _autoFor = s.subtotal;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _applyPromo();
      });
    }
    if (s.cart.isEmpty) {
      return ListView(children: [
        Padding(padding: const EdgeInsets.fromLTRB(18, 14, 18, 0), child: T('Сабад', style: serifStyle(32))),
        EmptyState(Icons.shopping_bag_outlined, 'Сабад холӣ аст', 'Ба каталог гузаред ва либоси дилхоҳро интихоб кунед.',
            action: 'Ба каталог', onAction: () => s.openCategory('all')),
      ]);
    }
    final city = (s.profile['city'] ?? '').isNotEmpty ? s.profile['city']! : (s.zones.isEmpty ? '' : s.zones.first.name);
    final zone = s.zoneFor(city);
    final delivery = s.deliveryFor(city);
    final leftFree = (zone?.freeFrom ?? 0) - (s.subtotal - s.discount);
    return ListView(padding: const EdgeInsets.fromLTRB(18, 14, 18, 120), children: [
      Row(children: [
        Expanded(child: T('Сабад', style: serifStyle(32))),
        Text('${s.cartCount} ${tr('дона')}', style: const TextStyle(color: C.sub)),
      ]),
      const SizedBox(height: 4),
      T('Барои нест кардан маҳсулотро ба чап кашед', style: const TextStyle(fontSize: 12, color: C.sub)),
      const SizedBox(height: 14),
      for (final (i, item) in s.cart.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: FadeIn(index: i, child: _CartRow(item, key: ValueKey('${item.pid}|${item.color}|${item.size}'))),
        ),
      Row(children: [
        Expanded(
          child: TextField(
            controller: _promo,
            textCapitalization: TextCapitalization.characters,
            onSubmitted: (_) => _applyPromo(),
            decoration: InputDecoration(
              hintText: tr('Рамзи тахфиф'),
              prefixIcon: const Icon(Icons.local_offer_outlined, color: C.sub),
              errorText: _promoError,
              errorMaxLines: 2,
            ),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(width: 110, child: PrimaryButton('Татбиқ', _applyPromo, busy: _checking, height: 52)),
      ]),
      const SizedBox(height: 14),
      CardBox(
        padding: const EdgeInsets.all(18),
        child: Column(children: [
          _row('Маҳсулот', money(s.subtotal)),
          AnimatedSize(
            duration: normal,
            child: s.discount > 0
                ? Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: _row('${tr('Тахфиф')} (${s.promo})', '−${money(s.discount)}', color: C.danger))
                : const SizedBox(width: double.infinity),
          ),
          const SizedBox(height: 10),
          _row('${tr('Расонидан')} (${tr(city)})', delivery == 0 ? tr('Ройгон') : money(delivery)),
          if (delivery > 0 && leftFree > 0) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(tr('Боз ${money(leftFree)} — ва расонидан дар $city ройгон мешавад'),
                  style: const TextStyle(fontSize: 12, color: C.primary)),
            ),
          ],
          const Divider(height: 26, color: C.border),
          Row(children: [
            Expanded(child: T('Ҳамагӣ', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
            TweenAnimationBuilder<double>(
              tween: Tween(end: s.totalFor(city).toDouble()),
              duration: const Duration(milliseconds: 420),
              curve: ease,
              builder: (_, v, __) => Text(money(v), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
            ),
          ]),
        ]),
      ),
      const SizedBox(height: 10),
      T('Ҳадди аксар 5 дона аз ҳар маҳсулот. Нархи ниҳоиро сервер ҳангоми фармоиш тасдиқ мекунад.',
          style: const TextStyle(fontSize: 12, color: C.sub)),
      const SizedBox(height: 14),
      Sheen(
        radius: BorderRadius.circular(8),
        child: PrimaryButton('Расмиятдарории фармоиш', () => goCheckout(context), icon: Icons.arrow_forward_rounded),
      ),
    ]);
  }

  Widget _row(String a, String b, {Color color = C.text}) => Row(children: [
        Expanded(child: Text(tr(a), style: const TextStyle(color: C.sub, fontSize: 14))),
        Text(b, style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.w600)),
      ]);
}

class _CartRow extends StatelessWidget {
  final CartItem item;
  const _CartRow(this.item, {super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.read<Store>();
    final p = s.byId[item.pid];
    if (p == null) return const SizedBox();
    return Dismissible(
      key: ValueKey('d${item.pid}|${item.color}|${item.size}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) {
        s.setQty(item, 0);
        toast(context, 'Аз сабад хориҷ шуд');
      },
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        decoration: BoxDecoration(color: C.dangerFill, borderRadius: BorderRadius.circular(12)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.delete_outline_rounded),
          const SizedBox(width: 8),
          T('Нест кардан', style: const TextStyle(fontWeight: FontWeight.w700)),
        ]),
      ),
      child: CardBox(
        padding: const EdgeInsets.all(12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GestureDetector(
            onTap: () => Navigator.pushNamed(context, '/product', arguments: p.id),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(width: 92, height: 106, child: ProductImage(p.image(item.color))),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Text(tr(p.name),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                ),
                GestureDetector(
                  onTap: () => s.setQty(item, 0),
                  child: const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.close_rounded, size: 18, color: C.sub)),
                ),
              ]),
              const SizedBox(height: 4),
              Row(children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: hexColor(Catalog.colors[item.color]?.hex ?? '#000000'),
                      border: Border.all(color: C.border)),
                ),
                const SizedBox(width: 6),
                Text('${Catalog.colorName(item.color)} · ${item.size}', style: const TextStyle(fontSize: 12, color: C.sub)),
              ]),
              if (s.soldOut(p.id))
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: T('Тамом шуд — аз сабад хориҷ кунед', style: const TextStyle(fontSize: 12, color: C.danger)),
                ),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: Text(money(p.price * item.qty),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                ),
                QtyStepper(item.qty, () => s.setQty(item, item.qty - 1), () {
                  if (item.qty >= AppConfig.maxQty) {
                    toast(context, tr('Ҳадди аксар ${AppConfig.maxQty} дона аз як маҳсулот'), error: true);
                    return;
                  }
                  s.setQty(item, item.qty + 1);
                }),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

// ======================================================================= checkout
class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final _form = GlobalKey<FormState>();
  late final Store s;
  late final TextEditingController _name, _phone, _address;
  final _comment = TextEditingController();
  late String _city;

  @override
  void initState() {
    super.initState();
    s = context.read<Store>();
    _name = TextEditingController(text: s.profile['name']?.isNotEmpty == true ? s.profile['name'] : s.displayName);
    _phone = TextEditingController(text: s.profile['phone']?.isNotEmpty == true ? s.profile['phone'] : '+992 ');
    _address = TextEditingController(text: s.profile['address']);
    _city = s.zoneFor(s.profile['city'] ?? '')?.name ?? '';
  }
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _phone, _address, _comment]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) {
      toast(context, 'Майдонҳои сурхро пур кунед', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final r = await s.placeOrder({
        'name': _name.text.trim(),
        'phone': _phone.text.trim(),
        'city': _city,
        'address': _address.text.trim(),
        'comment': _comment.text.trim(),
      });
      if (!mounted) return;
      Navigator.pushReplacementNamed(context, '/success', arguments: '${r['number']}');
    } catch (e) {
      if (mounted) toast(context, '$e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<Store>();
    if (!st.loggedIn) {
      return Scaffold(
        appBar: AppBar(title: T('Расмиятдарорӣ')),
        body: EmptyState(Icons.lock_outline, 'Аввал ворид шавед',
            'Барои фармоиш ҳисоб лозим аст — ҳолати фармоиш ва таърихи он дар ҳамаи дастгоҳҳои шумо нигоҳ дошта мешавад.',
            action: 'Ворид шудан / Сабт шудан',
            onAction: () => Navigator.pushReplacementNamed(context, '/login', arguments: '/checkout')),
      );
    }
    if (st.cart.isEmpty) {
      return Scaffold(appBar: AppBar(), body: EmptyState(Icons.shopping_bag_outlined, 'Сабад холӣ аст', ''));
    }
    final delivery = st.deliveryFor(_city);
    String? req(String? v, int min) => (v ?? '').trim().length < min ? tr('Ин майдонро пур кунед') : null;
    return Scaffold(
      appBar: AppBar(title: T('Расмиятдарорӣ')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.fromLTRB(18, 6, 18, 24), children: [
          _section(Icons.shopping_bag_outlined, '${tr('Фармоиш')} · ${st.cartCount} ${tr('дона')}', [
            SizedBox(
              height: 64,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final i in st.cart)
                  if (st.byId[i.pid] case final p?)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(width: 56, child: ProductImage(p.image(i.color))),
                      ),
                    ),
              ]),
            ),
            _line('Маҳсулот', money(st.subtotal)),
            if (st.discount > 0) _line('Тахфиф', '−${money(st.discount)}', C.danger),
            _line('Расонидан', delivery == 0 ? tr('Ройгон') : money(delivery)),
          ]),
          _section(Icons.person_outline_rounded, 'Гиранда', [
            TextFormField(
              controller: _name,
              maxLength: 80,
              decoration: InputDecoration(counterText: '', labelText: tr('Ному насаб'), prefixIcon: const Icon(Icons.person_outline)),
              validator: (v) => req(v, 2),
            ),
            TextFormField(
              controller: _phone,
              maxLength: 30,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                  counterText: '',
                  labelText: tr('Рақами телефон'), hintText: '+992 90 123 45 67', prefixIcon: const Icon(Icons.phone_outlined)),
              validator: (v) {
                final d = (v ?? '').replaceAll(RegExp(r'\D'), '');
                return d.length < 9 || d.length > 15 ? tr('Рақами телефонро дуруст нависед.') : null;
              },
            ),
          ]),
          _section(Icons.location_on_outlined, 'Расонидан', [
            DropdownButtonFormField<String>(
              initialValue: _city.isEmpty ? null : _city,
              dropdownColor: C.surface2,
              decoration: InputDecoration(labelText: tr('Шаҳр'), prefixIcon: const Icon(Icons.location_city_outlined)),
              items: [
                for (final z in st.zones) DropdownMenuItem(value: z.name, child: Text(tr(z.name))),
              ],
              onChanged: (v) => setState(() => _city = v ?? _city),
              validator: (v) => (v ?? '').isEmpty ? tr('Шаҳрро интихоб кунед.') : null,
            ),
            TextFormField(
              controller: _address,
              maxLength: 300,
              decoration: InputDecoration(
                  counterText: '',
                  labelText: tr('Суроға (кӯча, хона, ҳуҷра)'), prefixIcon: const Icon(Icons.home_outlined)),
              validator: (v) => req(v, 4),
            ),
            TextFormField(
              controller: _comment,
              maxLines: 2,
              maxLength: 500,
              decoration: InputDecoration(
                  counterText: '',
                  labelText: tr('Шарҳ (ихтиёрӣ)'),
                  hintText: tr('Масалан: пас аз соати 18:00 занг занед'),
                  prefixIcon: const Icon(Icons.notes_rounded)),
            ),
          ]),
          _section(Icons.payments_outlined, 'Тарзи пардохт', [
            Row(children: [
              const Icon(Icons.radio_button_checked, color: C.primary),
              const SizedBox(width: 10),
              Expanded(child: T('Пардохти нақд ҳангоми гирифтан')),
            ]),
          ]),
          Row(children: [
            const Icon(Icons.verified_user_outlined, size: 16, color: C.sub),
            const SizedBox(width: 8),
            Expanded(
                child: T('Пас аз фармоиш менеҷери мо барои тасдиқ занг мезанад.',
                    style: const TextStyle(fontSize: 12, color: C.sub))),
          ]),
        ]),
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
          decoration: const BoxDecoration(
            color: C.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Row(children: [
            Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              T('Ҳамагӣ', style: const TextStyle(fontSize: 12, color: C.sub)),
              Text(money(st.totalFor(_city)), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
            ]),
            const SizedBox(width: 16),
            Expanded(child: PrimaryButton(_busy ? 'Фиристода мешавад…' : 'Тасдиқи фармоиш', _submit, busy: _busy)),
          ]),
        ),
      ),
    );
  }

  Widget _section(IconData ic, String head, List<Widget> children) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: CardBox(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Icon(ic, color: C.primary, size: 20),
              const SizedBox(width: 10),
              Expanded(child: Text(tr(head), style: serifStyle(21))),
            ]),
            for (final c in children) Padding(padding: const EdgeInsets.only(top: 12), child: c),
          ]),
        ),
      );

  Widget _line(String a, String b, [Color c = C.text]) => Row(children: [
        Expanded(child: Text(tr(a), style: const TextStyle(color: C.sub, fontSize: 14))),
        Text(b, style: TextStyle(color: c, fontSize: 14, fontWeight: FontWeight.w600)),
      ]);
}

// ======================================================================= success
class SuccessScreen extends StatelessWidget {
  final String number;
  const SuccessScreen({super.key, required this.number});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(children: [
        const Positioned.fill(child: Confetti()),
        SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 700),
              curve: Curves.elasticOut,
              builder: (_, v, child) => Transform.scale(scale: v, child: child),
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  color: C.primarySoft,
                  shape: BoxShape.circle,
                  border: Border.all(color: C.primary, width: 1.5),
                  boxShadow: [BoxShadow(color: C.primary.withValues(alpha: 0.35), blurRadius: 40, spreadRadius: 2)],
                ),
                child: const Icon(Icons.check_rounded, size: 64, color: C.primary),
              ),
            ),
            const SizedBox(height: 24),
            FadeIn(child: T('Фармоиш қабул шуд!', style: serifStyle(32), align: TextAlign.center)),
            const SizedBox(height: 8),
            FadeIn(
              index: 2,
              child: Text('№ $number', style: const TextStyle(fontSize: 18, color: C.primary, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: 12),
            FadeIn(
              index: 3,
              child: T('Менеҷери мо ба зудӣ барои тасдиқ занг мезанад. Ҳолати фармоишро дар «Фармоишҳои ман» бинед.',
                  style: const TextStyle(color: C.sub), align: TextAlign.center),
            ),
            const SizedBox(height: 30),
            PrimaryButton('Фармоишҳои ман', () => Navigator.pushReplacementNamed(context, '/orders'),
                icon: Icons.receipt_long_outlined),
            const SizedBox(height: 10),
            GhostButton('Ба асосӣ', () {
              context.read<Store>().goTab(0);
              Navigator.popUntil(context, (r) => r.isFirst);
            }),
          ]),
        ),
        ),
      ]),
    );
  }
}
