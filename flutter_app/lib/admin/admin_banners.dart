import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../banner_kit.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'admin_widgets.dart';

SupabaseClient get _db => Supabase.instance.client;

const bannerTargets = {
  'catalog': 'Каталог',
  'new': 'Навигариҳо',
  'sale': 'Тахфифҳо',
  'cat:tshirts': 'Футболкаҳо',
  'cat:shirts': 'Куртаҳо',
  'cat:hoodies': 'Худиҳо',
  'cat:sweaters': 'Свитерҳо',
  'cat:jackets': 'Курткаҳо',
  'cat:pants': 'Шимҳо',
  'cat:accessories': 'Аксессуарҳо',
};

/// Баннери ҳозира ба мизоҷон нишон дода мешавад?
bool bannerLive(Map b) {
  if (b['status'] != 'published' || b['active'] == false) return false;
  final now = DateTime.now();
  final s = DateTime.tryParse('${b['starts_at'] ?? ''}');
  final e = DateTime.tryParse('${b['ends_at'] ?? ''}');
  return (s == null || !s.isAfter(now)) && (e == null || e.isAfter(now));
}

String bannerState(Map b) {
  if (b['status'] == 'draft') return 'лоиҳа';
  if (b['status'] == 'archived') return 'бойгонӣ';
  if (b['active'] == false) return 'хомӯш';
  final now = DateTime.now();
  final s = DateTime.tryParse('${b['starts_at'] ?? ''}');
  final e = DateTime.tryParse('${b['ends_at'] ?? ''}');
  if (s != null && s.isAfter(now)) return 'аз ${adminDate(b['starts_at'], time: false)}';
  if (e != null && !e.isAfter(now)) return 'мӯҳлат гузашт';
  return 'дар мағоза';
}

/// Баннерҳо ва ҷашнҳо: рӯйхат + галереяи шаблонҳо (Наврӯз, Рамазон, тахфифҳо…).
class AdminBanners extends StatefulWidget {
  const AdminBanners({super.key});

  @override
  State<AdminBanners> createState() => _AdminBannersState();
}

class _AdminBannersState extends State<AdminBanners> {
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
      final rows = await _db.from('banners').select().order('priority').order('created_at', ascending: false).limit(100);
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
    unawaited(context.read<Store>().sync());
  }

  Future<void> _open(Map<String, dynamic> b) async {
    final r = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => BannerEditor(row: b)));
    if (r == true && mounted) _changed();
  }

  Future<void> _gallery() async {
    final r = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const _TemplateGallery()));
    if (r == true && mounted) _changed();
  }

  @override
  Widget build(BuildContext context) {
    final live = _rows.where(bannerLive).length;
    return Scaffold(
      appBar: AppBar(title: const Text('Баннерҳо ва ҷашнҳо')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: C.primary,
        foregroundColor: C.onPrimary,
        onPressed: _gallery,
        icon: const Icon(Icons.auto_awesome_outlined),
        label: const Text('Аз шаблон'),
      ),
      body: AdminLoad(
        loading: _loading,
        error: _error,
        onRetry: _load,
        child: RefreshIndicator(
          color: C.primary,
          onRefresh: _load,
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
            Text('Ҳозир дар саҳифаи асосӣ: $live баннер. Баннерҳои шумо пеш аз баннерҳои худкор (коллексия, тахфиф, расонидан) меоянд.',
                style: TextStyle(color: C.sub, fontSize: 12)),
            const SizedBox(height: 12),
            if (_rows.isEmpty)
              const EmptyState(Icons.campaign_outlined, 'Баннер нест',
                  'Аз шаблонҳо интихоб кунед — Наврӯз, Рамазон, Мустақилият, тахфифҳои мавсимӣ…'),
            for (var i = 0; i < _rows.length; i++)
              Padding(padding: const EdgeInsets.only(bottom: 12), child: _card(_rows[i], i)),
          ]),
        ),
      ),
    );
  }

  Widget _card(Map<String, dynamic> b, int i) {
    final st = bannerState(b);
    final isLive = bannerLive(b);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Pressable(scale: 0.98, onTap: () => _open(b), child: BannerPreview(row: b, compact: true)),
      const SizedBox(height: 6),
      Row(children: [
        Pill(st, color: isLive ? C.success : C.muted, filled: isLive),
        const SizedBox(width: 6),
        Icon(Icons.visibility_outlined, size: 14, color: C.sub),
        const SizedBox(width: 3),
        Text('${asInt(b['impressions'])}', style: TextStyle(color: C.sub, fontSize: 12)),
        const SizedBox(width: 10),
        Icon(Icons.touch_app_outlined, size: 14, color: C.sub),
        const SizedBox(width: 3),
        Text('${asInt(b['clicks'])}', style: TextStyle(color: C.sub, fontSize: 12)),
        const Spacer(),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: 'Боло',
          onPressed: i == 0 ? null : () => _swap(i, i - 1),
          icon: const Icon(Icons.arrow_upward_rounded, size: 18),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: 'Поён',
          onPressed: i == _rows.length - 1 ? null : () => _swap(i, i + 1),
          icon: const Icon(Icons.arrow_downward_rounded, size: 18),
        ),
        Switch(
          value: b['status'] == 'published' && b['active'] != false,
          activeThumbColor: C.primary,
          onChanged: (v) async {
            final ok = await adminRun(
                context,
                () => _db.from('banners').update({
                      'status': v ? 'published' : 'draft',
                      'active': true,
                      'updated_at': DateTime.now().toUtc().toIso8601String(),
                    }).eq('id', asInt(b['id'])),
                ok: v ? 'Нашр шуд' : 'Ба лоиҳа гузашт');
            if (ok && mounted) _changed();
          },
        ),
      ]),
    ]);
  }

  /// Тартиб: priority-и ду баннерро иваз мекунем (ҳамеша фарқ дорад).
  Future<void> _swap(int a, int b) async {
    final ra = _rows[a], rb = _rows[b];
    final pa = a * 10 + 10, pb = b * 10 + 10;
    final ok = await adminRun(context, () async {
      // ҳамаро аз нав рақамгузорӣ мекунем, то priority-ҳои якхела мушкил насозанд
      for (var i = 0; i < _rows.length; i++) {
        final r = _rows[i];
        final want = identical(r, ra) ? pb : (identical(r, rb) ? pa : i * 10 + 10);
        if (asInt(r['priority']) != want) await _db.from('banners').update({'priority': want}).eq('id', asInt(r['id']));
      }
    });
    if (ok && mounted) _changed();
  }
}

/// Пешнамоиши баннер — ҳамон намуде, ки мизоҷ мебинад.
class BannerPreview extends StatelessWidget {
  final Map<String, dynamic> row;
  final bool compact;
  final String lang;
  const BannerPreview({super.key, required this.row, this.compact = false, this.lang = 'tg'});

  String _v(String k) {
    if (lang != 'tg') {
      final key = k == 'cta_label' ? 'cta_$lang' : '${k}_$lang';
      final v = '${row[key] ?? ''}';
      if (v.isNotEmpty) return v;
    }
    return '${row[k] ?? ''}';
  }

  @override
  Widget build(BuildContext context) {
    final g = C.tones(BannerKit.gradient('${row['style'] ?? ''}'));
    final cta = _v('cta_label');
    final art = BannerKit.artFor(row);
    if (art != null) {
      return SizedBox(
        height: compact ? 150 : 190,
        child: BannerCanvas(
          art: art,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: FractionallySizedBox(
              widthFactor: 0.66,
              alignment: Alignment.centerLeft,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                if (_v('badge').isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                        border: Border.all(color: OnArt.badge.withValues(alpha: 0.7)), borderRadius: BorderRadius.circular(6)),
                    child: Text(_v('badge').toUpperCase(),
                        maxLines: 1,
                        style: const TextStyle(fontSize: 9, letterSpacing: 1.3, color: OnArt.badge, fontWeight: FontWeight.w700)),
                  ),
                const SizedBox(height: 6),
                Text(_v('title'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: serifStyle(compact ? 22 : 26, height: 1.05, color: OnArt.title)),
                const SizedBox(height: 4),
                Text(_v('subtitle'),
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: OnArt.sub)),
                if (cta.isNotEmpty && !compact) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(color: OnArt.button, borderRadius: BorderRadius.circular(7)),
                    child: Text(cta, style: const TextStyle(color: OnArt.onButton, fontSize: 12, fontWeight: FontWeight.w800)),
                  ),
                ],
              ]),
            ),
          ),
        ),
      );
    }
    return Container(
      height: compact ? 150 : 190,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: g, begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: C.border),
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
            if (_v('badge').isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(border: Border.all(color: C.borderFocus), borderRadius: BorderRadius.circular(6)),
                child: Text(_v('badge').toUpperCase(),
                    maxLines: 1, style: TextStyle(fontSize: 9, letterSpacing: 1.3, color: C.primary, fontWeight: FontWeight.w600)),
              ),
            const SizedBox(height: 6),
            Text(_v('title'), maxLines: 2, overflow: TextOverflow.ellipsis, style: serifStyle(compact ? 22 : 26, height: 1.05)),
            const SizedBox(height: 4),
            Text(_v('subtitle'), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: C.sub)),
            if (cta.isNotEmpty && !compact) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: C.primary, borderRadius: BorderRadius.circular(7)),
                child: Text(cta, style: TextStyle(color: C.onPrimary, fontSize: 12, fontWeight: FontWeight.w700)),
              ),
            ],
          ]),
        ),
        Icon(BannerKit.icon('${row['icon'] ?? ''}'), size: compact ? 46 : 58, color: C.primary.withValues(alpha: 0.55)),
      ]),
    );
  }
}

class _TemplateGallery extends StatelessWidget {
  const _TemplateGallery();

  Future<void> _use(BuildContext context, BannerTemplate t) async {
    final d = t.suggestedDates();
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: C.surface,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(padding: const EdgeInsets.all(16), child: BannerPreview(row: t.toRow())),
          ListTile(
            leading: Icon(Icons.flash_on_rounded, color: C.primary),
            title: const Text('Ҳозир нашр кардан'),
            onTap: () => Navigator.pop(ctx, 'now'),
          ),
          if (d != null)
            ListTile(
              leading: Icon(Icons.event_available_outlined, color: C.primary),
              title: Text('Бо сана: ${adminDate(d.$1.toIso8601String(), time: false)} – ${adminDate(d.$2.toIso8601String(), time: false)}'),
              subtitle: Text('Худаш пайдо мешавад ва худаш нест мешавад', style: TextStyle(color: C.sub, fontSize: 12)),
              onTap: () => Navigator.pop(ctx, 'scheduled'),
            ),
          ListTile(
            leading: Icon(Icons.edit_note_rounded, color: C.primary),
            title: const Text('Ҳамчун лоиҳа (аввал таҳрир мекунам)'),
            onTap: () => Navigator.pop(ctx, 'draft'),
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (choice == null || !context.mounted) return;
    final row = t.toRow(publish: choice != 'draft', scheduled: choice == 'scheduled');
    row['created_by'] = _db.auth.currentUser?.id;
    final ok = await adminRun(context, () => _db.from('banners').insert(row),
        ok: choice == 'draft' ? 'Лоиҳа сохта шуд' : 'Баннер сохта шуд ✓');
    if (ok && context.mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Шаблонҳо')),
      body: BannerKit.templates.isEmpty
          ? const EmptyState(Icons.auto_awesome_outlined, 'Шаблон нест', 'Барномаро нав кунед.')
          : ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
              for (final g in BannerKit.groups) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 10),
                  child: Text(g.$2, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                ),
                for (final t in BannerKit.templates.where((t) => t.group == g.$1))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Pressable(scale: 0.98, onTap: () => _use(context, t), child: BannerPreview(row: t.toRow(), compact: true)),
                  ),
              ],
            ]),
    );
  }
}

/// Таҳрири баннер: матн бо се забон, ранг, нақш, тугма ба куҷо, санаҳо.
class BannerEditor extends StatefulWidget {
  final Map<String, dynamic> row;
  const BannerEditor({super.key, required this.row});

  @override
  State<BannerEditor> createState() => _BannerEditorState();
}

class _BannerEditorState extends State<BannerEditor> with SingleTickerProviderStateMixin {
  late final Map<String, dynamic> _r = Map.of(widget.row);
  final _c = <String, TextEditingController>{};
  late final TabController _tabs = TabController(length: 3, vsync: this)..addListener(() => setState(() {}));
  bool _busy = false;

  static const _langs = ['tg', 'ru', 'en'];
  static const _fields = [('badge', 'Тамға', 40), ('title', 'Сарлавҳа', 160), ('subtitle', 'Матн', 300), ('cta_label', 'Тугма', 40)];

  String _key(String f, String lang) => lang == 'tg' ? f : (f == 'cta_label' ? 'cta_$lang' : '${f}_$lang');

  @override
  void initState() {
    super.initState();
    for (final l in _langs) {
      for (final f in _fields) {
        final k = _key(f.$1, l);
        _c[k] = TextEditingController(text: '${_r[k] ?? ''}')..addListener(() => setState(() => _r[k] = _c[k]!.text));
      }
    }
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _pickDate(String key) async {
    final cur = DateTime.tryParse('${_r[key] ?? ''}')?.toLocal() ?? DateTime.now();
    final d = await showDatePicker(context: context, initialDate: cur, firstDate: DateTime(2024), lastDate: DateTime(2035));
    if (d == null) return;
    final v = key == 'starts_at' ? DateTime(d.year, d.month, d.day) : DateTime(d.year, d.month, d.day, 23, 59);
    setState(() => _r[key] = v.toUtc().toIso8601String());
  }

  Future<void> _save() async {
    if ('${_r['title'] ?? ''}'.trim().isEmpty) {
      toast(context, 'Сарлавҳаи тоҷикиро нависед', error: true);
      _tabs.animateTo(0);
      return;
    }
    final s = DateTime.tryParse('${_r['starts_at'] ?? ''}');
    final e = DateTime.tryParse('${_r['ends_at'] ?? ''}');
    if (s != null && e != null && !e.isAfter(s)) {
      toast(context, 'Санаи анҷом бояд пас аз оғоз бошад', error: true);
      return;
    }
    setState(() => _busy = true);
    final vals = <String, dynamic>{
      for (final l in _langs)
        for (final f in _fields) _key(f.$1, l): _c[_key(f.$1, l)]!.text.trim(),
      'style': _r['style'],
      'icon': _r['icon'],
      'target': _r['target'],
      'starts_at': _r['starts_at'],
      'ends_at': _r['ends_at'],
      'status': _r['status'],
      'active': _r['active'] != false,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    final ok = await adminRun(context, () => _db.from('banners').update(vals).eq('id', asInt(_r['id'])), ok: 'Нигоҳ дошта шуд ✓');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    if (!await confirmDialog(context, 'Баннер нест карда шавад?', 'Агар танҳо пинҳон кардан лозим бошад, онро ба лоиҳа гузаронед.')) return;
    if (!mounted) return;
    final ok = await adminRun(context, () => _db.from('banners').delete().eq('id', asInt(_r['id'])), ok: 'Нест шуд');
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final lang = _langs[_tabs.index];
    final targets = {...bannerTargets};
    if ('${_r['target'] ?? ''}'.isNotEmpty) targets.putIfAbsent('${_r['target']}', () => '${_r['target']}');
    return Scaffold(
      appBar: AppBar(
        title: const Text('Таҳрири баннер'),
        actions: [IconButton(onPressed: _delete, icon: Icon(Icons.delete_outline_rounded, color: C.danger))],
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 120), children: [
        BannerPreview(row: _r, lang: lang),
        const SizedBox(height: 12),
        TabBar(
          controller: _tabs,
          labelColor: C.primary,
          unselectedLabelColor: C.sub,
          indicatorColor: C.primary,
          tabs: const [Tab(text: 'Тоҷикӣ'), Tab(text: 'Русский'), Tab(text: 'English')],
        ),
        const SizedBox(height: 12),
        for (final f in _fields) ...[
          TextField(
            controller: _c[_key(f.$1, lang)],
            maxLength: f.$3,
            minLines: 1,
            maxLines: f.$1 == 'title' || f.$1 == 'subtitle' ? 3 : 1,
            decoration: InputDecoration(labelText: f.$2, counterText: ''),
          ),
          const SizedBox(height: 10),
        ],
        AdminSection('Намуд', [
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in BannerKit.styles.entries)
              GestureDetector(
                onTap: () => setState(() => _r['style'] = s.key),
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: C.tones(s.value)),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _r['style'] == s.key ? C.primary : C.border, width: _r['style'] == s.key ? 2 : 1),
                  ),
                ),
              ),
          ]),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final n in BannerKit.iconNames)
              IconButton(
                onPressed: () => setState(() => _r['icon'] = n),
                style: IconButton.styleFrom(
                    backgroundColor: _r['icon'] == n ? C.accentSoft : Colors.transparent,
                    side: BorderSide(color: _r['icon'] == n ? C.primary : C.border)),
                icon: Icon(BannerKit.icon(n), size: 20, color: _r['icon'] == n ? C.primary : C.sub),
              ),
          ]),
        ]),
        AdminSection('Тугма ба куҷо мебарад', [
          DropdownButtonFormField<String>(
            initialValue: targets.containsKey(_r['target']) ? '${_r['target']}' : 'catalog',
            items: [for (final t in targets.entries) DropdownMenuItem(value: t.key, child: Text(t.value))],
            onChanged: (v) => setState(() => _r['target'] = v ?? 'catalog'),
          ),
        ]),
        AdminSection('Вақти намоиш', sub: 'Бе сана — то вақте ки худатон хомӯш кунед.', [
          Row(children: [
            Expanded(child: _date('Аз', 'starts_at')),
            const SizedBox(width: 10),
            Expanded(child: _date('То', 'ends_at')),
          ]),
        ]),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _r['status'] == 'published',
          activeThumbColor: C.primary,
          title: const Text('Нашр шудааст'),
          subtitle: Text('Хомӯш — лоиҳа, мизоҷон намебинанд', style: TextStyle(color: C.sub, fontSize: 12)),
          onChanged: (v) => setState(() {
            _r['status'] = v ? 'published' : 'draft';
            _r['active'] = true;
          }),
        ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
          child: PrimaryButton('Нигоҳ доштан', _save, busy: _busy, icon: Icons.check_rounded),
        ),
      ),
    );
  }

  Widget _date(String label, String key) {
    final v = _r[key];
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: v == null
            ? const Icon(Icons.event_outlined)
            : IconButton(onPressed: () => setState(() => _r[key] = null), icon: const Icon(Icons.close_rounded)),
      ),
      child: InkWell(onTap: () => _pickDate(key), child: Text(v == null ? 'бе сана' : adminDate(v, time: false))),
    );
  }
}
