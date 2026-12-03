import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/widgets/section_placeholder_page.dart';

class OperationsPage extends StatelessWidget {
  const OperationsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return SectionPlaceholderPage(
      icon: Icons.track_changes_rounded,
      title: strings.operations,
      description: strings.operationsDescription,
      additionalNote: strings.safeScopeDescription,
    );
  }
}
