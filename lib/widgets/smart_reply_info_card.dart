import 'package:material_ui/material_ui.dart';

/// A small Home dashboard explainer for Unping's AI-assisted reply feature.
///
/// Kept in a separate library so the HomePage const widget tree resolves this
/// type directly instead of relying on a declaration later in main.dart.
class SmartReplyInfoCard extends StatelessWidget {
  const SmartReplyInfoCard({super.key});

  static const Color _panel = Color(0xFF14182A);
  static const Color _violet = Color(0xFFB49BFF);
  static const Color _muted = Color(0xFF9299B2);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: _violet.withValues(alpha: 0.22)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.auto_awesome_rounded, color: _violet, size: 22),
          SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Super Reply',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                SizedBox(height: 4),
                Text(
                  'Create natural, context-aware reply suggestions in Friendly, Professional or Brief tone. Enable Gemini in Settings for AI-generated replies; offline suggestions remain available.',
                  style: TextStyle(color: _muted, fontSize: 10, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
