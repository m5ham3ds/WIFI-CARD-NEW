import 'package:material_ui/material_ui.dart';

/// A single header style shared by the main tabs and standalone pages.
/// Its surfaces, text, action and accent all follow the active app theme.
class AppPageHeader extends StatelessWidget {
  const AppPageHeader({
    super.key,
    required this.title,
    required this.subtitle,
    required this.actionIcon,
    required this.actionTooltip,
    required this.onAction,
  });

  final String title;
  final String subtitle;
  final IconData actionIcon;
  final String actionTooltip;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final upperSurface = Color.lerp(
      colors.surface,
      colors.primary,
      isDark ? 0.10 : 0.035,
    )!;

    return Container(
      height: 72,
      width: double.infinity,
      padding: const EdgeInsetsDirectional.fromSTEB(16, 7, 12, 7),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [upperSurface, colors.surface],
        ),
        border: Border(
          bottom: BorderSide(color: colors.primary.withAlpha(82), width: 1),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.start,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: colors.onSurface,
                        fontWeight: FontWeight.w900,
                      ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.start,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Material(
            color: colors.surfaceContainerHighest,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(11),
              side: BorderSide(color: colors.primary.withAlpha(82)),
            ),
            child: SizedBox(
              width: 42,
              height: 42,
              child: IconButton(
                tooltip: actionTooltip,
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(width: 42, height: 42),
                icon: Icon(actionIcon, color: colors.primary, size: 21),
                onPressed: onAction,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
