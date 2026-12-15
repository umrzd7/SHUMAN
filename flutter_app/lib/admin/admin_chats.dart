import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import 'package:provider/provider.dart';

import '../models.dart';
import '../screens/chat.dart' show ChatPhoto;
import '../store.dart';
import 'admin_home.dart' show isAdminRole;
import '../theme.dart';
import '../widgets.dart';
import 'admin_widgets.dart';

SupabaseClient get _db => Supabase.instance.client;

/// Чатҳо бо мизоҷон: рӯйхат (нохондаҳо болотар) ва суҳбат. Паёмҳои нав фавран (Realtime).
class AdminChats extends StatefulWidget {
  const AdminChats({super.key});

  @override
  State<AdminChats> createState() => _AdminChatsState();
}

class _AdminChatsState extends State<AdminChats> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String? _error;
  bool _showClosed = false;
  RealtimeChannel? _live;
  final _debounce = Debounce(const Duration(milliseconds: 600));

  @override
  void initState() {
    super.initState();
    _load();
    _live = adminLive('inbox', 'messages', () => _debounce(_load));
  }

  @override
  void dispose() {
    adminUnlive(_live);
    _debounce.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rows = await _db.rpc('chat_inbox') as List;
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
          if (_rows.isEmpty) _error = adminError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _rows.where((r) => _showClosed || r['status'] != 'closed').toList()
      ..sort((a, b) {
        final u = (asInt(b['staff_unread']) > 0 ? 1 : 0).compareTo(asInt(a['staff_unread']) > 0 ? 1 : 0);
        return u != 0 ? u : '${b['last_message_at']}'.compareTo('${a['last_message_at']}');
      });
    return Scaffold(
      appBar: AppBar(title: const Text('Чатҳо')),
      body: AdminLoad(
        loading: _loading,
        error: _error,
        onRetry: _load,
        child: Column(children: [
          SwitchListTile(
            dense: true,
            value: _showClosed,
            activeThumbColor: C.primary,
            title: const Text('Суҳбатҳои пӯшидаро ҳам нишон додан'),
            onChanged: (v) => setState(() => _showClosed = v),
          ),
          Expanded(
            child: RefreshIndicator(
              color: C.primary,
              onRefresh: _load,
              child: list.isEmpty
                  ? ListView(children: const [
                      SizedBox(height: 60),
                      EmptyState(Icons.chat_bubble_outline_rounded, 'Паём нест', 'Вақте мизоҷ менависад, суҳбат дар ин ҷо пайдо мешавад.'),
                    ])
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
                      itemCount: list.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, i) => _row(list[i]),
                    ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _row(Map<String, dynamic> r) {
    final unread = asInt(r['staff_unread']);
    final name = '${r['customer_name'] ?? ''}'.trim();
    final last = '${r['last_body'] ?? ''}'.trim();
    return Pressable(
      scale: 0.98,
      onTap: () async {
        await Navigator.push(context, MaterialPageRoute(builder: (_) => AdminThread(conv: r)));
        _load();
      },
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: unread > 0 ? C.accentSoft : C.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: unread > 0 ? C.borderFocus : C.border),
        ),
        child: Row(children: [
          CircleAvatar(backgroundColor: C.surface2, child: Icon(Icons.person_outline, color: unread > 0 ? C.primary : C.sub)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: Text(name.isEmpty ? '${r['customer_email'] ?? ''}' : name,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
                Text(adminDate(r['last_message_at']), style: TextStyle(color: C.muted, fontSize: 11)),
              ]),
              const SizedBox(height: 2),
              Row(children: [
                Expanded(
                  child: Text(last.isEmpty ? '📷 Акс' : last,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: C.sub, fontSize: 13)),
                ),
                if (r['status'] == 'closed') Pill('пӯшида', color: C.muted),
                if (unread > 0)
                  Container(
                    margin: const EdgeInsets.only(left: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(color: C.primary, borderRadius: BorderRadius.circular(10)),
                    child: Text('$unread', style: TextStyle(color: C.onPrimary, fontSize: 11, fontWeight: FontWeight.w800)),
                  ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Як суҳбат аз номи мағоза.
class AdminThread extends StatefulWidget {
  final Map<String, dynamic> conv;
  const AdminThread({super.key, required this.conv});

  @override
  State<AdminThread> createState() => _AdminThreadState();
}

class _AdminThreadState extends State<AdminThread> {
  List<Map<String, dynamic>> _msgs = [];
  String _sig = '';
  final _box = TextEditingController();
  final _scroll = ScrollController();
  RealtimeChannel? _live;
  Timer? _poll;
  bool _sending = false;
  bool _loading = true;
  late String _status = '${widget.conv['status'] ?? 'open'}';
  final _focus = FocusNode();
  List<String> _templates = defaultChatTemplates;

  int get _id => asInt(widget.conv['id']);

  @override
  void initState() {
    super.initState();
    _pull();
    _loadTemplates();
    if (!adminRealtimeEnabled) return;
    _live = _db
        .channel('admin-thread-$_id-${DateTime.now().microsecondsSinceEpoch}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'conversation_id', value: _id),
          callback: (_) => unawaited(_pull()),
        )
        .subscribe();
    _poll = Timer.periodic(const Duration(seconds: 20), (_) => _pull());
  }

  @override
  void dispose() {
    _poll?.cancel();
    adminUnlive(_live);
    _box.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadTemplates() async {
    try {
      final rows = await _db.from('settings').select('value').eq('key', 'chat_templates');
      final v = rows.isEmpty ? null : rows.first['value'];
      if (v is List && mounted) {
        final list = v.map((e) => '$e'.trim()).where((e) => e.isNotEmpty).toList();
        if (list.isNotEmpty) setState(() => _templates = list);
      }
    } catch (_) {}
  }

  /// Шаблон ба майдони ҷавоб илова мешавад (на фавран фиристода) — корманд метавонад таҳрир кунад.
  void _useTemplate(String t) {
    final cur = _box.text.trimRight();
    _box.text = cur.isEmpty ? t : '$cur $t';
    _box.selection = TextSelection.collapsed(offset: _box.text.length);
    _focus.requestFocus();
  }

  Future<void> _editTemplates() async {
    final c = TextEditingController(text: _templates.join('\n'));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: C.surface,
        title: const Text('Шаблонҳои ҷавоб', style: TextStyle(fontWeight: FontWeight.w800)),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Ҳар сатр — як шаблон. Барои ҳамаи кормандон.', style: TextStyle(fontSize: 12, color: C.sub)),
            const SizedBox(height: 10),
            TextField(controller: c, minLines: 6, maxLines: 12, decoration: const InputDecoration()),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Бекор', style: TextStyle(color: C.sub))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Нигоҳ доштан')),
        ],
      ),
    );
    final lines = c.text.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).take(30).toList();
    c.dispose();
    if (ok != true || !mounted) return;
    final saved = await adminRun(
        context, () => _db.from('settings').upsert({'key': 'chat_templates', 'value': lines}),
        ok: 'Шаблонҳо нигоҳ дошта шуданд');
    if (saved && mounted) setState(() => _templates = lines.isEmpty ? defaultChatTemplates : lines);
  }

  Future<void> _pull() async {
    try {
      final rows = (await _db
              .from('messages')
              .select('id,sender_kind,body,image_url,created_at,read_at')
              .eq('conversation_id', _id)
              .order('id', ascending: false)
              .limit(300))
          .reversed
          .toList();
      if (!mounted) return;
      final sig = rows.map((r) => '${r['id']}:${r['read_at'] ?? ''}').join(',');
      if (sig == _sig && !_loading) return;
      final grew = rows.isNotEmpty && (_msgs.isEmpty || rows.last['id'] != _msgs.last['id']);
      _sig = sig;
      setState(() {
        _msgs = rows;
        _loading = false;
      });
      if (grew) {
        _toEnd();
        if (rows.any((r) => r['sender_kind'] == 'customer' && r['read_at'] == null)) {
          unawaited(_db.rpc('chat_mark_read', params: {'p_conversation': _id}).then((_) {}, onError: (_) {}));
        }
      }
    } catch (_) {
      if (mounted && _loading) setState(() => _loading = false);
    }
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: normal, curve: ease);
      });

  Future<void> _send({String text = '', String image = ''}) async {
    if (text.isEmpty && image.isEmpty) return;
    setState(() => _sending = true);
    try {
      await _db.from('messages').insert({
        'conversation_id': _id,
        'sender_kind': 'staff',
        'body': text.length > 4000 ? text.substring(0, 4000) : text,
        'image_url': image,
        'sender_id': _db.auth.currentUser!.id,
      });
      if (_status == 'closed') await _setStatus('open', silent: true);
      _sig = '';
      await _pull();
    } catch (e) {
      if (mounted) {
        if (text.isNotEmpty) _box.text = text;
        toast(context, adminError(e), error: true);
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _sendText() async {
    final t = _box.text.trim();
    if (t.isEmpty || _sending) return;
    _box.clear();
    await _send(text: t);
  }

  Future<void> _sendPhoto() async {
    if (_sending) return;
    final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, maxHeight: 1600, imageQuality: 82);
    if (f == null || !mounted) return;
    setState(() => _sending = true);
    try {
      final bytes = await f.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) throw Exception('Акс аз 5 МБ калон аст');
      final n = f.name.toLowerCase();
      final ext = n.endsWith('.png') ? 'png' : (n.endsWith('.webp') ? 'webp' : 'jpg');
      final path = '$_id/${const Uuid().v4()}.$ext';
      await _db.storage.from('chat').uploadBinary(path, bytes,
          fileOptions: FileOptions(contentType: ext == 'jpg' ? 'image/jpeg' : 'image/$ext'));
      if (mounted) setState(() => _sending = false);
      await _send(image: path);
    } catch (e) {
      if (mounted) {
        setState(() => _sending = false);
        toast(context, adminError(e), error: true);
      }
    }
  }

  Future<void> _setStatus(String s, {bool silent = false}) async {
    final ok = await adminRun(context, () => _db.from('conversations').update({'status': s}).eq('id', _id),
        ok: silent ? null : (s == 'closed' ? 'Суҳбат пӯшида шуд' : 'Суҳбат кушода шуд'));
    if (ok && mounted) setState(() => _status = s);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.conv;
    final name = '${c['customer_name'] ?? ''}'.trim();
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(name.isEmpty ? 'Мизоҷ' : name, style: const TextStyle(fontSize: 16)),
          Text('${c['customer_email'] ?? ''}', style: TextStyle(fontSize: 11, color: C.sub)),
        ]),
        actions: [
          IconButton(
            tooltip: _status == 'closed' ? 'Кушодан' : 'Пӯшидан',
            onPressed: () => _setStatus(_status == 'closed' ? 'open' : 'closed'),
            icon: Icon(_status == 'closed' ? Icons.lock_open_rounded : Icons.check_circle_outline, color: C.primary),
          ),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: _loading
              ? Center(child: CircularProgressIndicator(color: C.primary))
              : ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                  itemCount: _msgs.length,
                  itemBuilder: (_, i) => _bubble(_msgs[i]),
                ),
        ),
        // ҷавобҳои тайёр: як зарба — ба майдон илова мешавад
        SizedBox(
          height: 42,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              for (final t in _templates)
                Padding(
                  padding: const EdgeInsets.only(right: 8, top: 4, bottom: 4),
                  child: ActionChip(
                    label: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 220),
                      child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                    avatar: Icon(Icons.bolt_rounded, size: 16, color: C.primary),
                    onPressed: () => _useTemplate(t),
                  ),
                ),
              if (isAdminRole(context.watch<Store>().role))
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 4),
                  child: ActionChip(
                    label: const Text('Таҳрир'),
                    avatar: Icon(Icons.edit_outlined, size: 16, color: C.sub),
                    onPressed: _editTemplates,
                  ),
                ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 12, 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              IconButton(onPressed: _sending ? null : _sendPhoto, icon: Icon(Icons.photo_outlined, color: C.primary)),
              Expanded(
                child: TextField(
                  controller: _box,
                  focusNode: _focus,
                  minLines: 1,
                  maxLines: 5,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(hintText: 'Ҷавоб нависед…'),
                ),
              ),
              const SizedBox(width: 8),
              Pressable(
                onTap: _sendText,
                child: Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(color: C.primary, borderRadius: BorderRadius.circular(12)),
                  child: _sending
                      ? Padding(padding: EdgeInsets.all(14), child: CircularProgressIndicator(strokeWidth: 2, color: C.onPrimary))
                      : Icon(Icons.send_rounded, color: C.onPrimary),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _bubble(Map<String, dynamic> m) {
    final mine = m['sender_kind'] == 'staff';
    final img = '${m['image_url'] ?? ''}';
    final body = '${m['body'] ?? ''}';
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
        decoration: BoxDecoration(
          color: mine ? C.accentSoft : C.surface2,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(14),
            topRight: const Radius.circular(14),
            bottomLeft: Radius.circular(mine ? 14 : 4),
            bottomRight: Radius.circular(mine ? 4 : 14),
          ),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          if (img.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 6), child: ChatPhoto(path: img)),
          if (body.isNotEmpty) SelectableText(body, style: const TextStyle(fontSize: 15, height: 1.35)),
          const SizedBox(height: 4),
          Row(mainAxisSize: MainAxisSize.min, children: [
            Text(adminDate(m['created_at']), style: TextStyle(fontSize: 10, color: C.muted)),
            if (mine) ...[
              const SizedBox(width: 4),
              Icon(m['read_at'] != null ? Icons.done_all_rounded : Icons.done_rounded,
                  size: 12, color: m['read_at'] != null ? C.primary : C.muted),
            ],
          ]),
        ]),
      ),
    );
  }
}

/// Ҷавобҳои тайёр, агар админ ҳанӯз худаш нагузошта бошад.
const defaultChatTemplates = [
  'Салом! Чӣ хизмат карда метавонем?',
  'Бале, ҳаст. Кадом андоза ва ранг лозим аст?',
  'Мутаассифона, ин андоза ҳоло тамом шуд.',
  'Фармоиши шуморо тасдиқ кардем — ба зудӣ занг мезанем.',
  'Расонидан дар Душанбе 1–2 рӯз, ба шаҳрҳои дигар 2–4 рӯз.',
  'Пардохт ҳангоми гирифтан — нақд.',
  'Ташаккур барои харид! 🙏',
];
