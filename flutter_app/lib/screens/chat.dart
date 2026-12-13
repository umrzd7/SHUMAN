import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../i18n.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  int? _conv;
  List<Map<String, dynamic>> _msgs = [];
  String _sig = '';
  final _box = TextEditingController();
  final _scroll = ScrollController();
  Timer? _poll;
  RealtimeChannel? _live;
  bool _sending = false;
  bool _disposed = false;
  String? _error;
  static const _limit = 300;
  late final Store _store;

  @override
  void initState() {
    super.initState();
    _store = context.read<Store>()..chatOpen = true;
    if (_store.loggedIn) _open();
  }

  @override
  void dispose() {
    _store.chatOpen = false;
    _disposed = true;
    _poll?.cancel();
    final live = _live;
    if (live != null) unawaited(db.removeChannel(live).then((_) {}, onError: (_) {}));
    _box.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    try {
      final conv = asInt(await db.rpc('my_conversation', params: {'p_subject': ''}));
      if (_disposed) return; // экран аллакай баста шуд — ҳеҷ чиз сар намекунем
      _conv = conv;
      await _pull();
      if (_disposed) return;
      // паёмҳо ва «хонда шуд» фавран (Realtime); пурсиш танҳо эҳтиётӣ
      _live = db
          .channel('chat-$conv')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'messages',
            filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'conversation_id', value: conv),
            callback: (_) => unawaited(_pull()),
          )
          .subscribe();
      _poll = Timer.periodic(const Duration(seconds: 20), (_) => _pull());
    } catch (e) {
      if (mounted) setState(() => _error = tr('Чат кушода нашуд'));
    }
  }

  Future<void> _pull() async {
    final conv = _conv;
    if (conv == null || _disposed) return;
    try {
      // 300 паёми ОХИРИН (на аввалин), баъд бо тартиби вақт
      final rows = (await db
              .from('messages')
              .select('id,sender_kind,body,image_url,created_at,read_at')
              .eq('conversation_id', conv)
              .order('id', ascending: false)
              .limit(_limit))
          .reversed
          .toList();
      if (!mounted) return;
      // имзо ҳамчунин «хонда шуд»-ро дар бар мегирад — аломатҳо нав мешаванд
      final sig = rows.map((r) => '${r['id']}:${r['read_at'] ?? ''}').join(',');
      if (sig == _sig) return;
      final grew = rows.isNotEmpty && (_msgs.isEmpty || rows.last['id'] != _msgs.last['id']);
      _sig = sig;
      setState(() => _msgs = rows);
      if (grew) {
        _toEnd();
        final hasStaff = rows.any((r) => r['sender_kind'] == 'staff' && r['read_at'] == null);
        if (hasStaff) {
          unawaited(db.rpc('chat_mark_read', params: {'p_conversation': conv}).then((_) {}, onError: (_) {}));
        }
        unawaited(context.read<Store>().refreshUnread());
      }
    } catch (_) {}
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.animateTo(_scroll.position.maxScrollExtent, duration: normal, curve: ease);
        }
      });

  Future<void> _send() async {
    final text = _box.text.trim();
    if (text.isEmpty || _conv == null || _sending) return;
    setState(() {
      _sending = true;
      _msgs = [..._msgs, {'id': -1, 'sender_kind': 'customer', 'body': text, 'created_at': DateTime.now().toIso8601String(), 'pending': true}];
    });
    _box.clear();
    _toEnd();
    try {
      await db.from('messages').insert({
        'conversation_id': _conv,
        'sender_kind': 'customer',
        'body': text.length > 4000 ? text.substring(0, 4000) : text,
        'sender_id': db.auth.currentUser!.id,
      });
      _sig = '';
      await _pull();
    } catch (_) {
      if (mounted) {
        setState(() => _msgs = _msgs.where((m) => m['pending'] != true).toList());
        _box.text = text;
        toast(context, 'Паём фиристода нашуд', error: true);
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// Акс аз галерея → анбори пинҳони «chat» (папкаи ҳамин сӯҳбат) → паём.
  Future<void> _sendPhoto() async {
    final conv = _conv;
    if (conv == null || _sending) return;
    XFile? file;
    try {
      file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, maxHeight: 1600, imageQuality: 82);
    } catch (_) {
      if (mounted) toast(context, 'Галереяро кушодан нашуд', error: true);
      return;
    }
    if (file == null || !mounted) return;
    setState(() => _sending = true);
    try {
      final bytes = await file.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        if (mounted) toast(context, 'Акс аз 5 МБ калон аст', error: true);
        return;
      }
      final name = file.name.toLowerCase();
      final ext = name.endsWith('.png') ? 'png' : (name.endsWith('.webp') ? 'webp' : 'jpg');
      final mime = ext == 'jpg' ? 'image/jpeg' : 'image/$ext';
      final path = '$conv/${const Uuid().v4()}.$ext';
      await db.storage.from('chat').uploadBinary(path, bytes, fileOptions: FileOptions(contentType: mime));
      await db.from('messages').insert({
        'conversation_id': conv,
        'sender_kind': 'customer',
        'body': '',
        'image_url': path,
        'sender_id': db.auth.currentUser!.id,
      });
      _sig = '';
      await _pull();
    } catch (_) {
      if (mounted) toast(context, 'Акс фиристода нашуд', error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Store>();
    if (!s.loggedIn) {
      return Scaffold(
        appBar: AppBar(title: T('Чат')),
        body: EmptyState(Icons.chat_bubble_outline_rounded, 'Чат бо SHUMAN',
            'Барои навиштан ба мо ворид шавед — ҷавобҳо дар ҳамин ҷо ва дар ҳамаи дастгоҳҳои шумо нигоҳ дошта мешаванд.',
            action: 'Ворид шудан', onAction: () => Navigator.pushReplacementNamed(context, '/login', arguments: '/chat')),
      );
    }
    return Scaffold(
      appBar: AppBar(title: T('Чат бо SHUMAN')),
      body: Column(children: [
        Expanded(
          child: _error != null
              ? Center(child: Text(_error!, style: const TextStyle(color: C.danger)))
              : _msgs.isEmpty
                  ? EmptyState(Icons.waving_hand_outlined, 'Салом! Чӣ хизмат?',
                      'Дар бораи андоза, фармоиш ё расонидан нависед — мо ба зудӣ ҷавоб медиҳем.')
                  : ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                      itemCount: _msgs.length,
                      itemBuilder: (_, i) => _bubble(_msgs[i]),
                    ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Pressable(
                onTap: _sendPhoto,
                child: Container(
                  width: 46,
                  height: 50,
                  alignment: Alignment.center,
                  child: Icon(Icons.photo_outlined, color: _sending ? C.muted : C.primary),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: TextField(
                  controller: _box,
                  minLines: 1,
                  maxLines: 5,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(hintText: tr('Паём нависед…')),
                ),
              ),
              const SizedBox(width: 8),
              Pressable(
                onTap: _send,
                child: Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(color: C.primary, borderRadius: BorderRadius.circular(12)),
                  child: const Icon(Icons.send_rounded, color: C.onPrimary),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _bubble(Map<String, dynamic> m) {
    final mine = m['sender_kind'] == 'customer';
    final pending = m['pending'] == true;
    return FadeIn(
      child: Align(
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
            if ('${m['image_url'] ?? ''}'.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: ChatPhoto(path: '${m['image_url']}'),
              ),
            if ('${m['body'] ?? ''}'.isNotEmpty) Text('${m['body']}', style: const TextStyle(fontSize: 15, height: 1.35)),
            const SizedBox(height: 4),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Text(fmtDate('${m['created_at']}').split(' ').last, style: const TextStyle(fontSize: 10, color: C.muted)),
              if (mine) ...[
                const SizedBox(width: 4),
                Icon(pending ? Icons.schedule_rounded : (m['read_at'] != null ? Icons.done_all_rounded : Icons.done_rounded),
                    size: 12, color: m['read_at'] != null ? C.primary : C.muted),
              ],
            ]),
          ]),
        ),
      ),
    );
  }
}

/// Акси чат: анбор пинҳон аст, бинобар ин пайванди муваққатӣ (1 соат) гирифта мешавад.
class ChatPhoto extends StatefulWidget {
  final String path;
  const ChatPhoto({super.key, required this.path});

  static final Map<String, (String, DateTime)> _urls = {}; // пайванд + вақти гирифтан

  @override
  State<ChatPhoto> createState() => ChatPhotoState();
}

class ChatPhotoState extends State<ChatPhoto> {
  String? _url;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    final c = ChatPhoto._urls[widget.path];
    if (c != null && DateTime.now().difference(c.$2) < const Duration(minutes: 50)) {
      _url = c.$1;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final u = await db.storage.from('chat').createSignedUrl(widget.path, 3600);
      ChatPhoto._urls[widget.path] = (u, DateTime.now());
      if (mounted) setState(() => _url = u);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _openFull() {
    final u = _url;
    if (u == null) return;
    Navigator.of(context).push(PageRouteBuilder(
      opaque: false,
      barrierColor: Colors.black87,
      pageBuilder: (ctx, _, __) => GestureDetector(
        onTap: () => Navigator.pop(ctx),
        child: Center(
          child: InteractiveViewer(
            child: CachedNetworkImage(imageUrl: u, cacheKey: widget.path, fit: BoxFit.contain),
          ),
        ),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final u = _url;
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: 220,
        height: 220,
        child: _failed
            ? const ColoredBox(color: C.surface, child: Icon(Icons.broken_image_outlined, color: C.muted))
            : u == null
                ? const ColoredBox(
                    color: C.surface,
                    child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: C.primary))))
                : GestureDetector(
                    onTap: _openFull,
                    child: CachedNetworkImage(
                      imageUrl: u,
                      cacheKey: widget.path, // пайванд иваз мешавад, акс як бор бор мешавад
                      fit: BoxFit.cover,
                      errorWidget: (_, __, ___) => const ColoredBox(color: C.surface, child: Icon(Icons.broken_image_outlined, color: C.muted)),
                    ),
                  ),
      ),
    );
  }
}
