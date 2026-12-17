import 'package:web/web.dart' as web;

/// Checks browser network status (`navigator.onLine`) on web targets.
Future<bool> checkDeviceConnectivity() async => web.window.navigator.onLine;
