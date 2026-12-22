/// Point d'entrée Web/WASM du lecteur en lecture seule `super_designer_web`.
library;

import 'package:material_ui/material_ui.dart';

import 'super_designer_web_app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SuperDesignerWebApp());
}
