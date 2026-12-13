import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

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
  final _box = TextEditingController();
  final _scroll = ScrollController();
  Timer? _poll;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (context.read<Store>().loggedIn) _open();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _box.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    try {
      _conv = asInt(await db.rpc('my_conversation', params: {'p_subject': ''}));
      await _pull();
      _poll = Timer.periodic(const Duration(seconds: 4), (_) => _pull());
    } catch (e) {
      setState(() => _error = tr('Чат кушода нашуд'));
    }
  }

  Future<void> _pull() async {
    if (_conv == null) return;
    try {
      final rows = await db
          .from('messages')
          .select('id,sender_kind,body,created_at,read_at')
          .eq('conversation_id', _conv!)
          .order('id')
          .limit(300);
      final changed = rows.length != _msgs.length ||
          (rows.isNotEmpty && _msgs.isNotEmpty && rows.last['id'] != _msgs.last['id']);
      if (changed && mounted) {
        setState(() => _msgs = rows);
        _toEnd();
        unawaited(db.rpc('chat_mark_read', params: {'p_conversation': _conv}).then((_) {}, onError: (_) {}));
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
      await _pull();
    } catch (_) {
      if (mounted) toast(context, 'Паём фиристода нашуд', error: true);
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
            Text('${m['body'] ?? ''}', style: const TextStyle(fontSize: 15, height: 1.35)),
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
