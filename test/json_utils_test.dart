import 'package:flutter_test/flutter_test.dart';

import 'package:aux_player/models/json_utils.dart';

/// G6: тесты толерантного разбора JSON (D6).
///
/// Раньше модели делали жёсткие касты `as int` / `as String`, и любое
/// изменение типа на бэкенде роняло весь список. Эти тесты фиксируют
/// контракт хелперов: они никогда не бросают и всегда дают осмысленное
/// значение.
void main() {
  group('asInt', () {
    test('принимает int как есть', () {
      expect(asInt(42), 42);
      expect(asInt(-7), -7);
      expect(asInt(0), 0);
    });

    test('приводит double к int', () {
      expect(asInt(42.9), 42);
      expect(asInt(-3.2), -3);
    });

    test('разбирает строку', () {
      expect(asInt('42'), 42);
      expect(asInt(' 42 '), 42);
      expect(asInt('42.7'), 42);
    });

    test('bool превращается в 0/1', () {
      expect(asInt(true), 1);
      expect(asInt(false), 0);
    });

    test('мусор и null дают fallback', () {
      expect(asInt(null), 0);
      expect(asInt(''), 0);
      expect(asInt('abc'), 0);
      expect(asInt(<String, dynamic>{}), 0);
      expect(asInt(null, fallback: 99), 99);
    });

    test('не бросает на бесконечности', () {
      expect(asInt(double.infinity), 0);
      expect(asInt(double.nan), 0);
    });
  });

  group('asIntOrNull', () {
    test('возвращает null вместо fallback', () {
      expect(asIntOrNull(null), isNull);
      expect(asIntOrNull(''), isNull);
      expect(asIntOrNull('abc'), isNull);
    });

    test('корректные значения разбирает', () {
      expect(asIntOrNull('15'), 15);
      expect(asIntOrNull(15.6), 15);
      expect(asIntOrNull(15), 15);
    });
  });

  group('asDouble', () {
    test('принимает int и double', () {
      expect(asDouble(3), 3.0);
      expect(asDouble(3.5), 3.5);
    });

    test('разбирает строку', () {
      expect(asDouble('3.5'), 3.5);
      expect(asDouble(' 2 '), 2.0);
    });

    test('мусор даёт fallback', () {
      expect(asDouble(null), 0.0);
      expect(asDouble('abc'), 0.0);
      expect(asDouble(null, fallback: 1.5), 1.5);
    });
  });

  group('asStringOrNull', () {
    test('обрезает пробелы', () {
      expect(asStringOrNull('  hello  '), 'hello');
    });

    test('пустые и «нулевые» строки → null', () {
      expect(asStringOrNull(''), isNull);
      expect(asStringOrNull('   '), isNull);
      expect(asStringOrNull('null'), isNull);
      expect(asStringOrNull('undefined'), isNull);
      expect(asStringOrNull(null), isNull);
    });

    test('числа и bool превращает в строку', () {
      expect(asStringOrNull(42), '42');
      expect(asStringOrNull(true), 'true');
    });

    test('объекты → null', () {
      expect(asStringOrNull(<String, dynamic>{}), isNull);
      expect(asStringOrNull(<dynamic>[]), isNull);
    });
  });

  group('asString', () {
    test('возвращает fallback вместо null', () {
      expect(asString(null), '');
      expect(asString(null, fallback: 'x'), 'x');
      expect(asString('ok'), 'ok');
    });
  });

  group('asBool', () {
    test('принимает bool', () {
      expect(asBool(true), isTrue);
      expect(asBool(false), isFalse);
    });

    test('числа: 0 = false, остальное = true', () {
      expect(asBool(0), isFalse);
      expect(asBool(1), isTrue);
      expect(asBool(-5), isTrue);
    });

    test('строки true/1/yes и false/0/no', () {
      expect(asBool('true'), isTrue);
      expect(asBool('TRUE'), isTrue);
      expect(asBool('1'), isTrue);
      expect(asBool('yes'), isTrue);
      expect(asBool('false'), isFalse);
      expect(asBool('0'), isFalse);
      expect(asBool('no'), isFalse);
      expect(asBool(''), isFalse);
    });

    test('мусор даёт fallback', () {
      expect(asBool(null), isFalse);
      expect(asBool('maybe'), isFalse);
      expect(asBool(null, fallback: true), isTrue);
    });
  });
}
