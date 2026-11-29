import 'dart:ui';

const _easternArabicIndic = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];

/// Formats a number with the digits children learn in their language.
///
/// Urdu primers teach Eastern Arabic-Indic digits (۱ ۲ ۳). CLDR's default
/// numbering for `ur` is Latin, so `NumberFormat` alone would show 1 2 3.
String localizeDigits(int value, Locale locale) => localizeDigitsIn(value.toString(), locale);

/// Same as [localizeDigits] for every digit inside [text], e.g. an age band "4–5".
String localizeDigitsIn(String text, Locale locale) {
  if (locale.languageCode != 'ur') return text;
  return text.replaceAllMapped(RegExp('[0-9]'), (m) => _easternArabicIndic[int.parse(m[0]!)]);
}
