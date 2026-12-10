import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';

/// Dialog transition blur sigma, matching the app's `CMaterialConfig.dialogSigma` default.
const double _dialogSigma = 2.5;

/// Glass card blur parameters, matching the app's `glassSigma` / `glassSaturation` defaults.
const double _glassSigma = 10;
const double _glassSaturation = 1.5;

/// CSS `saturate()`-equivalent saturation matrix, matching the app's glass backdrop filter.
const List<double> _saturationMatrix = <double>[
  0.213 + 0.787 * _glassSaturation,
  0.715 - 0.715 * _glassSaturation,
  0.072 - 0.072 * _glassSaturation,
  0,
  0,
  0.213 - 0.213 * _glassSaturation,
  0.715 + 0.285 * _glassSaturation,
  0.072 - 0.072 * _glassSaturation,
  0,
  0,
  0.213 - 0.213 * _glassSaturation,
  0.715 - 0.715 * _glassSaturation,
  0.072 + 0.928 * _glassSaturation,
  0,
  0,
  0,
  0,
  0,
  1,
  0,
];

void main() {
  runApp(const ReproApp());
}

/// Minimal reproduction for the memory cost of a full-window [BackdropFilter]
/// on Impeller (OpenGLESSDF) on Windows.
///
/// Three buttons:
/// - blurred dialog: reproduces the shared route transition's full-window blur;
/// - plain dialog: same-size panel without any blur (control);
/// - blurred + nested glass: adds the live glass card used by the settings dialog.
class ReproApp extends StatelessWidget {
  const ReproApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      title: 'BackdropFilter memory repro',
      debugShowCheckedModeBanner: false,
      home: ReproHomePage(),
    );
  }
}

class ReproHomePage extends StatefulWidget {
  const ReproHomePage({super.key});

  @override
  State<ReproHomePage> createState() => _ReproHomePageState();
}

class _ReproHomePageState extends State<ReproHomePage> {
  /// RSS refresh interval. Refreshing is paused while a dialog is open so this
  /// page does not schedule extra frames during the measurement.
  static const Duration _refreshInterval = Duration(milliseconds: 500);

  Timer? _timer;
  int _rss = 0;
  bool _dialogOpen = false;

  @override
  void initState() {
    super.initState();
    _refreshRss();
    _timer = Timer.periodic(_refreshInterval, (_) {
      if (!_dialogOpen) {
        _refreshRss();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _refreshRss() {
    if (!mounted) {
      return;
    }
    setState(() => _rss = ProcessInfo.currentRss);
  }

  /// Opens a dialog. [blur] toggles the full-window transition blur;
  /// [nestedGlass] adds a live glass card inside the panel.
  Future<void> _openDialog({
    required bool blur,
    required bool nestedGlass,
  }) async {
    setState(() => _dialogOpen = true);
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'dialog',
      barrierColor: const Color(0x33000000),
      transitionDuration: const Duration(milliseconds: 200),
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeInOut,
          reverseCurve: Curves.easeInOut,
        );
        final fade = FadeTransition(opacity: curved, child: child);
        if (!blur) {
          return fade;
        }
        final sigma = _dialogSigma * curved.value;
        return ClipRRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
            child: fade,
          ),
        );
      },
      pageBuilder: (context, animation, secondaryAnimation) {
        // MaterialApp falls back to its red/yellow error text style for Text
        // outside a Material ancestor. Provide one so the dialog content uses
        // the normal theme text style, matching the app's DialogFrameLayout.
        return Material(
          type: MaterialType.transparency,
          child: DialogBody(nestedGlass: nestedGlass),
        );
      },
    );
    if (!mounted) {
      return;
    }
    setState(() => _dialogOpen = false);
    _refreshRss();
  }

  @override
  Widget build(BuildContext context) {
    final rssMb = _rss / (1024 * 1024);
    return Scaffold(
      appBar: AppBar(title: const Text('BackdropFilter memory repro')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('PID: $pid'),
            Text('RSS: ${rssMb.toStringAsFixed(1)} MB'),
            const SizedBox(height: 12),
            const Text(
              'Use Task Manager (private working set) as the authoritative number. '
              'Wait 200 ms for the transition to settle, then read memory.',
            ),
            const SizedBox(height: 24),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                FilledButton(
                  onPressed: () => _openDialog(blur: true, nestedGlass: false),
                  child: const Text('Open blurred dialog (repro)'),
                ),
                FilledButton(
                  onPressed: () => _openDialog(blur: false, nestedGlass: false),
                  child: const Text('Open plain dialog (control)'),
                ),
                FilledButton(
                  onPressed: () => _openDialog(blur: true, nestedGlass: true),
                  child: const Text('Open blurred + nested glass (settings case)'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Opaque dialog panel. The panel size differs from the app's settings dialog,
/// but the full-window transition blur coverage is unaffected by the panel size.
class DialogBody extends StatefulWidget {
  const DialogBody({
    super.key,
    required this.nestedGlass,
  });

  final bool nestedGlass;

  @override
  State<DialogBody> createState() => _DialogBodyState();
}

class _DialogBodyState extends State<DialogBody> {
  static const Size _panelSize = Size(560, 360);

  int _rss = ProcessInfo.currentRss;

  @override
  Widget build(BuildContext context) {
    final rssMb = _rss / (1024 * 1024);
    return Center(
      child: Container(
        width: _panelSize.width,
        height: _panelSize.height,
        padding: const EdgeInsets.all(24),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFE7EDF9), Color(0xFFD6E1F4)],
          ),
          borderRadius: BorderRadius.all(Radius.circular(12)),
          boxShadow: [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 24,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Opaque dialog panel',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            const Text(
              'After the transition finishes, read the process memory in '
              'Task Manager, then compare again after closing.',
            ),
            const SizedBox(height: 16),
            Expanded(
              child: widget.nestedGlass
                  ? const Center(child: GlassCard())
                  : const SizedBox.shrink(),
            ),
            Row(
              children: [
                FilledButton.tonal(
                  onPressed: () {
                    setState(() => _rss = ProcessInfo.currentRss);
                  },
                  child: Text('Refresh RSS: ${rssMb.toStringAsFixed(1)} MB'),
                ),
                const Spacer(),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Close'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Live glass card inside the panel, replicating the nested BackdropFilter of
/// the settings dialog's `CCard(tone: .glass)`.
class GlassCard extends StatelessWidget {
  const GlassCard({super.key});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: BackdropFilter(
        filter: ImageFilter.compose(
          outer: ImageFilter.blur(sigmaX: _glassSigma, sigmaY: _glassSigma),
          inner: const ColorFilter.matrix(_saturationMatrix),
        ),
        child: Container(
          width: 320,
          height: 140,
          color: const Color(0x66FFFFFF),
          alignment: Alignment.center,
          child: const Text('Live glass card (nested BackdropFilter)'),
        ),
      ),
    );
  }
}
