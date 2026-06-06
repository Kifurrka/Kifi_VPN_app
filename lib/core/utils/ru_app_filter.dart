/// Heuristic detector for Russian apps, matched by package name.
///
/// Used by the Split Tunnel "Auto-configure" feature to exclude Russian apps
/// from the VPN tunnel (so they keep working on the local carrier).
class RuAppFilter {
  RuAppFilter._();

  /// Substrings that strongly indicate a Russian app/vendor.
  static const List<String> keywords = [
    'yandex',
    'sberbank',
    'sber',
    'vk.com',
    'vkontakte',
    'ozon',
    'tinkoff',
    'tcsbank',
    'gazprom',
    'gosuslugi',
    'mail.ru',
    'mailru',
    'wildberries',
    'aliexpress.ru',
    'avito',
    'kaspersky',
    'kasperskylab',
    '2gis',
    'dublgis',
    'megafon',
    'beeline',
    'mts',
    'tele2',
    'rostelecom',
    'rt.ru',
    'rzd',
    'aeroflot',
    'pochta',
    'alfabank',
    'vtb',
    'tcs',
    'rambler',
    'kinopoisk',
    'litres',
    'okko',
    'ivi',
    'delivery-club',
    'samokat',
    'lamoda',
    'dns-shop',
    'mvideo',
    'eldorado',
    'magnit',
    'pyaterochka',
    'perekrestok',
  ];

  /// True if [packageName] looks like a Russian app.
  static bool isRussianApp(String packageName) {
    final pkg = packageName.toLowerCase();

    // Russian package namespaces: ru.*, com.*.ru, *.ru.* etc., plus "vk".
    if (pkg.startsWith('ru.') ||
        pkg.contains('.ru.') ||
        pkg.endsWith('.ru')) {
      return true;
    }

    // Standalone "vk" segments (com.vkontakte.android, com.vk.*).
    if (pkg.contains('.vk.') ||
        pkg.startsWith('vk.') ||
        pkg.contains('vkontakte')) {
      return true;
    }

    for (final keyword in keywords) {
      if (pkg.contains(keyword)) return true;
    }
    return false;
  }
}
