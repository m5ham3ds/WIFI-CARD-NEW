import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/widgets/section_placeholder_page.dart';

class RouterProfilesPage extends StatelessWidget {
  const RouterProfilesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return SectionPlaceholderPage(
      icon: Icons.router_rounded,
      title: strings.routers,
      description: strings.routersDescription,
    );
  }
}
