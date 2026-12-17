import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/store_factory.dart';
import 'sync/device_connectivity.dart';
import 'sync/stub_sync_client.dart';
import 'sync/sync_engine.dart';
import 'ui/theme.dart';
import 'ui/today_visits_screen.dart';

const String _stubModePrefKey = 'field_visits_stub_mode_v1';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const FieldVisitsApp());
}

/// Root widget wiring local persistence, the stub sync client, and UI screens.
class FieldVisitsApp extends StatefulWidget {
  const FieldVisitsApp({
    super.key,
    this.controller,
    this.stubClient,
  });

  final VisitSyncController? controller;
  final StubSyncClient? stubClient;

  @override
  State<FieldVisitsApp> createState() => _FieldVisitsAppState();
}

class _FieldVisitsAppState extends State<FieldVisitsApp> {
  late final VisitSyncController _controller;
  late final StubSyncClient? _stubClient;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    if (widget.controller != null) {
      _controller = widget.controller!;
      _stubClient = widget.stubClient;
      _ownsController = false;
      if (!_controller.isInitialized) {
        unawaited(_controller.initialize());
      }
    } else {
      final stub =
          widget.stubClient ??
          StubSyncClient(connectivityCheck: checkDeviceConnectivity);
      _stubClient = stub;
      _controller = VisitSyncController(
        store: createDefaultVisitStore(),
        syncClient: stub,
      );
      _ownsController = true;
      unawaited(_bootWithSavedStubMode(stub));
    }
  }

  Future<void> _bootWithSavedStubMode(StubSyncClient stub) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedMode = prefs.getString(_stubModePrefKey);
      if (savedMode != null) {
        stub.mode = StubNetworkMode.fromName(savedMode);
      }
    } catch (_) {
      // Fall back to default mode if preferences are unavailable.
    }
    if (mounted) {
      setState(() {});
    }
    await _controller.initialize();
  }

  Future<void> _persistStubMode(StubNetworkMode mode) async {
    if (!_ownsController) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_stubModePrefKey, mode.name);
    } catch (_) {}
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Field Visits',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: TodayVisitsScreen(
        controller: _controller,
        stubClient: _stubClient,
        onStubModeChanged: _persistStubMode,
      ),
    );
  }
}
