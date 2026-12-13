import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shuman/i18n.dart';
import 'package:shuman/models.dart';
import 'package:shuman/theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await I18n.load();
    await Catalog.load();
  });

  tearDown(() => I18n.setLang('tg'));

  group('нарх ва расонидан', () {
    test('формати пул', () {
      expect(money(1500), '1 500 смн');
      expect(money(20), '20 смн');
    });

    test('расонидан ройгон аз ҳадд', () {
      const z = Zone('Душанбе', 20, 500);
      expect(z.deliveryFor(100), 20);
      expect(z.deliveryFor(500), 0);
      expect(const Zone('Хуҷанд', 30, 0).deliveryFor(99999), 30); // 0 = ҳеҷ гоҳ ройгон нест
    });

    test('минтақаи ғайрифаъол рад мешавад', () {
      expect(Zone.fromRow({'name': 'X', 'fee': 10, 'active': false}), isNull);
      expect(Zone.fromRow({'name': '', 'fee': 10}), isNull);
      expect(Zone.fromRow({'name': 'Душанбе', 'fee': '15', 'free_from': 300})!.fee, 15);
    });
  });

  group('сабад', () {
    test('CartItem: JSON рафту омад', () {
      final c = CartItem('p1', 'black', 'M', 3);
      final back = CartItem.fromJson(c.toJson())!;
      expect(back.same('p1', 'black', 'M'), isTrue);
      expect(back.qty, 3);
      expect(CartItem.fromJson('нодуруст'), isNull);
    });
  });

  group('маҳсулот', () {
    test('сатри нодуруст рад мешавад', () {
      expect(Product.fromRow({'id': '', 'name': 'X'}), isNull);
      expect(Product.fromRow({'id': 'a', 'name': ''}), isNull);
    });

    test('арзишҳои пешфарз ва тахфиф', () {
      final p = Product.fromRow({'id': 'a', 'name': 'Футболка', 'price': 100, 'old_price': 200, 'garment': '???'})!;
      expect(p.garment, 'tshirt');
      expect(p.discount, 50);
      expect(p.colors, isNotEmpty);
      expect(p.sizes, isNotEmpty);
      expect(p.image(), startsWith('assets/products/'));
    });

    test('нархи манфӣ қабул намешавад', () {
      expect(Product.fromRow({'id': 'a', 'name': 'X', 'price': -5})!.price, 0);
    });
  });

  group('фармоиш', () {
    test('қадамҳои ҳолат', () {
      expect(stepIndex('new'), 0);
      expect(stepIndex('packed'), 1);
      expect(stepIndex('delivered'), 3);
      expect(stepIndex('номаълум'), 0);
      for (final s in customerSteps) {
        expect(statusLabels.containsKey(s), isTrue);
      }
    });
  });

  group('тарҷума', () {
    test('русӣ ва англисӣ', () {
      I18n.setLang('ru');
      expect(tr('Хитҳо'), 'Хиты');
      I18n.setLang('en');
      expect(tr('Хитҳо'), 'Bestsellers');
      I18n.setLang('tg');
      expect(tr('Хитҳо'), 'Хитҳо');
    });

    test('қолиб бо {} — аввал тарҷума, баъд рақам', () {
      I18n.setLang('ru');
      final s = tr('Дар анбор кофӣ нест: {}. Миқдорро кам кунед ё онро хориҷ кунед.').replaceFirst('{}', 'M');
      expect(s, startsWith('Недостаточно на складе: M'));
    });

    // Ҳар матни тоҷикӣ дар код бояд тарҷума дошта бошад — вагарна дар русӣ/англисӣ тоҷикӣ мебарояд.
    test('ҳамаи матнҳои барнома тарҷума доранд', () {
      final cyr = RegExp('[ӣӯқҳҷғ]|[А-Яа-я]');
      final lit = RegExp(r"'((?:[^'\\\n]|\\.)*)'");
      final skip = {'Тоҷикӣ', 'Русский', 'смн'};
      final missing = <String>[];
      // тарҷума ҳаст, агар ақаллан дар як забон фарқ кунад («Чат» дар русӣ ҳамон «Чат» аст)
      bool translated(String t) {
        I18n.setLang('ru');
        final ru = tr(t);
        I18n.setLang('en');
        final en = tr(t);
        return ru != t || en != t;
      }

      // панели админ танҳо барои соҳиби мағоза аст ва бо тоҷикӣ навишта шудааст
      bool isAdmin(File f) => f.path.replaceAll(r'\\', '/').contains('/admin/');
      for (final f in Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart') && !isAdmin(f))) {
        final src = f.readAsStringSync().replaceAll(RegExp(r'^\s*//.*$', multiLine: true), '');
        // сатрҳои пайваста ('...' '...') як матн ҳастанд
        final joined = src.replaceAll(RegExp(r"'\s*\n\s*'"), '');
        for (final m in lit.allMatches(joined)) {
          final t = m.group(1)!.replaceAll(r'\n', '\n');
          if (!cyr.hasMatch(t) || t.contains(r'$') || t.startsWith('[') || skip.contains(t)) continue;
          if (!translated(t)) missing.add('${f.path}: $t');
        }
      }
      expect(missing, isEmpty, reason: 'Тарҷума нест:\n${missing.join('\n')}');
    });
  });
}
