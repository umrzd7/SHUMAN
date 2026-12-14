import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'admin_widgets.dart';

SupabaseClient get _db => Supabase.instance.client;

/// Рамзҳои тахфиф: фоиз ё маблағ, ҳадди фармоиш, ҳадди истифода, мӯҳлат.
class AdminPromos extends StatefulWidget {
  const AdminPromos({super.key});

  @override
  State<AdminPromos> createState() => _AdminPromosState();
}

class _AdminPromosState extends State<AdminPromos> {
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
      final rows = await _db.from('discount_codes').select().order('created_at', ascending: false).limit(300);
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

  String _state(Map r) {
    if (r['active'] == false) return 'хомӯш';
    final now = DateTime.now();
    final s = DateTime.tryParse('${r['starts_at'] ?? ''}');
    final e = DateTime.tryParse('${r['ends_at'] ?? ''}');
    if (s != null && s.isAfter(now)) return 'ҳанӯз сар нашуд';
    if (e != null && e.isBefore(now)) return 'мӯҳлат гузашт';
    if (r['max_uses'] != null && asInt(r['used']) >= asInt(r['max_uses'])) return 'тамом шуд';
    return 'фаъол';
  }

  Future<void> _edit([Map<String, dynamic>? r]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: C.surface,
      builder: (_) => _PromoForm(row: r),
    );
    if (saved == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Рамзҳои тахфиф')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: C.primary,
        foregroundColor: C.onPrimary,
        onPressed: () => _edit(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Рамзи нав'),
      ),
      body: AdminLoad(
        loading: _loading,
        error: _error,
        onRetry: _load,
        child: RefreshIndicator(
          color: C.primary,
          onRefresh: _load,
          child: _rows.isEmpty
              ? ListView(children: const [
                  SizedBox(height: 60),
                  EmptyState(Icons.local_offer_outlined, 'Рамз нест',
                      'Рамз созед, масалан NAVRUZ10 — 10% тахфиф. Мизоҷ онро дар сабад ворид мекунад.'),
                ])
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                  itemCount: _rows.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final r = _rows[i];
                    final st = _state(r);
                    final value = r['kind'] == 'percent' ? '−${asInt(r['value'])}%' : '−${money(asInt(r['value']))}';
                    return Pressable(
                      scale: 0.98,
                      onTap: () => _edit(r),
                      child: CardBox(
                        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                        child: Row(children: [
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(children: [
                                Text('${r['code']}', style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1)),
                                const SizedBox(width: 8),
                                Text(value, style: const TextStyle(color: C.primary, fontWeight: FontWeight.w700)),
                              ]),
                              const SizedBox(height: 4),
                              Text(
                                [
                                  'истифода: ${asInt(r['used'])}${r['max_uses'] == null ? '' : ' / ${asInt(r['max_uses'])}'}',
                                  if (asInt(r['min_total']) > 0) 'аз ${money(asInt(r['min_total']))}',
                                  if (r['ends_at'] != null) 'то ${adminDate(r['ends_at'], time: false)}',
                                ].join(' · '),
                                style: const TextStyle(color: C.sub, fontSize: 12),
                              ),
                              const SizedBox(height: 4),
                              Pill(st, color: st == 'фаъол' ? C.success : C.muted),
                            ]),
                          ),
                          Switch(
                            value: r['active'] != false,
                            activeThumbColor: C.primary,
                            onChanged: (v) async {
                              final ok = await adminRun(context,
                                  () => _db.from('discount_codes').update({'active': v}).eq('code', '${r['code']}'),
                                  ok: v ? 'Фаъол шуд' : 'Хомӯш шуд');
                              if (ok) _load();
                            },
                          ),
                        ]),
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}

class _PromoForm extends StatefulWidget {
  final Map<String, dynamic>? row;
  const _PromoForm({this.row});

  @override
  State<_PromoForm> createState() => _PromoFormState();
}

class _PromoFormState extends State<_PromoForm> {
  final _form = GlobalKey<FormState>();
  late final _code = TextEditingController(text: '${widget.row?['code'] ?? ''}');
  late final _value = TextEditingController(text: widget.row == null ? '10' : '${asInt(widget.row!['value'])}');
  late final _min = TextEditingController(text: asInt(widget.row?['min_total']) > 0 ? '${asInt(widget.row!['min_total'])}' : '');
  late final _max = TextEditingController(text: widget.row?['max_uses'] == null ? '' : '${asInt(widget.row!['max_uses'])}');
  late String _kind = '${widget.row?['kind'] ?? 'percent'}';
  late DateTime? _start = DateTime.tryParse('${widget.row?['starts_at'] ?? ''}')?.toLocal();
  late DateTime? _end = DateTime.tryParse('${widget.row?['ends_at'] ?? ''}')?.toLocal();
  bool _busy = false;

  bool get _isNew => widget.row == null;

  @override
  void dispose() {
    for (final c in [_code, _value, _min, _max]) {
      c.dispose();
    }
    super.dispose();
  }

  String _randomCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = math.Random.secure();
    return 'SHUMAN${List.generate(4, (_) => chars[r.nextInt(chars.length)]).join()}';
  }

  Future<void> _pickDate(bool start) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: (start ? _start : _end) ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
    );
    if (d == null) return;
    setState(() {
      if (start) {
        _start = DateTime(d.year, d.month, d.day);
      } else {
        _end = DateTime(d.year, d.month, d.day, 23, 59);
      }
    });
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    final value = int.tryParse(_value.text.trim()) ?? 0;
    if (value <= 0 || (_kind == 'percent' && value > 90)) {
      toast(context, 'Тахфифро дуруст нависед', error: true);
      return;
    }
    if (_start != null && _end != null && !_end!.isAfter(_start!)) {
      toast(context, 'Санаи анҷом бояд пас аз санаи оғоз бошад', error: true);
      return;
    }
    setState(() => _busy = true);
    final row = <String, dynamic>{
      'kind': _kind,
      'value': value,
      'min_total': int.tryParse(_min.text.trim()) ?? 0,
      'max_uses': int.tryParse(_max.text.trim()),
      'starts_at': _start?.toUtc().toIso8601String(),
      'ends_at': _end?.toUtc().toIso8601String(),
    };
    final code = _code.text.trim().toUpperCase();
    final ok = await adminRun(context, () async {
      if (_isNew) {
        await _db.from('discount_codes').insert({...row, 'code': code, 'active': true});
      } else {
        await _db.from('discount_codes').update(row).eq('code', code);
      }
    }, ok: 'Рамз нигоҳ дошта шуд ✓');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    if (!await confirmDialog(context, 'Рамз нест карда шавад?',
        'Фармоишҳои кӯҳна тағйир намеёбанд. Агар танҳо қатъ кардан лозим бошад, онро хомӯш кунед.')) {
      return;
    }
    if (!mounted) return;
    final ok = await adminRun(context, () => _db.from('discount_codes').delete().eq('code', '${widget.row!['code']}'), ok: 'Нест шуд');
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
          child: Form(
            key: _form,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              Text(_isNew ? 'Рамзи нав' : 'Рамз ${widget.row!['code']}', style: serifStyle(26)),
              const SizedBox(height: 14),
              if (_isNew)
                Row(children: [
                  Expanded(
                    child: TextFormField(
                      controller: _code,
                      textCapitalization: TextCapitalization.characters,
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9_-]')),
                        LengthLimitingTextInputFormatter(30),
                        TextInputFormatter.withFunction((o, n) => n.copyWith(text: n.text.toUpperCase())),
                      ],
                      decoration: const InputDecoration(labelText: 'Рамз (лотинӣ)', hintText: 'NAVRUZ10'),
                      validator: (v) => RegExp(r'^[A-Z0-9_-]{3,30}$').hasMatch((v ?? '').trim().toUpperCase())
                          ? null
                          : '3–30 ҳарф/рақами лотинӣ',
                    ),
                  ),
                  IconButton(
                    tooltip: 'Рамзи тасодуфӣ',
                    onPressed: () => setState(() => _code.text = _randomCode()),
                    icon: const Icon(Icons.casino_outlined, color: C.primary),
                  ),
                ]),
              const SizedBox(height: 10),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'percent', label: Text('Фоиз %'), icon: Icon(Icons.percent_rounded)),
                  ButtonSegment(value: 'amount', label: Text('Маблағ (смн)'), icon: Icon(Icons.payments_outlined)),
                ],
                selected: {_kind},
                onSelectionChanged: (s) => setState(() => _kind = s.first),
              ),
              const SizedBox(height: 10),
              AdminField(_value, _kind == 'percent' ? 'Тахфиф, % (1–90)' : 'Тахфиф, смн', number: true, validator: (v) {
                final n = int.tryParse((v ?? '').trim()) ?? 0;
                if (n <= 0) return 'Рақам нависед';
                if (_kind == 'percent' && n > 90) return 'Ҳадди аксар 90%';
                return null;
              }),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: AdminField(_min, 'Аз маблағи', number: true, hint: 'смн, ихтиёрӣ')),
                const SizedBox(width: 10),
                Expanded(
                  child: AdminField(_max, 'Чанд бор', number: true, hint: 'беҳудуд',
                      validator: (v) => (v ?? '').trim().isNotEmpty && (int.tryParse(v!.trim()) ?? 0) <= 0 ? 'Аз 1 зиёд' : null),
                ),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: _dateBtn('Аз', _start, () => _pickDate(true), () => setState(() => _start = null))),
                const SizedBox(width: 10),
                Expanded(child: _dateBtn('То', _end, () => _pickDate(false), () => setState(() => _end = null))),
              ]),
              const SizedBox(height: 18),
              PrimaryButton(_isNew ? 'Сохтан' : 'Нигоҳ доштан', _save, busy: _busy, icon: Icons.check_rounded),
              if (!_isNew) ...[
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

  Widget _dateBtn(String label, DateTime? d, VoidCallback pick, VoidCallback clear) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: d == null ? const Icon(Icons.event_outlined) : IconButton(onPressed: clear, icon: const Icon(Icons.close_rounded)),
      ),
      child: InkWell(
        onTap: pick,
        child: Text(d == null ? 'бе сана' : adminDate(d.toIso8601String(), time: false)),
      ),
    );
  }
}
