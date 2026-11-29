import 'dart:async';

import 'package:flutter/material.dart';

import 'data/store.dart';
import 'ui/screens/workspace_screen.dart';
import 'ui/theme.dart';
import 'ui/widgets/splash_overlay.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final store = await Store.open();
    runApp(HilvaApp(store: store));
  } catch (e) {
    runApp(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SelectableText(
              'No se pudo abrir Hilva. Tus archivos no se han borrado.\n$e',
            ),
          ),
        ),
      ),
    );
  }
}

class HilvaApp extends StatefulWidget {
  final Store store;
  const HilvaApp({super.key, required this.store});
  @override
  State<HilvaApp> createState() => _HilvaAppState();
}

class _HilvaAppState extends State<HilvaApp> {
  ThemeMode mode = ThemeMode.system;

  @override
  void initState() {
    super.initState();
    widget.store.setting('theme').then((v) {
      if (mounted) {
        setState(
          () => mode = v == 'dark'
              ? ThemeMode.dark
              : v == 'light'
              ? ThemeMode.light
              : ThemeMode.system,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Hilva',
    debugShowCheckedModeBanner: false,
    theme: hilvaTheme(false),
    darkTheme: hilvaTheme(true),
    themeMode: mode,
    home: HilvaSplashOverlay(
      child: WorkspaceScreen(
        store: widget.store,
        mode: mode,
        onTheme: (m) {
          setState(() => mode = m);
          widget.store.setSetting('theme', m.name);
        },
      ),
    ),
  );
}
