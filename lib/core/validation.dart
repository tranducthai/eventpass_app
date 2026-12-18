import 'i18n.dart';
import 'format.dart';

/// Form checks: the same rules as the backend and apps/web/src/lib/validation.ts, shown before a round trip.
/// Each rule returns a message or null; [check] throws the first one.
class FormError implements Exception {
  final String message;
  FormError(this.message);
  @override
  String toString() => message;
}

void check(List<String?> errors) {
  for (final e in errors) {
    if (e != null && e.isNotEmpty) throw FormError(e);
  }
}

/// "091 234.5678" -> "0912345678"
String normalizePhone(String v) => v.replaceAll(RegExp(r'[\s.\-()]'), '');

final hexToken = RegExp(r'^[0-9a-f]{64}$', caseSensitive: false);

class Rules {
  static final _vnPhone = RegExp(r'^(0|\+84)(3|5|7|8|9)\d{8}$');
  static final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');
  static final _personName = RegExp(r"^\p{L}[\p{L}\s.'\-]*$", unicode: true);
  static final _password = RegExp(r'^(?=.*\p{Lu})(?=.*\d).{12,72}$', unicode: true);
  static final _nationalId = RegExp(r'^\d{12}$');

  static String? length(String v, String label, int min, int max) {
    final n = v.trim().length;
    return n < min || n > max ? tr('{{label}} từ {{min}} đến {{max}} ký tự', {'label': label, 'min': min, 'max': max}) : null;
  }

  static String? email(String v) => _email.hasMatch(v.trim()) && v.trim().length <= 254 ? null : tr('Email không đúng định dạng');

  static String? phone(String value, {bool required = false}) {
    final v = normalizePhone(value);
    if (v.isEmpty) return required ? tr('Vui lòng nhập số điện thoại') : null;
    return _vnPhone.hasMatch(v) ? null : tr('Số điện thoại không hợp lệ');
  }

  static String? personName(String value) {
    final v = cleanName(value);
    if (v.length < 2 || v.length > 100) return tr('Họ tên từ 2 đến 100 ký tự');
    return _personName.hasMatch(v) ? null : tr('Họ tên chỉ gồm chữ cái và khoảng trắng');
  }

  static String? password(String v) => _password.hasMatch(v) ? null : tr('Mật khẩu ít nhất 12 ký tự, có chữ hoa và số');
  static String? confirm(String v, String original) => v == original ? null : tr('Mật khẩu nhập lại không khớp');
  static String? nationalId(String v) => _nationalId.hasMatch(v) ? null : tr('Số CCCD gồm đúng 12 chữ số');

  static String? integer(String value, String label, int min, int max, {bool optional = false}) {
    if (value.isEmpty && optional) return null;
    final n = int.tryParse(value);
    if (n == null) return tr('{{label}} phải là số nguyên', {'label': label});
    if (n < min || n > max) return tr('{{label}} từ {{v1}} đến {{v2}}', {'label': label, 'v1': formatNumber(min), 'v2': formatNumber(max)});
    return null;
  }

  static String? money(String value, String label, {int max = 1000000000}) {
    if (value.isEmpty) return tr('Vui lòng nhập {{label}}', {'label': label});
    final n = int.tryParse(value);
    if (n == null) return tr('{{label}} phải là số nguyên (đồng)', {'label': label});
    if (n < 0) return tr('{{label}} không được âm', {'label': label});
    if (n > max) return tr('{{label}} tối đa {{v1}}đ', {'label': label, 'v1': formatNumber(max)});
    return null;
  }

  static String? future(DateTime? v, String label) {
    if (v == null) return tr('Vui lòng chọn {{label}}', {'label': label});
    return v.isAfter(DateTime.now()) ? null : tr('{{label}} phải sau thời điểm hiện tại', {'label': label});
  }

  static String? after(DateTime? later, DateTime? earlier, String message) =>
      later != null && earlier != null && !later.isAfter(earlier) ? message : null;

  static String? maxSpanDays(DateTime? a, DateTime? b, int days, String message) =>
      a != null && b != null && b.difference(a) > Duration(days: days) ? message : null;
}

String cleanName(String v) => v.trim().replaceAll(RegExp(r'\s+'), ' ');
