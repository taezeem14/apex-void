import 'dart:async';

import 'package:apex_void/ui/controllers/game_controller.dart';
import 'package:apex_void/ui/screens/home_screen.dart';
import 'package:apex_void/ui/theme/apex_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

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