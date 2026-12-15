import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'admin_widgets.dart';

SupabaseClient get _db => Supabase.instance.client;

const garments = {
  'tshirt': 'Футболка',
  'shirt': 'Курта',
  'hoodie': 'Худи',
  'sweater': 'Свитер',
  'jacket': 'Куртка',
  'pants': 'Шим',
  'cap': 'Кепка',
};
const sizePresets = {
  'Либос': ['XS', 'S', 'M', 'L', 'XL', 'XXL', '3XL'],
  'Шим': ['28', '30', '32', '34', '36', '38'],
  'Як андоза': ['One size'],
};
const tagNames = {'new': 'Нав', 'hit': 'Хит', 'sale': 'Тахфиф'};

/// Рӯйхати ҳамаи маҳсулот (ҳам фаъол, ҳам пинҳон).
class AdminProducts extends StatefulWidget {
  const AdminProducts({super.key});

  @override
  State<AdminProducts> createState() => _AdminProductsState();
}

class _AdminProductsState extends State<AdminProducts> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String? _error;
  String _q = '';
  String _filter = 'all';
  Map<String, int> _stock = {}; // ҳамагӣ дона барои ҳар маҳсулот

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await Future.wait<List<Map<String, dynamic>>>([
        _db.from('products').select().order('sort').order('name'),
        _db.from('product_variants').select('product_id,stock').limit(10000),
      ]);
      final rows = res[0];
      final stock = <String, int>{};
      for (final v in res[1]) {
        stock['${v['product_id']}'] = (stock['${v['product_id']}'] ?? 0) + asInt(v['stock']).clamp(0, 1 << 20);
      }
      if (!mounted) return;
      setState(() {
        _stock = stock;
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

  Future<void> _open([String? id]) async {
    final changed = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => ProductEditor(id: id)));
    if (changed == true) {
      await _load();
      if (mounted) unawaited(context.read<Store>().sync()); // витрина дар ҳамин телефон фавран нав мешавад
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final list = _rows.where((r) {
      if (_filter == 'active' && r['active'] == false) return false;
      if (_filter == 'hidden' && r['active'] != false) return false;
      if (_filter == 'out' && (_stock['${r['id']}'] ?? 0) > 0) return false;
      if (q.isEmpty) return true;
      return '${r['name']} ${r['id']} ${r['name_ru']} ${r['name_en']}'.toLowerCase().contains(q);
    }).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Маҳсулот')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: C.primary,
        foregroundColor: C.onPrimary,
        onPressed: () => _open(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Нав'),
      ),
      body: AdminLoad(
        loading: _loading,
        error: _error,
        onRetry: _load,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
            child: TextField(
              onChanged: (v) => setState(() => _q = v),
              decoration: const InputDecoration(hintText: 'Ҷустуҷӯи маҳсулот', prefixIcon: Icon(Icons.search_rounded)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    for (final f in const [('all', 'Ҳама'), ('active', 'Дар мағоза'), ('hidden', 'Пинҳон'), ('out', 'Тамом шуд')])
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: ChoiceChip(
                            label: Text(f.$2), selected: _filter == f.$1, onSelected: (_) => setState(() => _filter = f.$1)),
                      ),
                  ]),
                ),
              ),
              const SizedBox(width: 8),
              Text('${list.length}', style: const TextStyle(color: C.sub)),
              const SizedBox(width: 6),
            ]),
          ),
          Expanded(
            child: RefreshIndicator(
              color: C.primary,
              onRefresh: _load,
              child: list.isEmpty
                  ? ListView(children: const [
                      SizedBox(height: 60),
                      EmptyState(Icons.checkroom, 'Маҳсулот нест', 'Бо тугмаи «Нав» маҳсулот илова кунед.'),
                    ])
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                      itemCount: list.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, i) => FadeIn(index: i, child: _row(list[i])),
                    ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _row(Map<String, dynamic> r) {
    final active = r['active'] != false;
    final img = '${r['image_url'] ?? ''}'.trim();
    final colors = toList(r['colors']);
    final local = 'assets/products/${r['garment'] ?? 'tshirt'}_${colors.isEmpty ? 'black' : colors.first}.jpg';
    return Pressable(
      scale: 0.98,
      onTap: () => _open('${r['id']}'),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.border)),
        child: Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: 58,
              height: 58,
              child: Opacity(opacity: active ? 1 : 0.45, child: ProductImage(img.isNotEmpty ? img : local)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${r['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text('${Catalog.categoryName('${r['category']}')} · ${colors.length} ранг · ${toList(r['sizes']).length} андоза',
                  style: const TextStyle(color: C.sub, fontSize: 12)),
              const SizedBox(height: 4),
              Row(children: [
                Text(money(asInt(r['price'])), style: const TextStyle(color: C.primary, fontWeight: FontWeight.w700)),
                if (asInt(r['old_price']) > 0) ...[
                  const SizedBox(width: 6),
                  Text(money(asInt(r['old_price'])),
                      style: const TextStyle(color: C.muted, fontSize: 12, decoration: TextDecoration.lineThrough)),
                ],
                const Spacer(),
                if (!active) ...[const Pill('пинҳон', color: C.muted), const SizedBox(width: 6)],
                Builder(builder: (_) {
                  final n = _stock['${r['id']}'] ?? 0;
                  return n <= 0
                      ? const Pill('тамом', color: C.danger, filled: true)
                      : Pill('$n дона', color: n <= 5 ? const Color(0xFFD9B26F) : C.sub);
                }),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Илова / таҳрири маҳсулот: матн бо се забон, нарх, рангҳо, андозаҳо, акс ва анбор.
class ProductEditor extends StatefulWidget {
  final String? id;
  const ProductEditor({super.key, this.id});

  @override
  State<ProductEditor> createState() => _ProductEditorState();
}

class _ProductEditorState extends State<ProductEditor> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _nameRu = TextEditingController();
  final _nameEn = TextEditingController();
  final _desc = TextEditingController();
  final _descRu = TextEditingController();
  final _descEn = TextEditingController();
  final _price = TextEditingController();
  final _old = TextEditingController();
  final _sort = TextEditingController(text: '100');
  final _customSize = TextEditingController();
  String _category = 'tshirts';
  String _garment = 'tshirt';
  List<String> _colors = ['black'];
  List<String> _sizes = ['S', 'M', 'L', 'XL'];
  List<String> _tags = [];
  bool _active = true;
  String _image = '';
  List<String> _images = []; // аксҳои иловагӣ (галерея дар саҳифаи маҳсулот)
  Map<String, dynamic> _row = {};
  final Map<String, TextEditingController> _stock = {};
  bool _loading = false;
  bool _saving = false;
  bool _uploading = false;
  int _uploadDone = 0, _uploadTotal = 0;
  final _video = TextEditingController();
  bool _dirty = false;
  String? _error;

  bool get _isNew => widget.id == null;

  @override
  void initState() {
    super.initState();
    if (!_isNew) {
      _loading = true;
      _load();
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _nameRu, _nameEn, _desc, _descRu, _descEn, _price, _old, _sort, _customSize, _video, ..._stock.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final res = await Future.wait<dynamic>([
        _db.from('products').select().eq('id', widget.id!).single(),
        _db.from('product_variants').select('color,size,stock').eq('product_id', widget.id!),
      ]);
      final r = Map<String, dynamic>.from(res[0] as Map);
      if (!mounted) return;
      setState(() {
        _row = r;
        _name.text = '${r['name'] ?? ''}';
        _nameRu.text = '${r['name_ru'] ?? ''}';
        _nameEn.text = '${r['name_en'] ?? ''}';
        _desc.text = '${r['description'] ?? ''}';
        _descRu.text = '${r['description_ru'] ?? ''}';
        _descEn.text = '${r['description_en'] ?? ''}';
        _price.text = '${asInt(r['price'])}';
        _old.text = asInt(r['old_price']) > 0 ? '${asInt(r['old_price'])}' : '';
        _sort.text = '${asInt(r['sort'], 100)}';
        _category = '${r['category'] ?? 'tshirts'}';
        _garment = garments.containsKey(r['garment']) ? '${r['garment']}' : 'tshirt';
        _colors = toList(r['colors']).where(Catalog.colors.containsKey).toList();
        _sizes = toList(r['sizes']);
        _tags = toList(r['tags']);
        _active = r['active'] != false;
        _image = '${r['image_url'] ?? ''}'.trim();
        _images = toList(r['images']);
        _video.text = '${r['video_url'] ?? ''}';
        for (final v in (res[1] as List)) {
          final m = v as Map;
          _ctrl('${m['color']}|${m['size']}').text = '${asInt(m['stock'])}';
        }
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

  TextEditingController _ctrl(String key) => _stock.putIfAbsent(key, () => TextEditingController(text: '0'));

  void _touch() {
    if (!_dirty) setState(() => _dirty = true);
  }

  /// Якчанд аксро якбора интихоб мекунад. main: true — аввалин акси асосӣ мешавад (агар набошад),
  /// боқимонда ба галерея; false — ҳама ба галерея.
  Future<void> _pickImage({bool main = true}) async {
    List<XFile> files;
    try {
      files = await ImagePicker().pickMultiImage(maxWidth: 1600, maxHeight: 1600, imageQuality: 85, limit: 10);
    } catch (_) {
      files = [];
    }
    if (files.isEmpty || !mounted) return;
    setState(() {
      _uploading = true;
      _uploadDone = 0;
      _uploadTotal = files.length;
    });
    final urls = <String>[];
    for (final file in files) {
      try {
        final bytes = await file.readAsBytes();
        if (bytes.length > 8 * 1024 * 1024) throw Exception('Акс аз 8 МБ калон аст: ${file.name}');
        final name = file.name.toLowerCase();
        final ext = name.endsWith('.png') ? 'png' : (name.endsWith('.webp') ? 'webp' : 'jpg');
        final path = '${DateTime.now().millisecondsSinceEpoch}-${urls.length}-${slugify(_name.text)}.$ext';
        await _db.storage.from('products').uploadBinary(path, bytes,
            fileOptions: FileOptions(contentType: ext == 'jpg' ? 'image/jpeg' : 'image/$ext', upsert: true));
        urls.add(_db.storage.from('products').getPublicUrl(path));
      } catch (e) {
        if (mounted) toast(context, adminError(e), error: true);
      }
      if (mounted) setState(() => _uploadDone++);
    }
    if (!mounted) return;
    setState(() {
      _uploading = false;
      if (urls.isNotEmpty) {
        if (main && _image.isEmpty) {
          _image = urls.removeAt(0);
        } else if (main && urls.length == 1 && _images.isEmpty) {
          _image = urls.removeAt(0); // як акс — ивази акси асосӣ
        }
        _images = [..._images, ...urls];
        _dirty = true;
      }
    });
    if (urls.isNotEmpty || _image.isNotEmpty) toast(context, 'Аксҳо бор шуданд ✓');
  }


  Future<void> _save() async {
    // санҷиши мустақим: майдонҳое, ки дар экран нестанд, аз ҷониби Form санҷида намешаванд
    _form.currentState?.validate();
    if (_name.text.trim().length < 2) {
      toast(context, 'Номи маҳсулотро нависед', error: true);
      return;
    }
    final price = int.tryParse(_price.text.trim()) ?? 0;
    if (price <= 0 || price > 1000000) {
      toast(context, 'Нархро дуруст нависед (1 – 1 000 000 смн)', error: true);
      return;
    }
    if (_colors.isEmpty || _sizes.isEmpty) {
      toast(context, 'Ақаллан як ранг ва як андоза интихоб кунед', error: true);
      return;
    }
    final v = _video.text.trim();
    if (v.isNotEmpty && !RegExp(r'^https?://\S+$').hasMatch(v)) {
      toast(context, 'Пайванди видео бояд бо https:// сар шавад', error: true);
      return;
    }
    final old = int.tryParse(_old.text.trim()) ?? 0;
    if (old > 0 && old <= price) {
      toast(context, 'Нархи кӯҳна бояд аз нархи нав калон бошад', error: true);
      return;
    }
    setState(() => _saving = true);
    final id = _isNew ? slugify(_nameEn.text.trim().isNotEmpty ? _nameEn.text : _name.text) : widget.id!;
    final row = {
      'id': id,
      'name': _name.text.trim(),
      'name_ru': _nameRu.text.trim(),
      'name_en': _nameEn.text.trim(),
      'description': _desc.text.trim(),
      'description_ru': _descRu.text.trim(),
      'description_en': _descEn.text.trim(),
      'category': _category,
      'garment': _garment,
      'price': price,
      'old_price': old > 0 ? old : null,
      'colors': _colors,
      'sizes': _sizes,
      'tags': _tags,
      'image_url': _image,
      'images': _images,
      'video_url': _video.text.trim(),
      'active': _active,
      'sort': int.tryParse(_sort.text.trim()) ?? 100,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    final items = [
      for (final c in _colors)
        for (final z in _sizes) {'color': c, 'size': z, 'stock': (int.tryParse(_ctrl('$c|$z').text.trim()) ?? 0).clamp(0, 100000)},
    ];
    final ok = await adminRun(context, () async {
      await _db.from('products').upsert(row);
      await _db.rpc('admin_save_variants', params: {'p_product': id, 'p_items': items});
    }, ok: _isNew ? 'Маҳсулот илова шуд ✓' : 'Нигоҳ дошта шуд ✓');
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    if (!await confirmDialog(context, 'Маҳсулот нест карда шавад?',
        'Ин амал бозгашт надорад. Фармоишҳои кӯҳна нусхаи худро нигоҳ медоранд. Агар танҳо пинҳон кардан лозим бошад, «Дар мағоза»-ро хомӯш кунед.')) {
      return;
    }
    if (!mounted) return;
    final ok = await adminRun(context, () => _db.from('products').delete().eq('id', widget.id!), ok: 'Нест шуд');
    if (ok && mounted) Navigator.pop(context, true);
  }

  Future<bool> _confirmLeave() async {
    if (!_dirty) return true;
    return confirmDialog(context, 'Тағйирот нигоҳ дошта нашудааст', 'Бе нигоҳ доштан баромадан?', yes: 'Баромадан');
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave() && context.mounted) Navigator.pop(context, false);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isNew ? 'Маҳсулоти нав' : 'Таҳрири маҳсулот'),
          actions: [
            if (!_isNew)
              IconButton(onPressed: _delete, tooltip: 'Нест кардан', icon: const Icon(Icons.delete_outline_rounded, color: C.danger)),
          ],
        ),
        body: _loading || _error != null
            ? AdminLoad(loading: _loading, error: _error, onRetry: _load, child: const SizedBox())
            : Form(
                key: _form,
                onChanged: _touch,
                child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 120), children: [
                  _imageBox(),
                  const SizedBox(height: 12),
                  _gallery(),
                  const SizedBox(height: 18),
                  AdminSection('Ном', [
                    AdminField(_name, 'Ном (тоҷикӣ) *', icon: Icons.title_rounded,
                        validator: (v) => (v ?? '').trim().length < 2 ? 'Номро нависед' : null),
                    AdminField(_nameRu, 'Название (русский)'),
                    AdminField(_nameEn, 'Name (English)'),
                  ]),
                  AdminSection('Нарх', [
                    Row(children: [
                      Expanded(
                        child: AdminField(_price, 'Нарх (смн) *', number: true,
                            validator: (v) => (int.tryParse((v ?? '').trim()) ?? 0) <= 0 ? 'Нархро нависед' : null),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: AdminField(_old, 'Нархи кӯҳна', number: true, hint: 'барои тахфиф')),
                    ]),
                  ]),
                  AdminSection('Навъ', [
                    DropdownButtonFormField<String>(
                      initialValue: Catalog.categories.any((c) => c.id == _category) ? _category : null,
                      decoration: const InputDecoration(labelText: 'Категория'),
                      items: [
                        for (final c in Catalog.categories.where((c) => c.id != 'all'))
                          DropdownMenuItem(value: c.id, child: Text(c.name)),
                      ],
                      onChanged: (v) => setState(() {
                        _category = v ?? _category;
                        _dirty = true;
                      }),
                    ),
                    DropdownButtonFormField<String>(
                      initialValue: _garment,
                      decoration: const InputDecoration(labelText: 'Расми пешфарз (агар акс набошад)'),
                      items: [for (final g in garments.entries) DropdownMenuItem(value: g.key, child: Text(g.value))],
                      onChanged: (v) => setState(() {
                        _garment = v ?? _garment;
                        _dirty = true;
                      }),
                    ),
                  ]),
                  AdminSection('Рангҳо', [_colorChips()]),
                  AdminSection('Андозаҳо', [_sizeChips()]),
                  AdminSection('Анбор', sub: 'Чанд дона аз ҳар ранг ва андоза ҳаст. 0 — «тамом шуд».', [_stockGrid()]),
                  AdminSection('Видео', sub: 'Пайванди видеои ҳамин маҳсулот дар Instagram, TikTok ё YouTube — харидор онро мебинад.', [
                    AdminField(_video, 'Пайванди видео', icon: Icons.play_circle_outline, hint: 'https://www.instagram.com/reel/…'),
                  ]),
                  AdminSection('Тасвир', [
                    AdminField(_desc, 'Тасвир (тоҷикӣ)', multiline: true),
                    AdminField(_descRu, 'Описание (русский)', multiline: true),
                    AdminField(_descEn, 'Description (English)', multiline: true),
                  ]),
                  AdminSection('Нишонҳо ва намоиш', [
                    Wrap(spacing: 8, children: [
                      for (final t in tagNames.entries)
                        FilterChip(
                          label: Text(t.value),
                          selected: _tags.contains(t.key),
                          onSelected: (on) => setState(() {
                            on ? _tags.add(t.key) : _tags.remove(t.key);
                            _dirty = true;
                          }),
                        ),
                    ]),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _active,
                      activeThumbColor: C.primary,
                      title: const Text('Дар мағоза нишон додан'),
                      subtitle: const Text('Хомӯш — маҳсулот пинҳон мешавад, аммо нест намешавад',
                          style: TextStyle(color: C.sub, fontSize: 12)),
                      onChanged: (v) => setState(() {
                        _active = v;
                        _dirty = true;
                      }),
                    ),
                    AdminField(_sort, 'Тартиб (рақами хурд — аввал)', number: true),
                  ]),
                  if (!_isNew)
                    Text('ID: ${_row['id']}', style: const TextStyle(color: C.muted, fontSize: 11)),
                ]),
              ),
        bottomNavigationBar: _loading || _error != null
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                  child: PrimaryButton(_isNew ? 'Илова кардан' : 'Нигоҳ доштан', _save, busy: _saving, icon: Icons.check_rounded),
                ),
              ),
      ),
    );
  }

  Widget _imageBox() {
    final local = 'assets/products/${_garment}_${_colors.isEmpty ? 'black' : _colors.first}.jpg';
    return Row(children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(width: 110, height: 130, child: ProductImage(_image.isNotEmpty ? _image : local)),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(_image.isEmpty ? 'Акс нест — расми пешфарз нишон дода мешавад' : 'Акси худатон',
              style: const TextStyle(color: C.sub, fontSize: 12)),
          const SizedBox(height: 10),
          GhostButton(_uploading ? 'Бор мешавад $_uploadDone / $_uploadTotal…' : 'Интихоби аксҳо',
              _uploading ? null : () => _pickImage(), icon: Icons.photo_library_outlined),
          const SizedBox(height: 4),
          const Text('Якчанд аксро якбора интихоб кардан мумкин аст', style: TextStyle(color: C.muted, fontSize: 11)),
          if (_image.isNotEmpty)
            TextButton(
              onPressed: () => setState(() {
                _image = '';
                _dirty = true;
              }),
              child: const Text('Хориҷ кардани акс', style: TextStyle(color: C.danger)),
            ),
        ]),
      ),
    ]);
  }

  Widget _gallery() {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Аксҳои иловагӣ (мизоҷ варақ мезанад)', style: TextStyle(color: C.sub, fontSize: 12)),
      const SizedBox(height: 8),
      SizedBox(
        height: 84,
        child: ReorderableListView(
          scrollDirection: Axis.horizontal,
          buildDefaultDragHandles: true,
          onReorderItem: (a, b) => setState(() {
            final x = _images.removeAt(a);
            _images.insert(b, x);
            _dirty = true;
          }),
          footer: Padding(
            padding: const EdgeInsets.only(left: 4),
            child: InkWell(
              onTap: _uploading ? null : () => _pickImage(main: false),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                width: 74,
                height: 84,
                decoration: BoxDecoration(border: Border.all(color: C.borderFocus), borderRadius: BorderRadius.circular(10)),
                child: Icon(_uploading ? Icons.hourglass_top_rounded : Icons.add_photo_alternate_outlined, color: C.primary),
              ),
            ),
          ),
          children: [
            for (var i = 0; i < _images.length; i++)
              Padding(
                key: ValueKey('img-$i-${_images[i]}'),
                padding: const EdgeInsets.only(right: 8),
                child: Stack(children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(width: 74, height: 84, child: ProductImage(_images[i])),
                  ),
                  Positioned(
                    top: 2,
                    right: 2,
                    child: GestureDetector(
                      onTap: () => setState(() {
                        _images = [..._images]..removeAt(i);
                        _dirty = true;
                      }),
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                        child: const Icon(Icons.close_rounded, size: 14, color: Colors.white),
                      ),
                    ),
                  ),
                ]),
              ),
          ],
        ),
      ),
    ]);
  }

  Widget _colorChips() {
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final e in Catalog.colors.entries)
        FilterChip(
          avatar: CircleAvatar(backgroundColor: hexColor(e.value.hex), radius: 8),
          label: Text(e.value.name),
          selected: _colors.contains(e.key),
          onSelected: (on) => setState(() {
            on ? _colors.add(e.key) : _colors.remove(e.key);
            _dirty = true;
          }),
        ),
    ]);
  }

  Widget _sizeChips() {
    final all = {...sizePresets.values.expand((e) => e), ..._sizes}.toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (final p in sizePresets.entries)
          ActionChip(
            label: Text('+ ${p.key}'),
            onPressed: () => setState(() {
              _sizes = List.of(p.value);
              _dirty = true;
            }),
          ),
      ]),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final z in all)
          FilterChip(
            label: Text(z),
            selected: _sizes.contains(z),
            onSelected: (on) => setState(() {
              on ? _sizes.add(z) : _sizes.remove(z);
              _dirty = true;
            }),
          ),
      ]),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: AdminField(_customSize, 'Андозаи дигар (масалан 44)')),
        IconButton(
          onPressed: () {
            final z = _customSize.text.trim();
            if (z.isEmpty || z.length > 12 || _sizes.contains(z)) return;
            setState(() {
              _sizes.add(z);
              _customSize.clear();
              _dirty = true;
            });
          },
          icon: const Icon(Icons.add_circle_outline, color: C.primary),
        ),
      ]),
    ]);
  }

  Widget _stockGrid() {
    if (_colors.isEmpty || _sizes.isEmpty) {
      return const Text('Аввал ранг ва андоза интихоб кунед.', style: TextStyle(color: C.sub));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      StockTable(
        colors: _colors,
        sizes: _sizes,
        ctrl: _ctrl,
        colorName: Catalog.colorName,
        colorOf: (c) => hexColor(Catalog.colors[c]?.hex ?? '#888888'),
        onChanged: () => setState(() => _dirty = true),
        onFillColor: (c) async {
          final v = await _askNumber('Ҳамаи андозаҳои «${Catalog.colorName(c)}»');
          if (v == null) return;
          setState(() {
            for (final z in _sizes) {
              _ctrl('$c|$z').text = '$v';
            }
            _dirty = true;
          });
        },
      ),
      const SizedBox(height: 6),
      const Text('Ба номи ранг ламс кунед — ҳамаи андозаҳоро якбора пур мекунад.',
          style: TextStyle(color: C.muted, fontSize: 11)),
    ]);
  }

  Future<int?> _askNumber(String title) async {
    final c = TextEditingController();
    final r = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: C.surface,
        title: Text(title, style: const TextStyle(fontSize: 16)),
        content: AdminField(c, 'Миқдор', number: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Бекор')),
          FilledButton(onPressed: () => Navigator.pop(ctx, int.tryParse(c.text.trim())), child: const Text('Гузоштан')),
        ],
      ),
    );
    c.dispose();
    return r?.clamp(0, 100000);
  }
}
