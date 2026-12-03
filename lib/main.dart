import 'package:flutter/widgets.dart';

import 'app/app_controller.dart';
import 'app/wifi_card_app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(WifiCardApp(controller: AppController()));
}
