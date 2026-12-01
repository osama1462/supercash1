import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/db.dart';
import 'core/theme.dart';
import 'features/cashier/cashier_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppDb.instance; // يفتح القاعدة وينشئ الجداول أول مرة
  runApp(const SuperCashApp());
}

class SuperCashApp extends StatelessWidget {
  const SuperCashApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'سوبر كاش',
      debugShowCheckedModeBanner: false,
      theme: buildDarkTheme(),
      // واجهة عربية RTL
      locale: const Locale('ar', 'EG'),
      supportedLocales: const [Locale('ar', 'EG')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const CashierPage(),
    );
  }
}
