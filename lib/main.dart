import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:apex_void/ui/controllers/game_controller.dart';
import 'package:apex_void/ui/screens/home_screen.dart';
import 'package:apex_void/ui/theme/apex_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Never show a blank white screen or raw red error box in release builds.
  ErrorWidget.builder = (FlutterErrorDetails details) {
    return Material(
      color: ApexColors.voidBg,
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 520),
          margin: const EdgeInsets.all(20),
          padding: const EdgeInsets.all(18),
          decoration: ApexMetrics.panelDecoration(
            color: ApexColors.surface,
            borderColor: ApexColors.accent,
            cut: ApexMetrics.cutLarge,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'RENDER ERROR // RECOVERED',
                style: ApexTextStyles.monoLabel.copyWith(
                  color: ApexColors.accent,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                details.exceptionAsString(),
                style: ApexTextStyles.monoDiagnostic,
                maxLines: 6,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  };

  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
  };

  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    debugPrint('APEX//VOID uncaught platform error: $error\n$stack');
    return true;
  };

  await SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);

  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: ApexColors.voidBg,
      systemNavigationBarIconBrightness: Brightness.light,
      systemNavigationBarDividerColor: Colors.transparent,
    ),
  );

  final controller = GameController();
  unawaited(controller.initialize());

  runApp(ApexVoidApp(controller: controller));
}

/// Root widget for APEX//VOID.
class ApexVoidApp extends StatelessWidget {
  const ApexVoidApp({required this.controller, super.key});

  final GameController controller;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'APEX//VOID',
      debugShowCheckedModeBanner: false,
      theme: ApexTheme.dark(),
      themeMode: ThemeMode.dark,
      home: HomeScreen(controller: controller),
    );
  }
}
