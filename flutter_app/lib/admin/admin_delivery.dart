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

/// Минтақаҳои расонидан: шаҳр, нарх, «ройгон аз …», тартиб.
class AdminDelivery extends StatefulWidget {
  const AdminDelivery({super.key});

  @override
  State<AdminDelivery> createState() => _AdminDeliveryState();
}

class _AdminDeliveryState extends State<AdminDelivery> {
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
      final rows = await _db.from('delivery_zones').select().order('sort').order('name');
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

  void _changed() {
    _load();
    unawaited(context.read<Store>().sync()); // нархҳои нав дар сабади ҳамин телефон ҳам
  }

  Future<void> _edit([Map<String, dynamic>? z]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.surface,
      builder: (_) => _ZoneForm(zone: z, nextSort: (_rows.isEmpty ? 0 : asInt(_rows.last['sort'])) + 10),
    );
    if (saved == true && mounted) _changed();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Расонидан')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: C.primary,
        foregroundColor: C.onPrimary,
        onPressed: () => _edit(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Шаҳр'),
      ),
      body: AdminLoad(
        loading: _loading,
        error: _error,
        onRetry: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
          const Text('Нархи расонидан аз рӯи шаҳри мизоҷ ҳисоб мешавад. «Ройгон аз» — агар маблағи фармоиш аз он зиёд бошад.',
              style: TextStyle(color: C.sub, fontSize: 12)),
          const SizedBox(height: 10),
          if (_rows.isEmpty) const EmptyState(Icons.local_shipping_outlined, 'Шаҳр нест', 'Аввалин шаҳрро илова кунед.'),
          for (final z in _rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Pressable(
                scale: 0.98,
                onTap: () => _edit(z),
                child: CardBox(
                  padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${z['name']}',
                            style: TextStyle(fontWeight: FontWeight.w700, color: z['active'] == false ? C.muted : C.text)),
                        Text(
                          '${asInt(z['fee']) == 0 ? 'ройгон' : money(asInt(z['fee']))}'
                          '${asInt(z['free_from']) > 0 ? ' · ройгон аз ${money(asInt(z['free_from']))}' : ''}',
                          style: const TextStyle(color: C.sub, fontSize: 12),
                        ),
                      ]),
                    ),
                    Switch(
                      value: z['active'] != false,
                      activeThumbColor: C.primary,
                      onChanged: (v) async {
                        final ok = await adminRun(context, () => _db.from('delivery_zones').update({'active': v}).eq('id', asInt(z['id'])),
                            ok: v ? 'Фаъол шуд' : 'Хомӯш шуд');
                        if (ok && mounted) _changed();
                      },
                    ),
                  ]),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

class _ZoneForm extends StatefulWidget {
  final Map<String, dynamic>? zone;
  final int nextSort;
  const _ZoneForm({this.zone, required this.nextSort});

  @override
  State<_ZoneForm> createState() => _ZoneFormState();
}

class _ZoneFormState extends State<_ZoneForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: '${widget.zone?['name'] ?? ''}');
  late final _fee = TextEditingController(text: '${asInt(widget.zone?['fee'])}');
  late final _free = TextEditingController(text: asInt(widget.zone?['free_from']) > 0 ? '${asInt(widget.zone!['free_from'])}' : '');
  late final _sort = TextEditingController(text: '${widget.zone == null ? widget.nextSort : asInt(widget.zone!['sort'], 100)}');
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _fee, _free, _sort]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    final row = {
      'name': _name.text.trim(),
      'fee': int.tryParse(_fee.text.trim()) ?? 0,
      'free_from': int.tryParse(_free.text.trim()) ?? 0,
      'sort': int.tryParse(_sort.text.trim()) ?? 100,
    };
    final ok = await adminRun(context, () async {
      if (widget.zone == null) {
        await _db.from('delivery_zones').insert({...row, 'active': true});
      } else {
        await _db.from('delivery_zones').update(row).eq('id', asInt(widget.zone!['id']));
      }
    }, ok: 'Нигоҳ дошта шуд ✓');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    if (!await confirmDialog(context, '${widget.zone!['name']} нест карда шавад?', 'Мизоҷон дигар ин шаҳрро интихоб карда наметавонанд.')) {
      return;
    }
    if (!mounted) return;
    final ok = await adminRun(context, () => _db.from('delivery_zones').delete().eq('id', asInt(widget.zone!['id'])), ok: 'Нест шуд');
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Form(
            key: _form,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              Text(widget.zone == null ? 'Шаҳри нав' : '${widget.zone!['name']}', style: serifStyle(26)),
              const SizedBox(height: 14),
              AdminField(_name, 'Ном (масалан, Хуҷанд)', icon: Icons.place_outlined,
                  validator: (v) => (v ?? '').trim().length < 2 ? 'Номро нависед' : null),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: AdminField(_fee, 'Нарх (смн)', number: true)),
                const SizedBox(width: 10),
                Expanded(child: AdminField(_free, 'Ройгон аз (смн)', number: true, hint: '0 — ҳеҷ гоҳ')),
              ]),
              const SizedBox(height: 10),
              AdminField(_sort, 'Тартиб дар рӯйхат', number: true),
              const SizedBox(height: 18),
              PrimaryButton('Нигоҳ доштан', _save, busy: _busy, icon: Icons.check_rounded),
              if (widget.zone != null) ...[
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: _delete,
                  icon: const Icon(Icons.delete_outline_rounded, color: C.danger),
                  label: const Text('Нест кардан', style: TextStyle(color: C.danger)),
                ),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}
