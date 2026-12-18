import 'package:eventpass/core/pricing.dart';
import 'package:eventpass/core/rich_text.dart';
import 'package:eventpass/core/validation.dart';
import 'package:eventpass/organizer/seat_designer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('validation follows the backend', () {
    test('phone', () {
      expect(Rules.phone('091 234.5678'), isNull);
      expect(Rules.phone('+84912345678'), isNull);
      expect(Rules.phone('0212345678'), isNotNull);
      expect(Rules.phone(''), isNull);
      expect(Rules.phone('', required: true), isNotNull);
    });
    test('password needs 12 characters, an upper-case letter and a digit', () {
      expect(Rules.password('Matkhau12345'), isNull);
      expect(Rules.password('matkhau12345'), isNotNull);
      expect(Rules.password('Matkhau1234'), isNotNull);
    });
    test('names and national ids', () {
      expect(Rules.personName('  Nguyễn   Văn Ánh '), isNull);
      expect(Rules.personName('User 123'), isNotNull);
      expect(Rules.nationalId('079099001234'), isNull);
      expect(Rules.nationalId('07909900123'), isNotNull);
    });
    test('check throws the first message', () {
      expect(() => check([null, 'một', 'hai']), throwsA(isA<FormError>().having((e) => e.message, 'message', 'một')));
      check([null, null]);
    });
  });

  test('compact prices on promotion badges', () {
    expect(compactVnd(50000), '50K');
    expect(compactVnd(1500000), '1,5M');
  });

  group('rich text', () {
    test('old markdown becomes HTML and is escaped', () {
      expect(legacyTextToHtml('## Lưu ý\n- Mang **CCCD**\n- <b>x</b>'), '<h3>Lưu ý</h3><ul><li>Mang <strong>CCCD</strong></li><li>&lt;b&gt;x&lt;/b&gt;</li></ul>');
    });
    test('an empty editor has no text', () => expect(richTextToPlain('<p><br></p>'), ''));
  });

  group('seat map designer', () {
    test('a blank hall has a centre aisle', () {
      final d = HallDraft.blank();
      expect(d.countOf(d.zones.first.key), 10 * 17);
      expect(d.cells[(0, 9)], isNull);
    });
    test('payload needs prices, then carries every cell', () {
      final d = HallDraft.blank();
      expect(d.toPayload, throwsA(isA<FormError>()));
      d.zones.first.price = '250000';
      final zone = (d.toPayload()['zones'] as List).single as Map;
      expect(zone['price'], 250000);
      expect(zone['cells'], hasLength(170));
      expect(zone.containsKey('capacity'), isFalse);
    });
    test('a template carries no price and opens as the same hall', () {
      final d = HallDraft.blank();
      final template = d.toTemplate();
      expect(((template['zones'] as List).single as Map).containsKey('price'), isFalse);
      expect(HallDraft.fromTemplate(template).cells.length, d.cells.length);
    });
  });
}
