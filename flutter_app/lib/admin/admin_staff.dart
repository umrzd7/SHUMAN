import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'admin_widgets.dart';

SupabaseClient get _db => Supabase.instance.client;

const roleLabels = {'owner': 'Соҳиб', 'super_admin': 'Супер-админ', 'marketing': 'Корманд'};
const roleHints = {
  'super_admin': 'Ҳама чиз: маҳсулот, нархҳо, анбор, фармоишҳо, чат, рамзҳо, танзимот',
  'marketing': 'Фармоишҳо (ҳолат, пардохт), чат бо мизоҷон ва баннерҳо',
};

/// Кормандон: додан ва гирифтани нақш, таваққуф.
/// Супер-админро танҳо соҳиб медиҳад/мегирад; ҳамаи санҷишҳо дар сервер (admin_set_role ва ғ.).
class AdminStaff extends StatefulWidget {
  const AdminStaff({super.key});

  @override
  State<AdminStaff> createState() => _AdminStaffState();
}

class _AdminStaffState extends State<AdminStaff> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String? _error;
  final _email = TextEditingController();
  String _role = 'marketing';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rows = await _db.rpc('admin_list_staff') as List;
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
          _error = adminError(e);
        });
      }
    }
  }

  static String _err(Object e) {
    final m = e is PostgrestException ? e.message : '$e';
    if (m.contains('user_not_found')) {
      return 'Бо ин почта корбар нест ё почтаашро тасдиқ накардааст. Корманд аввал бояд дар барнома сабт шавад.';
    }
    if (m.contains('cannot_change_own_role')) return 'Нақши худро иваз кардан мумкин нест.';
    if (m.contains('only_owner')) return 'Инро танҳо соҳиби мағоза карда метавонад.';
    if (m.contains('cannot_change_owner') || m.contains('cannot_revoke_owner') || m.contains('cannot_suspend_owner')) {
      return 'Соҳибро иваз кардан мумкин нест.';
    }
    return adminError(e);
  }

  Future<void> _call(Future<void> Function() fn, String ok) async {
    setState(() => _busy = true);
    try {
      await fn();
      if (mounted) toast(context, ok);
      await _load();
    } catch (e) {
      if (mounted) toast(context, _err(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add() async {
    final email = _email.text.trim().toLowerCase();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      toast(context, 'Почтаи дуруст нависед', error: true);
      return;
    }
    await _call(() async {
      await _db.rpc('admin_set_role', params: {'p_email': email, 'p_role': _role});
      _email.clear();
    }, '${roleLabels[_role]} илова шуд ✓');
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Store>();
    final owner = s.role == 'owner';
    final me = s.user?.id;
    if (!owner && _role == 'super_admin') _role = 'marketing';
    return Scaffold(
      appBar: AppBar(title: const Text('Кормандон')),
      body: AdminLoad(
        loading: _loading,
        error: _error,
        onRetry: _load,
        child: RefreshIndicator(
          color: C.primary,
          onRefresh: _load,
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
            CardBox(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('Илова кардани корманд', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                const Text('Корманд аввал бояд дар барнома бо ҳамин почта сабт шавад ва почтаашро тасдиқ кунад '
                    '(ё бо Google ворид шавад).',
                    style: TextStyle(fontSize: 12, color: C.sub)),
                const SizedBox(height: 12),
                TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Почтаи корманд', prefixIcon: Icon(Icons.alternate_email)),
                ),
                const SizedBox(height: 12),
                for (final r in [if (owner) 'super_admin', 'marketing'])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _RoleOption(
                      role: r,
                      selected: _role == r,
                      onTap: () => setState(() => _role = r),
                    ),
                  ),
                const SizedBox(height: 4),
                PrimaryButton('Додани нақш', _busy ? null : _add, busy: _busy, icon: Icons.person_add_alt_1_rounded),
              ]),
            ),
            const SizedBox(height: 18),
            Text('Ҳама (${_rows.length})', style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            for (final r in _rows) _person(r, owner: owner, me: me),
          ]),
        ),
      ),
    );
  }

  Widget _person(Map<String, dynamic> r, {required bool owner, String? me}) {
    final role = '${r['role']}';
    final suspended = r['suspended'] == true;
    final self = r['user_id'] == me;
    // соҳиб ҳамаро идора мекунад; супер-админ — танҳо кормандонро
    final canTouch = role != 'owner' && !self && (owner || role == 'marketing');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: CardBox(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: C.accentSoft, borderRadius: BorderRadius.circular(21)),
              child: Icon(
                role == 'owner'
                    ? Icons.workspace_premium_outlined
                    : (role == 'super_admin' ? Icons.verified_user_outlined : Icons.badge_outlined),
                color: suspended ? C.muted : C.primary,
                size: 21,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${r['email'] ?? '—'}${self ? ' (шумо)' : ''}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Wrap(spacing: 6, runSpacing: 4, children: [
                  Pill(roleLabels[role] ?? role, filled: true),
                  if (suspended) const Pill('таваққуф', color: C.danger),
                ]),
              ]),
            ),
            if (canTouch)
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert_rounded, color: C.sub),
                color: C.surface2,
                onSelected: (v) => _action(v, r),
                itemBuilder: (_) => [
                  if (owner && role == 'marketing')
                    const PopupMenuItem(value: 'to_super', child: Text('Супер-админ кардан')),
                  if (owner && role == 'super_admin')
                    const PopupMenuItem(value: 'to_worker', child: Text('Корманд кардан')),
                  PopupMenuItem(value: 'suspend', child: Text(suspended ? 'Аз таваққуф баровардан' : 'Таваққуф (муваққатан)')),
                  const PopupMenuItem(value: 'revoke', child: Text('Гирифтани нақш', style: TextStyle(color: C.danger))),
                ],
              ),
          ]),
          if (role != 'owner') ...[
            const SizedBox(height: 8),
            Text(roleHints[role] ?? '', style: const TextStyle(fontSize: 12, color: C.sub)),
          ],
          if ('${r['granted_by_email'] ?? ''}'.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Дод: ${r['granted_by_email']} · ${adminDate(r['granted_at'], time: false)}',
                  style: const TextStyle(fontSize: 11, color: C.muted)),
            ),
        ]),
      ),
    );
  }

  Future<void> _action(String v, Map<String, dynamic> r) async {
    final email = '${r['email'] ?? ''}';
    switch (v) {
      case 'to_super':
      case 'to_worker':
        final role = v == 'to_super' ? 'super_admin' : 'marketing';
        await _call(() => _db.rpc('admin_set_role', params: {'p_email': email, 'p_role': role}),
            'Акнун: ${roleLabels[role]}');
      case 'suspend':
        final on = r['suspended'] != true;
        await _call(() => _db.rpc('admin_set_suspended', params: {'p_user': r['user_id'], 'p_suspended': on}),
            on ? 'Таваққуф шуд — дастрасӣ баста шуд' : 'Дастрасӣ барқарор шуд');
      case 'revoke':
        if (!await confirmDialog(context, 'Нақшро гирифтан?', '$email дигар ба панели админ дастрасӣ надорад.',
            yes: 'Гирифтан')) {
          return;
        }
        await _call(() => _db.rpc('admin_revoke_role', params: {'p_user': r['user_id']}), 'Нақш гирифта шуд');
    }
  }
}

class _RoleOption extends StatelessWidget {
  final String role;
  final bool selected;
  final VoidCallback onTap;
  const _RoleOption({required this.role, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      scale: 0.98,
      child: AnimatedContainer(
        duration: normal,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? C.accentSoft : C.surface2,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: selected ? C.borderFocus : C.border),
        ),
        child: Row(children: [
          Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off, color: selected ? C.primary : C.sub),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(roleLabels[role]!, style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(roleHints[role]!, style: const TextStyle(fontSize: 12, color: C.sub)),
            ]),
          ),
        ]),
      ),
    );
  }
}
