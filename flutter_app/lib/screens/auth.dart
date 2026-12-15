import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import '../fx.dart';
import '../i18n.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

const _webAuth = 'https://umrzd7.github.io/SHUMAN/auth.html';

String authError(Object e) {
  if (e is AuthException) {
    final m = '${e.code ?? ''} ${e.message}'.toLowerCase();
    if (m.contains('invalid') && m.contains('credential')) return tr('Почта ё парол нодуруст аст.');
    if (m.contains('otp') || (m.contains('token') && (m.contains('expired') || m.contains('invalid')))) {
      return tr('Рамз нодуруст аст ё мӯҳлаташ гузашт.');
    }
    if (m.contains('not confirmed')) return tr('Почта ҳанӯз тасдиқ нашудааст. Мактубро дар почта кушоед.');
    if (m.contains('already') && m.contains('regist')) return tr('Ин почта аллакай сабт шудааст. Ворид шавед.');
    if (m.contains('rate') || m.contains('too many')) return tr('Кӯшиш зиёд шуд. Каме дертар боз кӯшиш кунед.');
    if (m.contains('weak') || m.contains('password should')) return tr('Парол заиф аст: камаш 8 аломат, ҳарф ва рақам.');
    return e.message;
  }
  return tr('Пайваст нашуд (интернетро санҷед)');
}

String? passwordProblem(String p) {
  if (p.length < 8) return tr('Камаш 8 аломат');
  if (!RegExp(r'[A-Za-zА-Яа-я]').hasMatch(p) || !RegExp(r'\d').hasMatch(p)) return tr('Ҳам ҳарф ва ҳам рақам лозим');
  return null;
}

class LoginScreen extends StatefulWidget {
  final String? next;
  const LoginScreen({super.key, this.next});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  String _mode = 'login'; // login | signup | forgot | code | sent
  final _email = TextEditingController();
  final _pass = TextEditingController();
  final _name = TextEditingController();
  final _code = TextEditingController();
  String _resetEmail = '';
  bool _codeOk = false;
  bool _busy = false, _hide = true, _agree = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _pass.dispose();
    _name.dispose();
    _code.dispose();
    super.dispose();
  }

  void _done() {
    toast(context, 'Хуш омадед');
    if (widget.next != null) {
      Navigator.pushReplacementNamed(context, widget.next!);
    } else {
      Navigator.pop(context);
    }
  }

  Future<void> _run(Future<void> Function() fn) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await fn();
    } catch (e) {
      setState(() => _error = authError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Барқарорсозӣ бо рамз аз почта: пайванд дар браузер бе калиди барнома (PKCE) кор намекунад,
  /// рамз бошад дар ҳама дастгоҳҳо (телефон ва Windows) кор мекунад.
  Future<void> _sendReset(String email) async {
    await db.auth.resetPasswordForEmail(email);
    _resetEmail = email;
    _codeOk = false;
    _code.clear();
    _pass.clear();
    if (mounted) setState(() => _mode = 'code');
  }

  Future<void> _submitCode() async {
    final code = _code.text.replaceAll(RegExp(r'\s'), '');
    if (!RegExp(r'^\d{6,10}$').hasMatch(code)) {
      setState(() => _error = tr('Рамзро аз мактуб нависед'));
      return;
    }
    final pp = passwordProblem(_pass.text);
    if (pp != null) {
      setState(() => _error = pp);
      return;
    }
    await _run(() async {
      // агар рамз аллакай қабул шуда бошад (масалан, интернет баъд канда шуд) — такрор намекунем
      if (!_codeOk) {
        await db.auth.verifyOTP(email: _resetEmail, token: code, type: OtpType.recovery);
        _codeOk = true;
      }
      await db.auth.updateUser(UserAttributes(password: _pass.text));
      if (!mounted) return;
      toast(context, 'Парол иваз шуд');
      _done();
    });
  }

  Future<void> _submit() async {
    if (_mode == 'code') return _submitCode();
    final email = _email.text.trim().toLowerCase();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      setState(() => _error = tr('Почтаи дурустро нависед'));
      return;
    }
    if (_mode == 'forgot') {
      await _run(() => _sendReset(email));
      return;
    }
    if (_mode == 'signup') {
      final pp = passwordProblem(_pass.text);
      if (_name.text.trim().length < 2) {
        setState(() => _error = tr('Номи худро нависед'));
        return;
      }
      if (pp != null) {
        setState(() => _error = pp);
        return;
      }
      if (!_agree) {
        setState(() => _error = tr('Бо шартҳо ва сиёсати махфият розӣ шавед'));
        return;
      }
      await _run(() async {
        final r = await db.auth.signUp(
          email: email,
          password: _pass.text,
          data: {'name': _name.text.trim(), 'full_name': _name.text.trim()},
          emailRedirectTo: '$_webAuth?mode=confirm&lang=${I18n.lang}',
        );
        if (r.user != null && (r.user!.identities ?? []).isEmpty) {
          throw AuthException('User already registered');
        }
        if (r.session != null) {
          await context.read<Store>().saveProfile({'name': _name.text.trim()});
          _done();
        } else {
          setState(() => _mode = 'sent');
        }
      });
      return;
    }
    await _run(() async {
      await db.auth.signInWithPassword(email: email, password: _pass.text);
      _done();
    });
  }

  static bool get _googleSupported =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> _google() async {
    await _run(() async {
      await db.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: AppConfig.authRedirect,
        authScreenLaunchMode: LaunchMode.externalApplication,
      );
      // баъд аз интихоби ҳисоб барнома аз пайванди tj.shuman.app:// бармегардад ва Store ворид мешавад
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Store>();
    if (s.loggedIn && _mode != 'sent' && _mode != 'code') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ModalRoute.of(context)?.isCurrent == true) _done();
      });
    }
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(title: T('Ҳисоб'), backgroundColor: Colors.transparent),
      body: AuroraBackground(
        child: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(22, 8, 22, 30), children: [
        Center(
          child: Container(
            width: 88,
            height: 88,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
                color: C.surface, shape: BoxShape.circle, border: Border.all(color: C.borderFocus)),
            child: Image.asset('assets/images/logo_light.png'),
          ),
        ),
        const SizedBox(height: 16),
        AnimatedSwitcher(
          duration: normal,
          child: Column(key: ValueKey(_mode), children: [
            T(
                switch (_mode) {
                  'signup' => 'Ҳисоби нав',
                  'forgot' => 'Барқарор кардани парол',
                  'code' => 'Пароли нав',
                  'sent' => 'Почтаро санҷед',
                  _ => 'Хуш омадед',
                },
                style: serifStyle(32),
                align: TextAlign.center),
            const SizedBox(height: 6),
            T(
                switch (_mode) {
                  'signup' => 'Сабт шавед — фармоишҳо дар ҳамаи дастгоҳҳо',
                  'forgot' => 'Рамз барои пароли нав ба почта меояд',
                  'code' => tr('Ба {} рамз фиристодем. Рамз ва пароли навро нависед.').replaceFirst('{}', _resetEmail),
                  'sent' => 'Мактубро кушоед ва пайвандро пахш кунед, баъд ворид шавед.',
                  _ => 'Ба ҳисоби SHUMAN-и худ ворид шавед',
                },
                style: const TextStyle(color: C.sub),
                align: TextAlign.center),
          ]),
        ),
        const SizedBox(height: 22),
        if (_mode == 'sent')
          PrimaryButton('Ворид шудан', () => setState(() => _mode = 'login'))
        else if (_mode == 'code') ...[
          TextField(
            controller: _code,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            maxLength: 10,
            style: const TextStyle(fontSize: 22, letterSpacing: 6, fontWeight: FontWeight.w700),
            decoration: InputDecoration(
                labelText: tr('Рамз аз почта'), counterText: '', prefixIcon: const Icon(Icons.pin_outlined)),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _pass,
            obscureText: _hide,
            autofillHints: const [AutofillHints.newPassword],
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: tr('Пароли нав'),
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                onPressed: () => setState(() => _hide = !_hide),
              ),
            ),
          ),
          AnimatedSize(
            duration: normal,
            child: _error == null
                ? const SizedBox(width: double.infinity, height: 12)
                : Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(_error!, style: const TextStyle(color: C.danger)),
                  ),
          ),
          PrimaryButton('Пароли нав гузоштан', _submit, busy: _busy, icon: Icons.check_rounded),
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            TextButton(
              onPressed: _busy ? null : () => _run(() => _sendReset(_resetEmail)),
              child: T('Рамзро боз фиристодан', style: const TextStyle(color: C.primary)),
            ),
            TextButton(
              onPressed: () => setState(() {
                _mode = 'login';
                _error = null;
              }),
              child: T('Бозгашт', style: const TextStyle(color: C.sub)),
            ),
          ]),
        ] else ...[
          // Google: дар телефон (бозгашт тавассути tj.shuman.app://). Дар Windows — танҳо почта.
          if ((_mode == 'login' || _mode == 'signup') && _googleSupported) ...[
            Pressable(
              onTap: _busy ? null : _google,
              child: Container(
                height: 52,
                decoration: BoxDecoration(
                  color: const Color(0xFFF7F3EC),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: C.border),
                ),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Image.asset('assets/images/google.png', width: 20, height: 20),
                  const SizedBox(width: 12),
                  T('Идома бо Google',
                      style: const TextStyle(color: Color(0xFF1F1F1F), fontSize: 15, fontWeight: FontWeight.w600)),
                ]),
              ),
            ),
            const SizedBox(height: 14),
            Row(children: [
              const Expanded(child: Divider(color: C.border)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: T('ё бо почта', style: const TextStyle(fontSize: 12, color: C.sub)),
              ),
              const Expanded(child: Divider(color: C.border)),
            ]),
            const SizedBox(height: 14),
          ],
          if (_mode == 'signup') ...[
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: tr('Ному насаб'), prefixIcon: const Icon(Icons.person_outline)),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            decoration: InputDecoration(labelText: tr('Почта (email)'), prefixIcon: const Icon(Icons.mail_outline)),
          ),
          if (_mode != 'forgot') ...[
            const SizedBox(height: 12),
            TextField(
              controller: _pass,
              obscureText: _hide,
              autofillHints: [_mode == 'signup' ? AutofillHints.newPassword : AutofillHints.password],
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: tr('Парол'),
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  onPressed: () => setState(() => _hide = !_hide),
                ),
              ),
            ),
          ],
          if (_mode == 'signup')
            CheckboxListTile(
              value: _agree,
              onChanged: (v) => setState(() => _agree = v ?? false),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: GestureDetector(
                onTap: () => Navigator.pushNamed(context, '/page', arguments: 'privacy'),
                child: T('Бо шартҳо ва сиёсати махфият розӣ ҳастам', style: const TextStyle(fontSize: 13)),
              ),
            ),
          if (_mode == 'login')
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => setState(() => _mode = 'forgot'),
                child: T('Паролро фаромӯш кардед?', style: const TextStyle(color: C.primary)),
              ),
            ),
          AnimatedSize(
            duration: normal,
            child: _error == null
                ? const SizedBox(width: double.infinity, height: 8)
                : Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(_error!, style: const TextStyle(color: C.danger)),
                  ),
          ),
          PrimaryButton(
            switch (_mode) { 'signup' => 'Сабт шудан', 'forgot' => 'Фиристодан', _ => 'Ворид шудан' },
            _submit,
            busy: _busy,
            icon: Icons.arrow_forward_rounded,
          ),
          const SizedBox(height: 14),
          Center(
            child: TextButton(
              onPressed: () => setState(() {
                _mode = _mode == 'login' ? 'signup' : 'login';
                _error = null;
              }),
              child: T(_mode == 'login' ? 'Ҳисоб надоред? Бақайдгирӣ' : 'Ҳисоб доред? Ворид шавед',
                  style: const TextStyle(color: C.primary)),
            ),
          ),
        ],
      ]),
        ),
      ),
    );
  }
}

// ======================================================================= ҳисоби ман
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  late final Store s;
  late final TextEditingController _name, _phone, _address;

  @override
  void initState() {
    super.initState();
    s = context.read<Store>();
    _name = TextEditingController(text: s.displayName);
    _phone = TextEditingController(text: s.profile['phone']);
    _address = TextEditingController(text: s.profile['address']);
  }
  final _newPass = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _phone, _address, _newPass]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: T('Маълумоти ман')),
      body: ListView(padding: const EdgeInsets.all(18), children: [
        Text(s.email, style: const TextStyle(color: C.sub)),
        const SizedBox(height: 14),
        TextField(controller: _name, maxLength: 80, decoration: InputDecoration(labelText: tr('Ному насаб'), counterText: '')),
        const SizedBox(height: 12),
        TextField(
            controller: _phone,
            maxLength: 30,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(labelText: tr('Рақами телефон'), counterText: '')),
        const SizedBox(height: 12),
        TextField(
            controller: _address,
            maxLength: 300,
            decoration: InputDecoration(labelText: tr('Суроға (кӯча, хона, ҳуҷра)'), counterText: '')),
        const SizedBox(height: 16),
        PrimaryButton('Нигоҳ доштан', () async {
          setState(() => _busy = true);
          try {
            await db.auth.updateUser(UserAttributes(data: {'name': _name.text.trim(), 'full_name': _name.text.trim()}));
          } catch (_) {}
          final ok =
              await s.saveProfile({'name': _name.text.trim(), 'phone': _phone.text.trim(), 'address': _address.text.trim()});
          if (mounted) {
            setState(() => _busy = false);
            ok
                ? toast(context, 'Маълумот нигоҳ дошта шуд')
                : toast(context, 'Дар сервер нигоҳ дошта нашуд (интернетро санҷед)', error: true);
          }
        }, busy: _busy),
        const SizedBox(height: 28),
        T('Иваз кардани парол', style: serifStyle(22)),
        const SizedBox(height: 10),
        TextField(
            controller: _newPass, obscureText: true, decoration: InputDecoration(labelText: tr('Пароли нав'))),
        const SizedBox(height: 12),
        GhostButton('Иваз кардан', () async {
          final pp = passwordProblem(_newPass.text);
          if (pp != null) {
            toast(context, pp, error: true);
            return;
          }
          try {
            await db.auth.updateUser(UserAttributes(password: _newPass.text));
            _newPass.clear();
            if (mounted) toast(context, 'Парол иваз шуд');
          } catch (e) {
            if (mounted) toast(context, authError(e), error: true);
          }
        }),
        const SizedBox(height: 28),
        GhostButton('Нест кардани ҳисоб', () async {
          final ok = await showDialog<bool>(
            context: context,
            builder: (c) => AlertDialog(
              title: T('Ҳисоб нест карда шавад?'),
              content: T('Дархост ба мағоза фиристода мешавад. Ҳисоб ва маълумоти шумо дар давоми 30 рӯз нест карда мешаванд.'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(c, false), child: T('Бекор')),
                TextButton(onPressed: () => Navigator.pop(c, true), child: T('Тасдиқ', style: const TextStyle(color: C.danger))),
              ],
            ),
          );
          if (ok != true) return;
          try {
            await db.from('deletion_requests').insert({'reason': 'app'});
            if (mounted) toast(context, 'Дархост фиристода шуд');
          } catch (_) {
            if (mounted) toast(context, 'Хатогӣ. Боз кӯшиш кунед.', error: true);
          }
        }, color: C.danger, icon: Icons.delete_outline_rounded),
      ]),
    );
  }
}
