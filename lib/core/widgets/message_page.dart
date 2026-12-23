import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

/// A page that only explains something and offers one way on.
class MessagePage extends StatelessWidget {
  const MessagePage({
    super.key,
    required this.title,
    required this.message,
    this.action = 'Go to Today',
    this.route = '/',
  });

  const MessagePage.notFound({super.key})
      : title = 'This page does not exist',
        message = 'The address may be mistyped, or what it showed may have '
            'been deleted.',
        action = 'Go to Today',
        route = '/';

  const MessagePage.phoneOnly({super.key, required String feature})
      : title = '$feature needs the phone app',
        message = 'A web page cannot use the sensors this depends on.',
        action = 'Go to Today',
        route = '/';

  final String title;
  final String message;
  final String action;
  final String route;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              Text(title, style: text.displaySmall),
              const SizedBox(height: 12),
              Text(message, style: text.titleMedium),
              const Spacer(flex: 2),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                ),
                onPressed: () => context.go(route),
                child: Text(action),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
