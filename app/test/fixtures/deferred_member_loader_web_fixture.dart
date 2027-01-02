import 'package:ask_the_village/navigation/deferred_village_app_shell.dart';
import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

/// Compile only as a CI fixture, never as the deployed production app.
/// Trigger the same Dart deferred loader as authenticated entry, but don't
/// mount the account-connected member shell or access Firebase member data.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MaterialApp(home: Scaffold(body: Text('Loader fixture'))));
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    web.document.body!.setAttribute('data-deferred-smoke', 'loading');
    try {
      final shell = await loadVillageAppShell();
      web.document.body!.setAttribute('data-loaded-type', shell.runtimeType.toString());
      web.document.body!.setAttribute('data-deferred-smoke', 'passed');
    } catch (_) {
      web.document.body!.setAttribute('data-deferred-smoke', 'failed');
    }
  });
}
