import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/push.dart';
import 'core/session.dart';
import 'core/theme.dart';
import 'screens/home_shell.dart';
import 'screens/login_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Push.instance.init();
  runApp(ChangeNotifierProvider(create: (_) => Session()..load(), child: const ApexRideApp()));
}

class ApexRideApp extends StatelessWidget {
  const ApexRideApp({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    return MaterialApp(
      title: 'Apex Ride',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: session.themeMode,
      home: !session.ready
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : session.signedIn
              ? const HomeShell()
              : const LoginScreen(),
    );
  }
}
