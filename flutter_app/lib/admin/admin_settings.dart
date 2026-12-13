import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'admin_widgets.dart';

SupabaseClient get _db => Supabase.instance.client;

/// (калид, номи майдон, иконка, бисёрсатр, рақам/телефон, нишон додан/пинҳон)
const _contact = [
  ('whatsapp', 'WhatsApp (рақам бо 992, масалан 992901234567)', Icons.chat_outlined, true),
  ('phone', 'Телефон барои занг', Icons.phone_outlined, true),
  ('telegram', 'Telegram (номи корбар бе @)', Icons.send_outlined, true),
  ('instagram', 'Instagram (номи саҳифа бе @)', Icons.camera_alt_outlined, true),
  ('email', 'Почтаи электронӣ', Icons.alternate_email, true),
  ('website', 'Сайт (https://…)', Icons.language, true),
  ('address', 'Суроғаи мағоза', Icons.place_outlined, true),
  ('work_hours', 'Вақти корӣ', Icons.schedule, false),
];
const _hero = [
  ('hero_badge', 'Тамға (масалан, КОЛЛЕКСИЯИ ЗИМИСТОН)', false),
  ('hero_title', 'Сарлавҳа (сатри нав — Enter)', true),
  ('hero_subtitle', 'Матн', true),
  ('about_text', 'Дар бораи мо', true),
];

/// Маълумоти мағоза: тамос, баннери асосӣ, «дар бораи мо». Пас аз нигоҳ доштан дар ҳамаи телефонҳо нав мешавад.
class AdminSettings extends StatefulWidget {
  const AdminSettings({super.key});

  @override
  State<AdminSettings> createState() => _AdminSettingsState();
}

class _AdminSettingsState extends State<AdminSettings> {
  final _c = <String, TextEditingController>{};
  final _enabled = <String, bool>{};
  Map<String, dynamic> _orig = {};
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    for (final f in _contact) {
      _c[f.$1] = TextEditingController();
    }
    for (final f in _hero) {
      _c[f.$1] = TextEditingController();
    }
    _load();
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rows = await _db.from('settings').select('key,value');
      if (!mounted) return;
      final m = {for (final r in rows) '${r['key']}': r['value']};
      setState(() {
        _orig = m;
        for (final e in _c.entries) {
          e.value.text = m[e.key] is String ? m[e.key] as String : '${m[e.key] ?? ''}';
        }
        for (final f in _contact.where((f) => f.$4)) {
          _enabled[f.$1] = m['${f.$1}_enabled'] != false;
        }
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

  String _clean(String k, String v) {
    v = v.trim();
    if (k == 'whatsapp') return v.replaceAll(RegExp(r'\D'), '');
    if (k == 'telegram' || k == 'instagram') return v.replaceFirst(RegExp(r'^@'), '').trim();
    return v;
  }

  Future<void> _save() async {
    final rows = <Map<String, dynamic>>[];
    for (final e in _c.entries) {
      final v = _clean(e.key, e.value.text);
      if (v != '${_orig[e.key] ?? ''}') rows.add({'key': e.key, 'value': v});
    }
    for (final e in _enabled.entries) {
      if (e.value != (_orig['${e.key}_enabled'] != false)) rows.add({'key': '${e.key}_enabled', 'value': e.value});
    }
    if (rows.isEmpty) {
      toast(context, 'Тағйирот нест');
      return;
    }
    setState(() => _busy = true);
    final ok = await adminRun(context, () => _db.from('settings').upsert(rows), ok: 'Нигоҳ дошта шуд ✓ — дар ҳамаи телефонҳо нав мешавад');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      await _load();
      if (mounted) unawaited(context.read<Store>().sync());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Маълумоти мағоза')),
      body: AdminLoad(
        loading: _loading,
        error: _error,
        onRetry: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 120), children: [
          AdminSection('Тамос', sub: 'Мизоҷон инҳоро дар «Тамос бо мо» мебинанд. Тугма — нишон додан ё пинҳон кардан.', [
            for (final f in _contact)
              Row(children: [
                Expanded(
                  child: AdminField(_c[f.$1]!, f.$2, icon: f.$3,
                      number: false, hint: f.$1 == 'whatsapp' ? '992901234567' : null),
                ),
                if (f.$4)
                  Switch(
                    value: _enabled[f.$1] ?? true,
                    activeThumbColor: C.primary,
                    onChanged: (v) => setState(() => _enabled[f.$1] = v),
                  ),
              ]),
          ]),
          AdminSection('Баннери саҳифаи асосӣ', [
            for (final f in _hero) AdminField(_c[f.$1]!, f.$2, multiline: f.$3),
          ]),
        ]),
      ),
      bottomNavigationBar: _loading || _error != null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                child: PrimaryButton('Нигоҳ доштан', _save, busy: _busy, icon: Icons.save_outlined),
              ),
            ),
    );
  }
}
