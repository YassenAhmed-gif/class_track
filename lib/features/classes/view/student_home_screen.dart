import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/services/firebase_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/error_view.dart';
import '../viewmodel/classes_viewmodel.dart';

class StudentHomeScreen extends ConsumerWidget {
  const StudentHomeScreen({super.key});

  Future<void> _showJoinClassDialog(BuildContext context, WidgetRef ref) async {
    ref.read(classActionsViewModelProvider.notifier).clearMessages();
    final joined = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _JoinClassDialog(),
    );
    if (joined == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Successfully joined class!'),
        ),
      );
    }
    if (context.mounted) {
      ref.read(classActionsViewModelProvider.notifier).clearMessages();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authStateProvider).valueOrNull;
    if (user == null) {
      return const Scaffold(body: AppLoadingView());
    }

    final classesAsync = ref.watch(studentClassesProvider(user.uid));
    final actionState = ref.watch(classActionsViewModelProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Classes'),
        actions: [
          IconButton(
            tooltip: 'Profile',
            icon: const Icon(Icons.account_circle_outlined),
            onPressed: () => context.push('/profile'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('student_join_class_fab'),
        onPressed: actionState.isLoading
            ? null
            : () => _showJoinClassDialog(context, ref),
        icon: const Icon(Icons.group_add_rounded),
        label: const Text('Join Class'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Hello, ${user.fullName}',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primaryNavy,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              'Select a class to check for active attendance sessions.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Colors.blueGrey.shade600,
                  ),
            ),
            if (actionState.failure != null) ...[
              const SizedBox(height: 12),
              AppErrorBanner(message: actionState.failure!.message),
            ],
            const SizedBox(height: 14),
            Expanded(
              child: classesAsync.when(
                loading: () =>
                    const AppLoadingView(message: 'Loading your classes...'),
                error: (err, _) => Align(
                  alignment: Alignment.topCenter,
                  child: AppErrorBanner(
                    message: 'Could not load enrolled classes: $err',
                  ),
                ),
                data: (classes) {
                  if (classes.isEmpty) {
                    return AppEmptyState(
                      icon: Icons.school_outlined,
                      title: 'Not enrolled in any classes',
                      subtitle:
                          'Enter a join code from your professor to enroll.',
                      action: FilledButton.icon(
                        onPressed: () => _showJoinClassDialog(context, ref),
                        icon: const Icon(Icons.vpn_key_outlined),
                        label: const Text('Enter Join Code'),
                      ),
                    );
                  }

                  return ListView.builder(
                    itemCount: classes.length,
                    itemBuilder: (context, index) {
                      final c = classes[index];
                      return Card(
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          leading: CircleAvatar(
                            backgroundColor:
                                AppTheme.secondaryTeal.withValues(alpha: 0.14),
                            child: const Icon(
                              Icons.menu_book_rounded,
                              color: AppTheme.secondaryTeal,
                            ),
                          ),
                          title: Text(
                            c.name,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: c.description.isNotEmpty
                              ? Text(
                                  c.description,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                )
                              : const Text('Tap to view active sessions'),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => context.push('/class/${c.classId}'),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _JoinClassDialog extends ConsumerStatefulWidget {
  const _JoinClassDialog();

  @override
  ConsumerState<_JoinClassDialog> createState() => _JoinClassDialogState();
}

class _JoinClassDialogState extends ConsumerState<_JoinClassDialog> {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    final ok = await ref
        .read(classActionsViewModelProvider.notifier)
        .joinClassByCode(_codeController.text);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      final failure = ref.read(classActionsViewModelProvider).failure;
      setState(() {
        _submitting = false;
        _error = failure?.message ?? 'Could not join class.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Join a Class'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_error != null) ...[
              AppErrorBanner(message: _error!),
              const SizedBox(height: 12),
            ],
            TextFormField(
              key: const Key('join_code_field'),
              controller: _codeController,
              enabled: !_submitting,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Class Join Code',
                hintText: 'e.g., CS101A',
                prefixIcon: Icon(Icons.vpn_key_outlined),
              ),
              validator: AppValidators.validateJoinCode,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('join_class_confirm_button'),
          onPressed: _submitting ? null : _submit,
          child: _submitting
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Join'),
        ),
      ],
    );
  }
}
