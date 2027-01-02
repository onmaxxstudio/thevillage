import 'package:flutter/material.dart';

import 'village_app_shell.dart' deferred as member;

/// The production route and the isolated browser fixture use the same loader.
Future<Widget> loadVillageAppShell() async {
  await member.loadLibrary().timeout(const Duration(seconds: 45));
  return member.VillageAppShell();
}

/// Keep the member-only navigation and screens out of the initial web bundle.
/// All callers still perform the existing authentication/promise checks first.
class DeferredVillageAppShell extends StatefulWidget {
  const DeferredVillageAppShell({super.key, this.load});

  // Injectable for testing loading and recovery without Firebase.
  final Future<Widget> Function()? load;

  @override
  State<DeferredVillageAppShell> createState() => _DeferredVillageAppShellState();
}

class _DeferredVillageAppShellState extends State<DeferredVillageAppShell> {
  late Future<Widget> _pending = _load();

  Future<Widget> _load() async {
    final override = widget.load;
    if (override != null) return override();
    return loadVillageAppShell();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Widget>(
        future: _pending,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.done &&
              snapshot.hasData) {
            return snapshot.data!;
          }
          return Scaffold(
            backgroundColor: const Color(0xFFFFFAF1),
            body: SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (snapshot.connectionState == ConnectionState.done &&
                          snapshot.hasError) ...[
                        const Text(
                          'We could not finish opening your Village. Check your connection and try again. If the problem continues, refresh the app.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: () {
                            final pending = _load();
                            setState(() {
                              _pending = pending;
                            });
                          },
                          child: const Text('Try again'),
                        ),
                      ] else ...[
                        const CircularProgressIndicator(
                          semanticsLabel: 'Opening your Village',
                        ),
                        const SizedBox(height: 12),
                        const Text('Opening your Village…'),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );
}
