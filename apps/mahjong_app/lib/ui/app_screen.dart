import 'package:flutter/material.dart';

/// Top-level scaffold with an AppBar that shows the current phase and a
/// back button. The body is provided by the parent — typically a
/// [GameView].
class AppScreen extends StatelessWidget {
  final String title;
  final Widget body;
  final VoidCallback? onBack;

  const AppScreen({
    super.key,
    required this.title,
    required this.body,
    this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        automaticallyImplyLeading: onBack != null,
        leading: onBack != null
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: onBack,
              )
            : null,
      ),
      body: body,
    );
  }
}
