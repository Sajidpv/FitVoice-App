import 'package:material_ui/material_ui.dart';

/// Stand-in for routes whose feature hasn't shipped yet. Kept deliberately
/// dumb — a StatelessWidget per the view rules, no logic.
class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({super.key, required this.title, this.detail});

  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Text(
          detail == null ? '$title — coming soon' : '$title\n$detail',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
