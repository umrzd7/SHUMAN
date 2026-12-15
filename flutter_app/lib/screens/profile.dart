import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../admin/admin_home.dart';
import '../config.dart';
import '../i18n.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

class ProfileTab extends StatelessWidget {
  const ProfileTab({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Store>();
    final name = s.displayName;
    return ListView(padding: const EdgeInsets.fromLTRB(18, 14, 18, 120), children: [
      T('Профил', style: serifStyle(32)),
      const SizedBox(height: 14),
      FadeIn(
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: C.tones(const [Color(0xFF2A2016), Color(0xFF4A3420)])),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: C.borderFocus),
          ),
          child: Row(children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(color: C.primary, borderRadius: BorderRadius.circular(12)),
              alignment: Alignment.center,
              child: s.loggedIn && name.isNotEmpty
                  ? Text(name.characters.first.toUpperCase(),
                      style: serifStyle(28, color: C.onPrimary))
                  : Icon(Icons.person, color: C.onPrimary),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.loggedIn ? (name.isEmpty ? tr('Корбар') : name) : tr('Меҳмон'), style: serifStyle(22)),
                Text(s.loggedIn ? s.email : tr('Барои харид ворид шавед ё маълумотро пур кунед'),
                    maxLines: 2, style: TextStyle(fontSize: 12, color: C.sub)),
              ]),
            ),
            if (!s.loggedIn)
              SizedBox(width: 86, child: PrimaryButton('Ворид', () => Navigator.pushNamed(context, '/login'), height: 42)),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      Row(children: [
        _stat(Icons.receipt_long_outlined, '${s.orders.length}', 'Фармоиш'),
        const SizedBox(width: 10),
        _stat(Icons.favorite_border, '${s.favs.length}', 'Дӯстдошта'),
        const SizedBox(width: 10),
        _stat(Icons.shopping_bag_outlined, '${s.cartCount}', 'Дар сабад'),
      ]),
      _group('Ҳисоб', [
        _row(context, Icons.receipt_long_outlined, 'Фармоишҳои ман', 'Ҳолат ва таърих',
            () => Navigator.pushNamed(context, '/orders')),
        _row(context, Icons.badge_outlined, 'Маълумоти ман', 'Ном, телефон, суроға', () {
          if (!s.loggedIn) {
            Navigator.pushNamed(context, '/login');
          } else {
            Navigator.pushNamed(context, '/account');
          }
        }),
        if (isStaffRole(s.role))
          _row(context, Icons.admin_panel_settings_outlined, 'Панели админ',
              isAdminRole(s.role) ? 'Фармоишҳо, маҳсулот, анбор, чатҳо' : 'Фармоишҳо, чатҳо, баннерҳо',
              () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminHome()))),
      ]),
      _group('Барнома', [
        _row(context, Icons.language_rounded, 'Забон', I18n.langs.firstWhere((l) => l.$1 == I18n.lang).$2,
            () => _langSheet(context)),
        _row(context, C.light ? Icons.light_mode_outlined : Icons.dark_mode_outlined, 'Мавзӯъ',
            tr(themeNames[s.themeMode] ?? ''), () => _themeSheet(context)),
        _row(context, Icons.straighten_rounded, 'Ҷадвали андозаҳо', null, () => showSizeGuide(context)),
        _row(context, Icons.info_outline_rounded, 'Дар бораи SHUMAN', null, () => _about(context, s)),
        _row(context, Icons.privacy_tip_outlined, 'Сиёсати махфият', null,
            () => Navigator.pushNamed(context, '/page', arguments: 'privacy')),
        _row(context, Icons.description_outlined, 'Шартҳои истифода', null,
            () => Navigator.pushNamed(context, '/page', arguments: 'terms')),
      ]),
      _group('Тамос бо мо', [
        _row(context, Icons.chat_bubble_outline_rounded, 'Чат бо SHUMAN', 'Савол диҳед — мо дар ҳамин ҷо ҷавоб медиҳем',
            () => Navigator.pushNamed(context, '/chat'),
            badge: s.unread),
        _row(context, Icons.storefront_outlined, 'Тамос ва суроға', s.setting('address'),
            () => Navigator.pushNamed(context, '/contacts')),
      ]),
      const SizedBox(height: 14),
      SocialRow(s),
      _group('', [
        if (s.loggedIn)
          _row(context, Icons.logout_rounded, 'Баромадан аз ҳисоб', s.email, () async {
            await s.signOut();
            if (context.mounted) toast(context, 'Шумо аз ҳисоб баромадед');
          }, danger: true),
        _row(context, Icons.cleaning_services_outlined, 'Тоза кардани маълумоти дастгоҳ', 'Сабад, дӯстдошта, забон',
            () => _clearDevice(context, s), danger: true),
      ]),
      const SizedBox(height: 18),
      Center(
        child: Text('© 2026 SHUMAN · v${AppConfig.version}',
            style: TextStyle(fontSize: 11, color: C.muted, letterSpacing: 1)),
      ),
    ]);
  }

  void _about(BuildContext context, Store s) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 26),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 96,
              height: 96,
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(color: C.surface2, shape: BoxShape.circle, border: Border.all(color: C.borderFocus)),
              child: Image.asset(C.logo),
            ),
            const SizedBox(height: 12),
            Text('SHUMAN', style: serifStyle(32).copyWith(letterSpacing: 6)),
            const SizedBox(height: 12),
            Text(tr(s.setting('about_text')), textAlign: TextAlign.center, style: TextStyle(color: C.sub, height: 1.55)),
            const SizedBox(height: 16),
            SocialRow(s),
            const SizedBox(height: 14),
            Text('v${AppConfig.version}', style: TextStyle(color: C.muted, fontSize: 12)),
          ]),
        ),
      ),
    );
  }

  Future<void> _clearDevice(BuildContext context, Store s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: C.surface,
        title: T('Тоза кардан?'),
        content: T('Сабад, дӯстдоштаҳо ва танзимоти ин дастгоҳ нест мешаванд. Фармоишҳо дар ҳисоби шумо мемонанд.',
            style: TextStyle(color: C.sub)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: T('Не')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: T('Ҳа, тоза кун', style: TextStyle(color: C.danger))),
        ],
      ),
    );
    if (ok != true) return;
    await s.clearDevice();
    if (context.mounted) toast(context, 'Маълумоти ин дастгоҳ тоза шуд');
  }

  Widget _stat(IconData ic, String v, String label) => Expanded(
        child: CardBox(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Column(children: [
            Icon(ic, size: 18, color: C.primary),
            const SizedBox(height: 4),
            Text(v, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            T(label, style: TextStyle(fontSize: 11, color: C.sub)),
          ]),
        ),
      );

  Widget _group(String title, List<Widget> rows) => Padding(
        padding: const EdgeInsets.only(top: 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (title.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text(tr(title).toUpperCase(),
                  style: TextStyle(fontSize: 11, letterSpacing: 1.6, color: C.primary, fontWeight: FontWeight.w600)),
            ),
          Container(
            decoration: BoxDecoration(
                color: C.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.border)),
            clipBehavior: Clip.antiAlias,
            child: Column(children: [
              for (var i = 0; i < rows.length; i++) ...[
                rows[i],
                if (i < rows.length - 1) Divider(height: 1, color: C.border),
              ],
            ]),
          ),
        ]),
      );

  Widget _row(BuildContext context, IconData ic, String title, String? sub, VoidCallback? onTap,
      {bool danger = false, int badge = 0}) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
                color: danger ? C.dangerFill : C.accentSoft, borderRadius: BorderRadius.circular(10)),
            child: Icon(ic, size: 20, color: danger ? C.text : C.primary),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              T(title, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: danger ? C.danger : C.text)),
              if (sub != null && sub.isNotEmpty)
                Text(tr(sub), maxLines: 2, style: TextStyle(fontSize: 12, color: C.sub)),
            ]),
          ),
          if (badge > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: C.primary, borderRadius: BorderRadius.circular(10)),
              child: Text('$badge', style: TextStyle(color: C.onPrimary, fontSize: 12, fontWeight: FontWeight.w700)),
            ),
          if (onTap != null) Icon(Icons.chevron_right_rounded, color: C.sub),
        ]),
      ),
    );
  }

  void _themeSheet(BuildContext context) {
    final s = context.read<Store>();
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final (code, icon) in const [
            ('dark', Icons.dark_mode_outlined),
            ('light', Icons.light_mode_outlined),
            ('system', Icons.brightness_auto_outlined),
          ])
            ListTile(
              leading: Icon(icon, color: C.primary),
              title: Text(tr(themeNames[code]!)),
              trailing: s.themeMode == code ? Icon(Icons.check_rounded, color: C.primary) : null,
              onTap: () {
                Navigator.pop(context);
                s.setThemeMode(code);
              },
            ),
          const SizedBox(height: 12),
        ]),
      ),
    );
  }

  void _langSheet(BuildContext context) {
    final s = context.read<Store>();
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final (code, name, short) in I18n.langs)
            ListTile(
              leading: Text(short, style: TextStyle(color: C.primary, fontWeight: FontWeight.w800)),
              title: Text(name),
              trailing: I18n.lang == code ? Icon(Icons.check_rounded, color: C.primary) : null,
              onTap: () {
                s.setLang(code);
                Navigator.pop(context);
              },
            ),
          const SizedBox(height: 12),
        ]),
      ),
    );
  }
}
