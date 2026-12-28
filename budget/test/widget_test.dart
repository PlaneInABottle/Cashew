import 'package:budget/database/initializeDefaultDatabase.dart';
import 'package:budget/database/tables.dart';
import 'package:budget/struct/currencyFunctions.dart';
import 'package:budget/struct/databaseGlobal.dart';
import 'package:budget/struct/defaultPreferences.dart';
import 'package:budget/struct/languageMap.dart';
import 'package:budget/struct/settings.dart';
import 'package:drift/native.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'file_asset_loader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    sharedPreferences = await SharedPreferences.getInstance();
    await EasyLocalization.ensureInitialized();
    await loadCurrencyJSON();
    await loadLanguageNamesJSON();
    appStateSettings = await getDefaultPreferences();
    database = FinanceDatabase(NativeDatabase.memory());
  });

  tearDownAll(() => database.close());
  testWidgets('a fresh ledger initializes once with a localized account',
      (tester) async {
    await tester.pumpWidget(EasyLocalization(
      supportedLocales: const [Locale('en')],
      path: 'assets/translations/generated',
      assetLoader: const FileAssetLoader(),
      child: Builder(
          builder: (context) => MaterialApp(
                locale: context.locale,
                supportedLocales: context.supportedLocales,
                localizationsDelegates: context.localizationDelegates,
                home: const SizedBox(),
              )),
    ));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect('default-account-name'.tr(), isNot('default-account-name'));
    await tester.runAsync(() async {
      await initializeDefaultDatabase();
      await initializeDefaultDatabase();
      final accounts = await database.getAllWallets();
      expect(accounts.single.name, 'default-account-name'.tr());
      expect(await database.getAllCategories(), isNotEmpty);
      expect(await database.select(database.transactions).get(), isEmpty);
    });
  });
}
