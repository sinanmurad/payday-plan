import 'package:intl/intl.dart';

import 'recurrence.dart';

/// Tutarların yazılması ve okunması. Hesaplarda ondalık sayı kullanılmaz;
/// her tutar para biriminin en küçük birimiyle tamsayıdır.
class Money {
  Money(this.currency, this.locale)
      : digits = digitsOf(currency),
        _withCents = NumberFormat.simpleCurrency(
          locale: _style(currency, locale),
          name: currency,
          decimalDigits: digitsOf(currency),
        ),
        _whole = NumberFormat.simpleCurrency(
          locale: _style(currency, locale),
          name: currency,
          decimalDigits: 0,
        );

  /// Latin Amerika'da ve ABD'de İspanyolca tutar "$1,296" yazılır.
  static String _style(String currency, String locale) =>
      locale == 'es' && const {'MXN', 'USD', 'PEN', 'GTQ', 'DOP'}.contains(currency)
          ? 'es_MX'
          : locale;

  final String currency;
  final String locale;
  final int digits;
  final NumberFormat _withCents;
  final NumberFormat _whole;

  /// Girilebilecek en büyük tutar (en küçük birimle).
  static const int maxAmount = 100000000000;

  static int digitsOf(String currency) => switch (currency) {
        'JPY' || 'KRW' || 'CLP' || 'PYG' || 'ISK' || 'VND' => 0,
        'KWD' || 'BHD' || 'OMR' || 'JOD' || 'TND' => 3,
        _ => 2,
      };

  int get unit => unitOf(currency);

  static int unitOf(String currency) =>
      switch (digitsOf(currency)) { 0 => 1, 3 => 1000, _ => 100 };

  String get symbol =>
      (locale.startsWith('ar') ? _arabicSymbols[currency] : null) ??
      _whole.currencySymbol;

  static const _arabicSymbols = {
    'SAR': 'ر.س', 'AED': 'د.إ', 'QAR': 'ر.ق', 'KWD': 'د.ك', 'BHD': 'د.ب', //
    'OMR': 'ر.ع', 'JOD': 'د.أ', 'EGP': 'ج.م', 'MAD': 'د.م', 'TND': 'د.ت',
  };

  /// Kuruş varsa gösterir, yoksa göstermez.
  String format(int amount) => _format(amount);

  String _format(int amount, {String plus = ''}) {
    final whole = amount % unit == 0;
    if (locale.startsWith('ar')) {
      // Arapçada eksi işareti rakamın soluna düşsün: yön işareti + rakam.
      final sign = amount < 0 ? '-' : plus;
      final number = NumberFormat.decimalPatternDigits(
        locale: 'en',
        decimalDigits: whole ? 0 : digits,
      ).format(amount.abs() / unit);
      return '\u200E$sign$number\u00A0$symbol';
    }
    return plus +
        (whole
            ? _whole.format(amount ~/ unit)
            : _withCents.format(amount / unit));
  }

  /// "Güvenle harca" gibi rakamlar: aşağı yuvarlanmış tam tutar.
  String formatFloor(int amount) =>
      _format(amount <= 0 ? 0 : amount ~/ unit * unit);

  String formatMinus(int amount) => format(-amount);
  String formatPlus(int amount) => _format(amount, plus: '+');

  /// Metin kutusunda düzenlenecek hali: simgesiz ve gruplamasız.
  String toField(int amount) {
    final negative = amount < 0;
    final abs = amount.abs();
    final whole = abs ~/ unit;
    final rest = abs % unit;
    final text =
        rest == 0 ? '$whole' : '$whole$_decimal${'$rest'.padLeft(digits, '0')}';
    return negative ? '-$text' : text;
  }

  String get _decimal => _withCents.symbols.DECIMAL_SEP == ',' ? ',' : '.';

  /// Kullanıcının yazdığını okur; anlaşılmazsa null.
  /// "1.140", "1,140", "1 140,50", "١٬١٤٠" hepsi doğru okunur.
  int? parse(String text) {
    final buffer = StringBuffer();
    var negative = false;
    for (final rune in text.runes) {
      final c = String.fromCharCode(rune);
      if (rune >= 0x30 && rune <= 0x39) {
        buffer.write(c);
      } else if (rune >= 0x660 && rune <= 0x669) {
        buffer.write(rune - 0x660);
      } else if (rune >= 0x6F0 && rune <= 0x6F9) {
        buffer.write(rune - 0x6F0);
      } else if (rune >= 0xFF10 && rune <= 0xFF19) {
        buffer.write(rune - 0xFF10);
      } else if (c == ',' || c == '.') {
        buffer.write(c);
      } else if (c == '٫') {
        buffer.write('.');
      } else if (c == '-' || c == '−') {
        negative = true;
      }
    }
    final raw = buffer.toString();
    if (!raw.contains(RegExp(r'\d'))) return null;

    final lastDot = raw.lastIndexOf('.');
    final lastComma = raw.lastIndexOf(',');
    var decimalAt = -1;
    if (lastDot >= 0 && lastComma >= 0) {
      decimalAt = lastDot > lastComma ? lastDot : lastComma;
    } else {
      final at = lastDot > lastComma ? lastDot : lastComma;
      if (at >= 0 && raw.indexOf(raw[at]) == at) {
        final after = raw.length - at - 1;
        final isGroup = after == 3 && !(digits == 3 && raw[at] == _decimal);
        if (!isGroup) decimalAt = at;
      }
    }
    final wholeText = (decimalAt < 0 ? raw : raw.substring(0, decimalAt))
        .replaceAll(RegExp('[.,]'), '');
    final restText = decimalAt < 0 ? '' : raw.substring(decimalAt + 1);
    if (wholeText.length > 12) return null;
    final whole = wholeText.isEmpty ? 0 : int.parse(wholeText);
    final rest = digits == 0
        ? 0
        : int.parse(restText.padRight(digits, '0').substring(0, digits));
    final amount = whole * unit + rest;
    if (amount > maxAmount) return null;
    return negative ? -amount : amount;
  }
}

/// Bölgeye göre başlangıç para birimi. Kullanıcı sonradan değiştirebilir.
String currencyForRegion(String? country, String language) {
  final byCountry = _byCountry[country?.toUpperCase()];
  if (byCountry != null) return byCountry;
  return switch (language) {
    'pt' => 'BRL',
    'sv' => 'SEK',
    'tr' => 'TRY',
    'ja' => 'JPY',
    'ko' => 'KRW',
    'ar' => 'SAR',
    'fr' || 'de' || 'it' || 'nl' || 'hr' || 'el' || 'bg' => 'EUR',
    _ => 'USD',
  };
}

/// Tatillerine bakılacak ülke: telefonun bölgesi bu parayı kullanıyorsa o,
/// değilse paranın tek ülkesi. Avroda bölge uymuyorsa bilinmez.
String? payCountry(String currency, String? region) {
  final r = region?.toUpperCase();
  if (r != null && _byCountry[r] == currency) return r;
  return switch (currency) {
    'EUR' => null,
    'USD' => 'US',
    'CHF' => 'CH',
    _ => _byCountry.entries
        .where((e) => e.value == currency)
        .firstOrNull
        ?.key,
  };
}

/// Hafta sonu cuma-cumartesi olan ülkelerin para birimleri.
const Set<String> fridayOffCurrencies = {
  'SAR', 'QAR', 'KWD', 'BHD', 'OMR', 'JOD', 'EGP', 'ILS', //
};

/// Maaşın en yaygın sıklığı; kullanıcı değiştirebilir.
Repeat payRepeatForRegion(String? country) =>
    switch (country?.toUpperCase()) {
      'US' || 'CA' || 'AU' || 'NZ' || 'PR' => Repeat.biweekly,
      'MX' || 'CO' || 'GT' || 'HN' || 'SV' || 'CR' || 'PA' || 'PH' =>
        Repeat.semimonthly,
      _ => Repeat.monthly,
    };

const List<String> _euro = [
  'AT', 'BE', 'BG', 'CY', 'DE', 'EE', 'ES', 'FI', 'FR', 'GR', 'HR', 'IE', //
  'IT', 'LT', 'LU', 'LV', 'MT', 'NL', 'PT', 'SI', 'SK', 'ME', 'XK',
];

final Map<String, String> _byCountry = {
  for (final c in _euro) c: 'EUR',
  'US': 'USD', 'PR': 'USD', 'EC': 'USD', 'SV': 'USD', 'PA': 'USD',
  'CA': 'CAD', 'AU': 'AUD', 'NZ': 'NZD', 'GB': 'GBP', 'CH': 'CHF',
  'LI': 'CHF', 'MX': 'MXN', 'BR': 'BRL', 'AR': 'ARS', 'CL': 'CLP',
  'CO': 'COP', 'PE': 'PEN', 'UY': 'UYU', 'CR': 'CRC', 'GT': 'GTQ',
  'DO': 'DOP', 'PY': 'PYG', 'BO': 'BOB', 'HN': 'HNL', 'JP': 'JPY',
  'KR': 'KRW', 'TR': 'TRY', 'SE': 'SEK', 'NO': 'NOK', 'DK': 'DKK',
  'IS': 'ISK', 'PL': 'PLN', 'CZ': 'CZK', 'HU': 'HUF', 'RO': 'RON',
  'RS': 'RSD', 'MK': 'MKD', 'BA': 'BAM', 'SA': 'SAR', 'AE': 'AED',
  'QA': 'QAR', 'KW': 'KWD', 'BH': 'BHD', 'OM': 'OMR', 'JO': 'JOD',
  'EG': 'EGP', 'MA': 'MAD', 'TN': 'TND', 'IL': 'ILS', 'ZA': 'ZAR',
  'SG': 'SGD', 'MY': 'MYR', 'PH': 'PHP', 'TH': 'THB', 'VN': 'VND',
  'IN': 'INR', 'ID': 'IDR', 'NG': 'NGN', 'KE': 'KES', 'GH': 'GHS',
};

final List<String> supportedCurrencies =
    ({..._byCountry.values}.toList())..sort();
