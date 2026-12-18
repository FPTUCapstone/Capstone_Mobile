final _postcode = RegExp(r',?\s+\d{5,6}(?=\s*(?:,|$))');

/// "…, Đà Nẵng, 550000, Việt Nam" → "…, Đà Nẵng, Việt Nam". House numbers keep
/// their digits (BUG-13).
String withoutPostcode(String address) => address.replaceAll(_postcode, '');
