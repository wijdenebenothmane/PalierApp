import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Interface language. Both versions of a sentence sit side by side where they are used: t('Save', 'Enregistrer').
class I18n extends ChangeNotifier {
  I18n._();
  static final instance = I18n._();
  static const _key = 'lang';

  String _lang = 'en';
  String get lang => _lang;
  Locale get locale => Locale(_lang);

  Future<void> load() async {
    final saved = (await SharedPreferences.getInstance()).getString(_key);
    _lang = saved ?? (PlatformDispatcher.instance.locale.languageCode == 'fr' ? 'fr' : 'en');
  }

  Future<void> set(String lang) async {
    if (lang == _lang || (lang != 'en' && lang != 'fr')) return;
    _lang = lang;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString(_key, lang);
  }
}

/// French puts a space before : ; ! ? and inside « », which must never end up at the start or end of a line.
String t(String en, String fr) => I18n.instance.lang == 'fr'
    ? fr.replaceAllMapped(RegExp(r'(«) | ([»:;!?])'), (m) => m[1] != null ? '«\u00A0' : '\u00A0${m[2]}')
    : en;

/// 62.5 → "62.5" / "62,5"; 60.0 → "60".
String kg(num value) {
  final s = value == value.roundToDouble() ? value.round().toString() : value.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');
  return I18n.instance.lang == 'fr' ? s.replaceFirst('.', ',') : s;
}

/// Big totals: 1 240 kg, 12.4 t.
String tonnage(num value) => value >= 10000 ? '${kg((value / 100).round() / 10)} t' : '${NumberFormat.decimalPattern(I18n.instance.lang).format(value.round())} kg';

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

String fullDay(DateTime d) => _cap(DateFormat('EEEE d MMMM', I18n.instance.lang).format(d));
String shortDay(DateTime d) => DateFormat('d MMM', I18n.instance.lang).format(d);
String monthName(DateTime d) => _cap(DateFormat('MMMM yyyy', I18n.instance.lang).format(d));
String shortWeekday(DateTime d) => DateFormat('EEE', I18n.instance.lang).format(d);
String weekdayLetter(DateTime d) => DateFormat('EEEEE', I18n.instance.lang).format(d).toUpperCase();

/// "today", "yesterday", "5 days ago", "3 Dec".
String ago(DateTime date, DateTime today) {
  final days = daysBetween(date, today);
  return switch (days) {
    0 => t('today', "aujourd'hui"),
    1 => t('yesterday', 'hier'),
    < 14 => t('$days days ago', 'il y a $days jours'),
    _ => t('on ${shortDay(date)}', 'le ${shortDay(date)}'),
  };
}

/// Calendar days, immune to daylight saving changes.
int daysBetween(DateTime a, DateTime b) => DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

String isoDate(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}
