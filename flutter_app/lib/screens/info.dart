import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../i18n.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

/// Матни саҳифаҳои ҳуқуқӣ — фавран (бе интернет ҳам); нусхаи нав аз сервер.
const _defaults = {
  'privacy': {
    'title': 'Сиёсати махфият',
    'body': 'Мо маълумоти шахсии шуморо (ном, телефон, суроға, почта) танҳо барои иҷрои фармоиш ва тамос бо шумо '
        'истифода мебарем ва ба шахсони сеюм намедиҳем, ба ғайр аз хадамоти расонидан. Барои нест кардани ҳисоб ва '
        'маълумот аз бахши «Профил» дархост фиристед.',
  },
  'terms': {
    'title': 'Шартҳои истифода',
    'body': 'Нархҳо бо сомонӣ (TJS) нишон дода шудаанд. Фармоиш пас аз тасдиқи менеҷер иҷро мешавад. '
        'Пардохт — нақд ҳангоми гирифтан.',
  },
};

class InfoPage extends StatefulWidget {
  final String slug;
  const InfoPage({super.key, required this.slug});

  @override
  State<InfoPage> createState() => _InfoPageState();
}

class _InfoPageState extends State<InfoPage> {
  Map<String, dynamic>? _row;

  @override
  void initState() {
    super.initState();
    _row = _defaults[widget.slug];
    db.from('pages').select().eq('slug', widget.slug).then((rows) {
      if (rows.isNotEmpty && mounted) setState(() => _row = rows.first);
    }, onError: (_) {});
  }

  String _loc(String k) {
    final r = _row ?? {};
    final v = I18n.lang == 'tg' ? '' : '${r['${k}_${I18n.lang}'] ?? ''}';
    return v.isNotEmpty ? v : tr('${r[k] ?? ''}');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_loc('title'))),
      body: _row == null
          ? EmptyState(Icons.search_off_rounded, 'Ёфт нашуд', '')
          : ListView(padding: const EdgeInsets.all(18), children: [
              FadeIn(
                child: CardBox(
                  padding: const EdgeInsets.all(20),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_loc('title'), style: serifStyle(28)),
                    const SizedBox(height: 14),
                    SelectableText(_loc('body'), style: const TextStyle(fontSize: 15, height: 1.5)),
                  ]),
                ),
              ),
            ]),
    );
  }
}

class ContactsScreen extends StatelessWidget {
  const ContactsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Store>();
    void open(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    final rows = <Widget>[
      if (s.showContact('phone'))
        _row(Icons.phone_outlined, 'Занг задан', s.setting('phone'), () => open('tel:${s.setting('phone').replaceAll(' ', '')}')),
      if (s.showContact('whatsapp'))
        _row(Icons.chat_outlined, 'WhatsApp', '+${s.setting('whatsapp')}', () => open('https://wa.me/${s.setting('whatsapp')}')),
      if (s.showContact('telegram'))
        _row(Icons.send_outlined, 'Telegram', '@${s.setting('telegram')}', () => open('https://t.me/${s.setting('telegram')}')),
      if (s.showContact('instagram'))
        _row(Icons.camera_alt_outlined, 'Instagram', '@${s.setting('instagram')}',
            () => open('https://instagram.com/${s.setting('instagram')}')),
      if (s.showContact('email'))
        _row(Icons.alternate_email, 'Почта', s.setting('email'), () => open('mailto:${s.setting('email')}')),
      if (s.showContact('website'))
        _row(Icons.language, 'Сайт', s.setting('website'),
            () => open(s.setting('website').startsWith('http') ? s.setting('website') : 'https://${s.setting('website')}')),
      _row(Icons.chat_bubble_outline_rounded, 'Чат бо SHUMAN', tr('Дар дохили барнома'),
          () => Navigator.pushNamed(context, '/chat')),
      _row(Icons.place_outlined, s.showContact('address') ? s.setting('address') : 'Душанбе',
          s.setting('work_hours').isEmpty ? '' : '${tr('Вақти корӣ')}: ${tr(s.setting('work_hours'))}', null),
    ];
    return Scaffold(
      appBar: AppBar(title: T('Тамос')),
      body: ListView(padding: const EdgeInsets.all(18), children: [
        Center(
          child: Container(
            width: 120,
            height: 120,
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(color: C.surface, shape: BoxShape.circle, border: Border.all(color: C.borderFocus)),
            child: Image.asset('assets/images/logo_light.png'),
          ),
        ),
        const SizedBox(height: 14),
        Center(child: Text('SHUMAN', style: serifStyle(34).copyWith(letterSpacing: 6))),
        const SizedBox(height: 10),
        Text(tr(s.setting('about_text')), textAlign: TextAlign.center, style: const TextStyle(color: C.sub, height: 1.5)),
        const SizedBox(height: 18),
        Container(
          decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.border)),
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            for (var i = 0; i < rows.length; i++) ...[rows[i], if (i < rows.length - 1) const Divider(height: 1, color: C.border)],
          ]),
        ),
      ]),
    );
  }

  Widget _row(IconData ic, String title, String sub, VoidCallback? onTap) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(color: C.accentSoft, borderRadius: BorderRadius.circular(12)),
              child: Icon(ic, color: C.primary),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                T(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                if (sub.isNotEmpty) Text(sub, style: const TextStyle(fontSize: 13, color: C.sub)),
              ]),
            ),
            if (onTap != null) const Icon(Icons.chevron_right_rounded, color: C.sub),
          ]),
        ),
      );
}
