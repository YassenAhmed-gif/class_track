import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/services/firebase_diagnostics_service.dart';
import '../../../core/services/firebase_providers.dart';
import '../../../core/theme/app_theme.dart';

class FirebaseCheckScreen extends ConsumerStatefulWidget {
  const FirebaseCheckScreen({super.key});

  @override
  ConsumerState<FirebaseCheckScreen> createState() =>
      _FirebaseCheckScreenState();
}

class _FirebaseCheckScreenState extends ConsumerState<FirebaseCheckScreen> {
  FirebaseDiagnosticsReport? _report;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _runChecks());
  }

  Future<void> _runChecks() async {
    if (_running) return;
    setState(() => _running = true);
    try {
      final report =
          await ref.read(firebaseDiagnosticsServiceProvider).runAllChecks();
      if (!mounted) return;
      setState(() {
        _report = report;
        _running = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _report = FirebaseDiagnosticsReport(
          checkedAt: DateTime.now(),
          results: [
            FirebaseCheckResult(
              service: 'Diagnostics Runner',
              status: FirebaseCheckStatus.fail,
              summary: 'Failed to execute checks',
              details: e.toString(),
            ),
          ],
        );
        _running = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final initStatus = ref.watch(firebaseInitStatusProvider);
    final report = _report;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Firebase Connection Check'),
        actions: [
          IconButton(
            tooltip: 'Re-run checks',
            onPressed: _running ? null : _runChecks,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _SummaryCard(
            initStatus: initStatus,
            report: report,
            running: _running,
          ),
          const SizedBox(height: 12),
          if (_running && report == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (report != null)
            ...report.results.map((r) => _ResultCard(result: r)),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            key: const Key('firebase_rerun_button'),
            onPressed: _running ? null : _runChecks,
            icon: _running
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.play_arrow_rounded),
            label: Text(_running ? 'Checking Firebase…' : 'Run Checks Again'),
          ),
          const SizedBox(height: 20),
          const _BackendChecklistCard(),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.initStatus,
    required this.report,
    required this.running,
  });

  final FirebaseInitStatus initStatus;
  final FirebaseDiagnosticsReport? report;
  final bool running;

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color fg;
    IconData icon;
    String headline;

    if (running && report == null) {
      bg = Colors.blueGrey.shade50;
      fg = AppTheme.primaryNavy;
      icon = Icons.sync_rounded;
      headline = 'Checking Firebase services…';
    } else if (report == null) {
      bg = Colors.blueGrey.shade50;
      fg = AppTheme.primaryNavy;
      icon = Icons.cloud_outlined;
      headline = 'Ready to check Firebase';
    } else if (report!.hasFailures) {
      bg = AppTheme.rejectedRedBg;
      fg = AppTheme.rejectedRed;
      icon = Icons.error_outline_rounded;
      headline = 'One or more Firebase checks failed';
    } else if (report!.hasWarnings) {
      bg = AppTheme.warningAmberBg;
      fg = AppTheme.warningAmber;
      icon = Icons.warning_amber_rounded;
      headline = 'Firebase reachable with warnings';
    } else {
      bg = AppTheme.acceptedGreenBg;
      fg = AppTheme.acceptedGreen;
      icon = Icons.check_circle_outline_rounded;
      headline = 'All Firebase checks passed';
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: fg.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: fg, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  headline,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    color: fg,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Project: ${initStatus.projectId} • '
                  '${initStatus.usingEmulator ? 'Emulator (${initStatus.emulatorHost})' : 'Live Cloud'}',
                  style: TextStyle(fontSize: 13, color: fg),
                ),
                if (report != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Last checked: ${DateFormat.Hms().format(report!.checkedAt)} '
                    '(${report!.passCount}/${report!.results.length} passed)',
                    style: TextStyle(
                      fontSize: 12,
                      color: fg.withValues(alpha: 0.85),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.result});

  final FirebaseCheckResult result;

  @override
  Widget build(BuildContext context) {
    final (color, bg, icon, label) = switch (result.status) {
      FirebaseCheckStatus.pass => (
          AppTheme.acceptedGreen,
          AppTheme.acceptedGreenBg,
          Icons.check_circle_rounded,
          'PASS',
        ),
      FirebaseCheckStatus.warn => (
          AppTheme.warningAmber,
          AppTheme.warningAmberBg,
          Icons.warning_rounded,
          'WARN',
        ),
      FirebaseCheckStatus.fail => (
          AppTheme.rejectedRed,
          AppTheme.rejectedRedBg,
          Icons.cancel_rounded,
          'FAIL',
        ),
      FirebaseCheckStatus.skipped => (
          Colors.blueGrey.shade600,
          Colors.blueGrey.shade50,
          Icons.remove_circle_outline_rounded,
          'SKIP',
        ),
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          result.service,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      if (result.latencyMs != null) ...[
                        Text(
                          '${result.latencyMs} ms',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.blueGrey.shade600,
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: bg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          label,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: color,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    result.summary,
                    style: const TextStyle(fontSize: 13.5),
                  ),
                  if (result.details != null &&
                      result.details!.trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceLight,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppTheme.slateBorder),
                      ),
                      child: SelectableText(
                        result.details!,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.blueGrey.shade800,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BackendChecklistCard extends StatelessWidget {
  const _BackendChecklistCard();

  static const _functions = [
    AppConstants.fnGenerateAiQuiz,
    AppConstants.fnGetServerTime,
  ];

  static const _collections = [
    AppConstants.usersCollection,
    AppConstants.classesCollection,
    AppConstants.enrollmentsCollection,
    AppConstants.attendanceSessionsCollection,
    AppConstants.quizzesCollection,
    AppConstants.quizAnswerKeysCollection,
    AppConstants.attendanceRecordsCollection,
    AppConstants.attendanceAttemptsCollection,
  ];

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Expected Firebase Backend Requirements',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
            const SizedBox(height: 6),
            Text(
              'Core features (Auth, Classes, Sessions, Attendance, Quizzes) run directly on '
              'Cloud Firestore. Make sure firestore.rules and firestore.indexes.json are '
              'applied in Firebase Console.',
              style: TextStyle(fontSize: 12.5, color: Colors.blueGrey.shade700),
            ),
            const SizedBox(height: 10),
            const Text(
              'Optional Cloud Functions (2)',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _functions
                  .map(
                    (fn) => Chip(
                      label: Text(fn, style: const TextStyle(fontSize: 11.5)),
                      visualDensity: VisualDensity.compact,
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 10),
            const Text(
              'Firestore Collections (8)',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _collections
                  .map(
                    (col) => Chip(
                      label: Text(col, style: const TextStyle(fontSize: 11.5)),
                      visualDensity: VisualDensity.compact,
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }
}
