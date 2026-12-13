import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme.dart';
import '../widgets.dart';

/// Панели админ — танҳо барои соҳиби мағоза. Ҳамаи санҷишҳои ҳуқуқ дар сервер (RLS ва RPC) аст;
/// ин ҷо танҳо интерфейс.

/// Хатои серверро ба забони одамӣ табдил медиҳад.
String adminError(Object e) {
  final msg = e is PostgrestException ? e.message : (e is StorageException ? e.message : '$e');
  if (msg.contains('forbidden') || msg.contains('permission denied') || msg.contains('row-level security')) {
    return 'Дастрасӣ нест — шумо бояд соҳиби мағоза бошед.';
  }
  if (msg.startsWith('invalid_transition')) return 'Ин ҳолатро аз ҳолати ҳозира гузоштан мумкин нест.';
  if (msg.contains('duplicate key')) return 'Ин аллакай вуҷуд дорад (рамз ё ном такрор аст).';
  if (msg.contains('invalid_stock')) return 'Миқдори анбор бояд аз 0 то 100 000 бошад.';
  if (msg.contains('product_not_found')) return 'Аввал маҳсулотро нигоҳ доред.';
  if (msg.contains('order_not_found')) return 'Фармоиш ёфт нашуд.';
  if (msg.contains('invalid_phone')) return 'Рақами телефон нодуруст аст (9–15 рақам).';
  if (msg.contains('invalid_email')) return 'Почта нодуруст аст.';
  if (msg.contains('invalid_telegram')) return 'Telegram: номи корбар (4–32 ҳарфи лотинӣ) ё https://t.me/…';
  if (msg.contains('invalid_url')) return 'Пайванд нодуруст аст (https://…).';
  if (msg.contains('discount_codes_code_check') || msg.contains('code ~')) {
    return 'Рамз: 3–30 ҳарфи лотинии калон, рақам, - ё _.';
  }
  if (msg.contains('violates check constraint')) return 'Баъзе қиматҳо нодурустанд. Майдонҳоро санҷед.';
  if (msg.contains('SocketException') || msg.contains('ClientException') || msg.contains('Failed host lookup')) {
    return 'Интернет нест. Пайвастро санҷед.';
  }
  return 'Хатогӣ: ${msg.length > 160 ? msg.substring(0, 160) : msg}';
}

/// Амалро иҷро мекунад, натиҷаро бо паём нишон медиҳад. true — агар бомуваффақият.
Future<bool> adminRun(BuildContext context, Future<void> Function() fn, {String? ok}) async {
  try {
    await fn();
    if (ok != null && context.mounted) toast(context, ok);
    return true;
  } catch (e) {
    if (context.mounted) toast(context, adminError(e), error: true);
    return false;
  }
}

Future<bool> confirmDialog(BuildContext context, String title, String body, {String yes = 'Ҳа', bool danger = true}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: C.surface,
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
      content: Text(body, style: const TextStyle(color: C.sub, height: 1.4)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Не', style: TextStyle(color: C.sub))),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: danger ? C.dangerFill : C.primary),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(yes, style: TextStyle(color: danger ? C.text : C.onPrimary)),
        ),
      ],
    ),
  );
  return r == true;
}

/// Майдони матн барои шаклҳои админ.
class AdminField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final IconData? icon;
  final bool number;
  final bool multiline;
  final String? hint;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;
  const AdminField(this.controller, this.label,
      {super.key, this.icon, this.number = false, this.multiline = false, this.hint, this.validator, this.onChanged});

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: number ? TextInputType.number : (multiline ? TextInputType.multiline : TextInputType.text),
      inputFormatters: number ? [FilteringTextInputFormatter.digitsOnly] : null,
      minLines: multiline ? 2 : 1,
      maxLines: multiline ? 6 : 1,
      validator: validator,
      onChanged: onChanged,
      decoration: InputDecoration(labelText: label, hintText: hint, prefixIcon: icon == null ? null : Icon(icon, size: 20)),
    );
  }
}

/// Сарлавҳаи гурӯҳ дар шакл.
class AdminSection extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final String? sub;
  const AdminSection(this.title, this.children, {super.key, this.sub});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, letterSpacing: 0.2)),
        if (sub != null) ...[
          const SizedBox(height: 3),
          Text(sub!, style: const TextStyle(fontSize: 12, color: C.sub)),
        ],
        const SizedBox(height: 10),
        for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 10), children[i]],
      ]),
    );
  }
}

/// Тамғаи хурди ранга (ҳолат, «фаъол» ва ғ.).
class Pill extends StatelessWidget {
  final String text;
  final Color color;
  final bool filled;
  const Pill(this.text, {super.key, this.color = C.primary, this.filled = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: filled ? color.withValues(alpha: 0.22) : Colors.transparent,
        border: Border.all(color: color.withValues(alpha: 0.7)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(text, style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w700)),
    );
  }
}

/// Ранги ҳолати фармоиш.
Color statusColor(String s) => switch (s) {
      'new' => C.primary,
      'confirmed' || 'processing' || 'packed' => const Color(0xFFD9B26F),
      'shipped' => const Color(0xFFB8A2D9),
      'delivered' => C.success,
      'cancelled' || 'returned' => C.danger,
      _ => C.sub,
    };

/// Экрани холӣ / боркунӣ / хато — якхела дар ҳамаи бахшҳо.
class AdminLoad extends StatelessWidget {
  final bool loading;
  final String? error;
  final VoidCallback onRetry;
  final Widget child;
  const AdminLoad({super.key, required this.loading, required this.error, required this.onRetry, required this.child});

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator(color: C.primary));
    if (error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off_rounded, size: 40, color: C.danger),
            const SizedBox(height: 12),
            Text(error!, textAlign: TextAlign.center, style: const TextStyle(color: C.sub)),
            const SizedBox(height: 16),
            GhostButton('Боз кӯшиш', onRetry, icon: Icons.refresh_rounded),
          ]),
        ),
      );
    }
    return child;
  }
}

/// Сана ба шакли «14.12.2026 09:30» (вақти маҳаллӣ).
String adminDate(dynamic v, {bool time = true}) {
  final d = DateTime.tryParse('${v ?? ''}')?.toLocal();
  if (d == null) return '—';
  String two(int n) => n.toString().padLeft(2, '0');
  final day = '${two(d.day)}.${two(d.month)}.${d.year}';
  return time ? '$day ${two(d.hour)}:${two(d.minute)}' : day;
}

/// Барои ID-и маҳсулоти нав: лотинӣ, бе фосила.
String slugify(String name) {
  const map = {
    'а': 'a', 'б': 'b', 'в': 'v', 'г': 'g', 'ғ': 'gh', 'д': 'd', 'е': 'e', 'ё': 'yo', 'ж': 'zh', 'з': 'z', 'и': 'i',
    'ӣ': 'i', 'й': 'y', 'к': 'k', 'қ': 'q', 'л': 'l', 'м': 'm', 'н': 'n', 'о': 'o', 'п': 'p', 'р': 'r', 'с': 's',
    'т': 't', 'у': 'u', 'ӯ': 'u', 'ф': 'f', 'х': 'kh', 'ҳ': 'h', 'ч': 'ch', 'ҷ': 'j', 'ш': 'sh', 'щ': 'sh', 'ъ': '',
    'ы': 'y', 'ь': '', 'э': 'e', 'ю': 'yu', 'я': 'ya',
  };
  final b = StringBuffer();
  for (final ch in name.toLowerCase().split('')) {
    final m = map[ch];
    if (m != null) {
      b.write(m);
    } else if (RegExp(r'[a-z0-9]').hasMatch(ch)) {
      b.write(ch);
    } else {
      b.write('-');
    }
  }
  final s = b.toString().replaceAll(RegExp(r'-+'), '-').replaceAll(RegExp(r'^-|-$'), '');
  final base = s.isEmpty ? 'item' : (s.length > 24 ? s.substring(0, 24) : s);
  return '$base-${DateTime.now().millisecondsSinceEpoch.toRadixString(36).substring(4)}';
}

/// Обуна ба тағйироти ҷадвал (Realtime); ҳангоми dispose бояд cancel карда шавад.
/// false — бе пайвасти зинда (дар санҷишҳои экран).
bool adminRealtimeEnabled = true;

RealtimeChannel? adminLive(String name, String table, VoidCallback onChange) {
  if (!adminRealtimeEnabled) return null;
  return Supabase.instance.client
      .channel('admin-$name-${DateTime.now().microsecondsSinceEpoch}')
      .onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: table, callback: (_) => onChange())
      .subscribe();
}

void adminUnlive(RealtimeChannel? c) {
  if (c != null) unawaited(Supabase.instance.client.removeChannel(c).then((_) {}, onError: (_) {}));
}

/// Таймери «интизор» барои ҷустуҷӯ, то ҳар ҳарф дархост нафиристад.
class Debounce {
  final Duration delay;
  Timer? _t;
  Debounce([this.delay = const Duration(milliseconds: 350)]);
  void call(VoidCallback f) {
    _t?.cancel();
    _t = Timer(delay, f);
  }

  void cancel() => _t?.cancel();
}
