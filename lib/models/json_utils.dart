/// D6: толерантные приведения типов при разборе JSON.
///
/// Раньше модели делали жёсткие касты вида `json['id'] as int`. Если бэкенд
/// менял тип поля (например, `id` приходил строкой `"42"`), каст бросал
/// `TypeError`, и весь список/экран обнулялся. Эти хелперы принимают любое
/// разумное представление и никогда не бросают исключение.
library;

/// Приводит значение к `int`. Поддерживает `int`, `double`, `String`
/// (`"42"`, `"42.0"`), `bool` (1/0). Возвращает [fallback] при неудаче.
int asInt(dynamic value, {int fallback = 0}) {
  if (value == null) return fallback;
  if (value is int) return value;
  if (value is double) return value.isFinite ? value.toInt() : fallback;
  if (value is bool) return value ? 1 : 0;
  if (value is String) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return fallback;
    final direct = int.tryParse(trimmed);
    if (direct != null) return direct;
    final asDouble = double.tryParse(trimmed);
    if (asDouble != null && asDouble.isFinite) return asDouble.toInt();
  }
  return fallback;
}

/// Приводит значение к `int?` — `null`, если привести не удалось.
int? asIntOrNull(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is double) return value.isFinite ? value.toInt() : null;
  if (value is bool) return value ? 1 : 0;
  if (value is String) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    final direct = int.tryParse(trimmed);
    if (direct != null) return direct;
    final asDouble = double.tryParse(trimmed);
    if (asDouble != null && asDouble.isFinite) return asDouble.toInt();
  }
  return null;
}

/// Приводит значение к `double`. Возвращает [fallback] при неудаче.
double asDouble(dynamic value, {double fallback = 0.0}) {
  if (value == null) return fallback;
  if (value is double) return value.isFinite ? value : fallback;
  if (value is int) return value.toDouble();
  if (value is String) {
    final parsed = double.tryParse(value.trim());
    if (parsed != null && parsed.isFinite) return parsed;
  }
  return fallback;
}

/// Приводит значение к `String?`. Числа и bool превращаются в строку,
/// пустые строки и `"null"`/`"undefined"` — в `null`.
String? asStringOrNull(dynamic value) {
  if (value == null) return null;
  if (value is String) {
    final trimmed = value.trim();
    if (trimmed.isEmpty || trimmed == 'null' || trimmed == 'undefined') {
      return null;
    }
    return trimmed;
  }
  if (value is num || value is bool) return value.toString();
  return null;
}

/// Приводит значение к `String`, подставляя [fallback] вместо пустого.
String asString(dynamic value, {String fallback = ''}) {
  return asStringOrNull(value) ?? fallback;
}

/// Приводит значение к `bool`. Строки `"true"`/`"1"`/`"yes"` — истина.
bool asBool(dynamic value, {bool fallback = false}) {
  if (value == null) return fallback;
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final lower = value.trim().toLowerCase();
    if (lower == 'true' || lower == '1' || lower == 'yes') return true;
    if (lower == 'false' || lower == '0' || lower == 'no' || lower.isEmpty) {
      return false;
    }
  }
  return fallback;
}
