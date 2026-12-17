import 'dart:async';

import 'package:flutter/material.dart';

import 'data/store_factory.dart';
import 'sync/stub_sync_client.dart';
import 'sync/sync_engine.dart';
import 'ui/theme.dart';
import 'ui/today_visits_screen.dart';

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
    } else {
      final stub = widget.stubClient ?? StubSyncClient();
      _stubClient = stub;
      _controller = VisitSyncController(
        store: createDefaultVisitStore(),
        syncClient: stub,
      );
      _ownsController = true;
    }

    if (!_controller.isInitialized) {
      unawaited(_controller.initialize());
    }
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
      ),
    );
  }
}
