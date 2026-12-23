import 'package:fitvoice/core/theme/app_theme.dart';
import 'package:fitvoice/router.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

class FitVoiceApp extends StatelessWidget {
  const FitVoiceApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'FitVoice',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      routerConfig: appRouter,
      builder: kIsWeb ? (_, child) => _WebFrame(child: child!) : null,
    );
  }
}

/// Keeps lines and buttons a readable width in a wide browser window.
class _WebFrame extends StatelessWidget {
  const _WebFrame({required this.child});
  final Widget child;

  static const _width = 640.0;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    if (media.size.width <= _width) return child;
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Center(
        child: SizedBox(
          width: _width,
          child: MediaQuery(
            data: media.copyWith(size: Size(_width, media.size.height)),
            child: ClipRect(child: child),
          ),
        ),
      ),
    );
  }
}
