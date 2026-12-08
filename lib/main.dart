import 'package:flutter/material.dart';

import 'state/tapflow_controller.dart';
import 'ui/tapflow_home_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const TapFlowApp());
}

class TapFlowApp extends StatefulWidget {
  const TapFlowApp({super.key, this.controller});

  final TapFlowController? controller;

  @override
  State<TapFlowApp> createState() => _TapFlowAppState();
}

class _TapFlowAppState extends State<TapFlowApp> {
  late final TapFlowController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? TapFlowController();
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TapFlow',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2563EB),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
        cardTheme: CardThemeData(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: Colors.grey.shade300),
          ),
        ),
      ),
      home: TapFlowHomePage(controller: _controller),
    );
  }
}
