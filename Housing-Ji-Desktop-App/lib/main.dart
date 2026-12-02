import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'core/app_state.dart';
import 'core/backup.dart';
import 'core/sync.dart';
import 'screens/auth_screens.dart';
import 'screens/home_screen.dart';
import 'ui.dart';
import 'widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isWindows) {
    // a normal resizable window; the minimum keeps the phone layout usable
    await windowManager.ensureInitialized();
    await windowManager.waitUntilReadyToShow(
      const WindowOptions(size: Size(1280, 820), minimumSize: Size(360, 560), center: true, title: 'Housing-Ji', titleBarStyle: TitleBarStyle.normal),
      () async {
        await windowManager.show();
        await windowManager.focus();
      },
    );
  }
  final app = AppState.instance;
  await app.load();
  await SyncEngine.instance.init();
  runApp(const HousingJiApp());
  if (app.approved) Backup.runAutoIfDue();
}

/// Lets lists be dragged with the mouse as well as scrolled with the wheel (the horizontal event cards, chips).
class _DesktopScroll extends MaterialScrollBehavior {
  const _DesktopScroll();
  @override
  Set<PointerDeviceKind> get dragDevices => {PointerDeviceKind.touch, PointerDeviceKind.mouse, PointerDeviceKind.trackpad, PointerDeviceKind.stylus};
}

class HousingJiApp extends StatelessWidget {
  const HousingJiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.instance,
      builder: (_, __) => MaterialApp(
        title: 'Housing-Ji',
        scrollBehavior: const _DesktopScroll(),
        navigatorKey: navKey,
        debugShowCheckedModeBanner: false,
        themeMode: AppState.instance.themeMode,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        builder: (context, child) => SkyBackground(child: child ?? const SizedBox.shrink()),
        home: const Root(),
      ),
    );
  }
}

/// Chooses the screen from the login state. Login is a one-time activity: once the admin approved this device the app opens
/// straight on the dashboard every time.
class Root extends StatefulWidget {
  const Root({super.key});
  @override
  State<Root> createState() => _RootState();
}

class _RootState extends State<Root> {
  String _lastStatus = '';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.instance,
      builder: (context, _) {
        final app = AppState.instance;
        if (!app.loaded) return const Scaffold(body: Center(child: CircularProgressIndicator()));
        final s = app.session;
        final status = (s?['status'] ?? '') as String;
        if (status != _lastStatus) {
          _lastStatus = status;
          if (status == 'approved' || status == 'pending') {
            WidgetsBinding.instance.addPostFrameCallback((_) => SyncEngine.instance.start());
          }
        }
        if (s == null) return const WelcomeScreen();
        return switch (status) {
          'approved' => const HomeScreen(),
          'pending' => const PendingScreen(),
          'disabled' => const BlockedScreen(),
          _ => const WelcomeScreen(),
        };
      },
    );
  }
}
