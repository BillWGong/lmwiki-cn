/// JSON 读取工具。
///
/// 约定（`docs/DATA_MODEL.md` 5.3）：
/// - 字段名 camelCase；缺字段为 null，不写哨兵值；
/// - 枚举序列化为字符串；反序列化遇到未知值保留原始字符串，由调用方决定降级；
/// - 时间统一 `toUtc().toIso8601String()`。
library;

/// 反序列化后的 JSON 对象类型。
typedef JsonMap = Map<String, Object?>;

/// 结构化错误：JSON 字段类型或必填项不合法。
class JsonFormatException implements Exception {
  const JsonFormatException(this.path, this.message);

  final String path;
  final String message;

  @override
  String toString() => 'JsonFormatException($path): $message';
}

/// 一个字段的“解码结果”：已知值或未知原始字符串。
class Decoded<T> {
  const Decoded.known(this.value) : raw = null;
  const Decoded.unknown(this.raw) : value = null;

  final T? value;
  final String? raw;

  bool get isKnown => value != null;
}

String? readString(JsonMap json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is String) return value;
  throw JsonFormatException(key, '期望 String，实际 ${value.runtimeType}');
}

String requireString(JsonMap json, String key) {
  final value = readString(json, key);
  if (value == null) {
    throw JsonFormatException(key, '缺少必填字段');
  }
  return value;
}

int? readInt(JsonMap json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.toInt();
  throw JsonFormatException(key, '期望 int，实际 ${value.runtimeType}');
}

int requireInt(JsonMap json, String key) {
  final value = readInt(json, key);
  if (value == null) {
    throw JsonFormatException(key, '缺少必填字段');
  }
  return value;
}

bool? readBool(JsonMap json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is bool) return value;
  throw JsonFormatException(key, '期望 bool，实际 ${value.runtimeType}');
}

bool readBoolOrFalse(JsonMap json, String key) => readBool(json, key) ?? false;

double? readDouble(JsonMap json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is num) return value.toDouble();
  throw JsonFormatException(key, '期望 num，实际 ${value.runtimeType}');
}

DateTime? readDateTime(JsonMap json, String key) {
  final raw = readString(json, key);
  if (raw == null) return null;
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) {
    throw JsonFormatException(key, '无法解析时间：$raw');
  }
  return parsed.toUtc();
}

List<String> readStringList(JsonMap json, String key) {
  final value = json[key];
  if (value == null) return const <String>[];
  if (value is List) {
    return value.map((dynamic item) {
      if (item is String) return item;
      throw JsonFormatException(key, '列表元素期望 String，实际 ${item.runtimeType}');
    }).toList(growable: false);
  }
  throw JsonFormatException(key, '期望 List，实际 ${value.runtimeType}');
}

List<JsonMap> readObjectList(JsonMap json, String key) {
  final value = json[key];
  if (value == null) return const <JsonMap>[];
  if (value is List) {
    return value.map((dynamic item) {
      if (item is JsonMap) return item;
      if (item is Map) return item.cast<String, Object?>();
      throw JsonFormatException(key, '列表元素期望对象，实际 ${item.runtimeType}');
    }).toList(growable: false);
  }
  throw JsonFormatException(key, '期望 List，实际 ${value.runtimeType}');
}

/// 把枚举的 wire 值解码为枚举；未知值返回 [Decoded.unknown] 并保留原始字符串。
Decoded<T> decodeEnum<T extends Enum>(
  String? raw,
  Map<String, T> byWire,
) {
  if (raw == null) return Decoded<T>.unknown(null);
  final match = byWire[raw];
  if (match == null) return Decoded<T>.unknown(raw);
  return Decoded<T>.known(match);
}

/// 未知值降级：优先返回默认值，同时保留原始字符串。
T decodeEnumOrDefault<T extends Enum>(
  String? raw,
  Map<String, T> byWire,
  T fallback,
) {
  final decoded = decodeEnum(raw, byWire);
  return decoded.value ?? fallback;
}

DateTime requireUtc(DateTime value) => value.toUtc();
