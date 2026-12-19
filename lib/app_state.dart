import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'db.dart';
import 'strings.dart';

enum TaxMode { none, inclusive, exclusive }

/// App-wide settings, kept in the database and exposed as a [ChangeNotifier].
class AppState extends ChangeNotifier {
  AppState._();
  static final AppState i = AppState._();

  Map<String, String> _s = {};

  String get lang => _s['lang'] ?? 'ar';
  Locale get locale => Locale(lang);
  bool get rtl => S.rtl.contains(lang);
  String get currency => _s['currency'] ?? (lang == 'ar' ? 'ر.س' : 'SAR');
  int get decimals => int.tryParse(_s['decimals'] ?? '') ?? 2;
  double get taxRate => double.tryParse(_s['tax_rate'] ?? '') ?? 0;
  TaxMode get taxMode => TaxMode.values.firstWhere((m) => m.name == _s['tax_mode'], orElse: () => TaxMode.none);
  String get storeName => _s['store_name'] ?? '';
  String get storePhone => _s['store_phone'] ?? '';
  String get storeAddress => _s['store_address'] ?? '';
  String get taxNumber => _s['tax_number'] ?? '';
  String get receiptFooter => _s['receipt_footer'] ?? '';
  String get paperSize => _s['paper'] ?? '80';
  bool get autoPrint => _s['auto_print'] == '1';
  bool get allowNegativeStock => (_s['neg_stock'] ?? '1') == '1';
  bool get onboarded => _s['onboarded'] == '1';

  /// ISO country code of the store; enables local tax features (SA, EG).
  String get country => _s['country'] ?? '';

  /// Saudi stores with a VAT number print the ZATCA Phase 1 QR code.
  bool get zatcaEnabled => country == 'SA' && taxNumber.isNotEmpty;

  /// Beeps when an item is added or a barcode is found.
  bool get soundOn => (_s['sound'] ?? '1') == '1';

  /// Service charge in percent of the invoice after discount (0 = none).
  double get servicePct => double.tryParse(_s['service_pct'] ?? '') ?? 0;

  /// The store logo printed on receipts, as base64 image bytes ('' = none).
  String get logo => _s['logo'] ?? '';

  /// Saudi e-invoicing Phase 2: set once the device is onboarded with ZATCA.
  bool get zatcaPhase2 => country == 'SA' && (_s['zatca_env'] ?? '').isNotEmpty;
  String get zatcaEnv => _s['zatca_env'] ?? '';
  bool get zatcaAutoSend => _s['zatca_auto'] == '1';

  /// Appointments, the queue, doctors and staff are always on in a clinic.
  bool get bookingsOn => true;

  /// One doctor (no doctor to choose anywhere) or several doctors.
  bool get multiDoctor => _s['multi_doctor'] == '1';

  /// The clinic's doctor in single-doctor mode.
  int? get doctorId => int.tryParse(_s['doctor_id'] ?? '');

  /// The clinic's name in the other language, printed under the name.
  String get storeNameAlt => _s['store_name_alt'] ?? '';

  /// Saudi Arabia: private healthcare for Saudi citizens is zero-rated for VAT
  /// (the state bears it). On unless switched off.
  bool get zeroCitizens => country == 'SA' && (_s['zero_citizens'] ?? '1') == '1';

  /// Language of prescriptions, reports and lab requests ('' = the app's).
  String get printLang {
    final v = _s['print_lang'] ?? '';
    return S.langs.contains(v) ? v : lang;
  }

  /// Patient file numbers are given automatically.
  String get fileNoPrefix => _s['file_prefix'] ?? '';

  /// Length of a new appointment, in minutes.
  int get defaultDuration => (double.tryParse(_s['booking_minutes'] ?? '') ?? 30).round().clamp(5, 600).toInt();

  /// Largest discount a cashier may give, in percent of the cart (100 = no limit).
  double get maxDiscountPct => double.tryParse(_s['max_discount'] ?? '') ?? 100;

  Future<void> load() async {
    _s = await Db.settings();
    if (!_s.containsKey('lang')) {
      // First run: follow the phone's language when we have it.
      final device = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
      if (S.langs.contains(device)) _s['lang'] = device;
    }
    Intl.defaultLocale = lang;
    notifyListeners();
  }

  Future<void> set(String key, String value) async {
    await Db.setSetting(key, value);
    _s[key] = value;
    if (key == 'lang') Intl.defaultLocale = value;
    notifyListeners();
  }

  /// Raw setting value, or [fallback] when unset.
  String get(String key, [String fallback = '']) => _s[key] ?? fallback;

  String t(String key) => S.t(lang, key);

  /// [key] in [language], for printouts in another language than the app's.
  String tIn(String language, String key) => S.t(language, key);

  String money(num v) {
    final f = NumberFormat.decimalPatternDigits(locale: 'en', decimalDigits: decimals);
    final n = f.format(v);
    return rtl ? '$n $currency' : '$currency $n';
  }

  String number(num v) {
    if (v == v.roundToDouble()) return v.toInt().toString();
    return NumberFormat('0.###', 'en').format(v);
  }

  String date(DateTime d) => DateFormat('yyyy/MM/dd', 'en').format(d);
  String dateTime(DateTime d) => DateFormat('yyyy/MM/dd  HH:mm', 'en').format(d);

  /// Splits a cart [gross] (after discount) into (tax, total) for the tax mode.
  /// A [zeroRated] bill has no VAT: prices entered with VAT drop it.
  (double, double) applyTax(double gross, {bool zeroRated = false}) {
    if (zeroRated) {
      if (taxMode == TaxMode.inclusive) return (0, r2(gross * 100 / (100 + taxRate)));
      return (0, r2(gross));
    }
    switch (taxMode) {
      case TaxMode.none:
        return (0, r2(gross));
      case TaxMode.inclusive:
        final tax = r2(gross * taxRate / (100 + taxRate));
        return (tax, r2(gross));
      case TaxMode.exclusive:
        final tax = r2(gross * taxRate / 100);
        return (tax, r2(gross + tax));
    }
  }
}

final app = AppState.i;
String tr(String key) => app.t(key);
