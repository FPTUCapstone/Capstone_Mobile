/// Dấu tiếng Việt ở cả dạng dựng sẵn (NFC) và tổ hợp (NFD).
final _vietnamese = RegExp(
  '[àáảãạăằắẳẵặâầấẩẫậđèéẻẽẹêềếểễệìíỉĩịòóỏõọôồốổỗộơờớởỡợùúủũụưừứửữựỳýỷỹỵ'
  '̛̣̀́̂̃̆̉]',
  caseSensitive: false,
);

/// Server or technical text is shown only when it is already Vietnamese.
/// Anything else returns null so the caller's Vietnamese fallback is used.
String? vietnameseText(Object? value) =>
    value is String && _vietnamese.hasMatch(value) ? value : null;
