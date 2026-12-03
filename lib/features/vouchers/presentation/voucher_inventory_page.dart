import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/widgets/section_placeholder_page.dart';

class VoucherInventoryPage extends StatelessWidget {
  const VoucherInventoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return SectionPlaceholderPage(
      icon: Icons.confirmation_number_rounded,
      title: strings.vouchers,
      description: strings.vouchersDescription,
    );
  }
}
