import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/services/firebase_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/error_view.dart';
import '../viewmodel/classes_viewmodel.dart';

class TeacherHomeScreen extends ConsumerWidget {
  const TeacherHomeScreen({super.key});

  Future<void> _showCreateClassDialog(BuildContext context, WidgetRef ref) async {
    ref.read(classActionsViewModelProvider.notifier).clearMessages();
    final created = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _CreateClassDialog(),
    );
    if (created != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(created)));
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

    final classesAsync = ref.watch(teacherClassesProvider(user.uid));
    final actionState = ref.watch(classActionsViewModelProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Teacher Dashboard'),
        actions: [
          IconButton(
            tooltip: 'Profile',
            icon: const Icon(Icons.account_circle_outlined),
            onPressed: () => context.push('/profile'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('teacher_create_class_fab'),
        onPressed: actionState.isLoading
            ? null
            : () => _showCreateClassDialog(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New Class'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Welcome, ${user.fullName}',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primaryNavy,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              'Manage your university classes and launch attendance sessions.',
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
                loading: () => const AppLoadingView(message: 'Loading classes...'),
                error: (err, _) => Align(
                  alignment: Alignment.topCenter,
                  child: AppErrorBanner(
                    message: 'Could not load your classes: $err',
                  ),
                ),
                data: (classes) {
                  if (classes.isEmpty) {
                    return AppEmptyState(
                      icon: Icons.class_outlined,
                      title: 'No classes created yet',
                      subtitle:
                          'Create your first class to generate a secure student join code.',
                      action: FilledButton.icon(
                        onPressed: () => _showCreateClassDialog(context, ref),
                        icon: const Icon(Icons.add),
                        label: const Text('Create Class'),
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
                                AppTheme.primaryNavy.withValues(alpha: 0.12),
                            child: const Icon(
                              Icons.menu_book_rounded,
                              color: AppTheme.primaryNavy,
                            ),
                          ),
                          title: Text(
                            c.name,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (c.description.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  c.description,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.secondaryTeal
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'Join Code: ${c.joinCode}',
                                  style: const TextStyle(
                                    color: AppTheme.secondaryTeal,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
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

class _CreateClassDialog extends ConsumerStatefulWidget {
  const _CreateClassDialog();

  @override
  ConsumerState<_CreateClassDialog> createState() => _CreateClassDialogState();
}

class _CreateClassDialogState extends ConsumerState<_CreateClassDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _descController = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    final created = await ref
        .read(classActionsViewModelProvider.notifier)
        .createClass(
          name: _nameController.text,
          description: _descController.text,
        );
    if (!mounted) return;
    if (created != null) {
      Navigator.of(context).pop(
        'Created "${created.name}" • Join Code: ${created.joinCode}',
      );
    } else {
      final failure = ref.read(classActionsViewModelProvider).failure;
      setState(() {
        _submitting = false;
        _error = failure?.message ?? 'Could not create class.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Create New Class'),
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
              key: const Key('create_class_name_field'),
              controller: _nameController,
              enabled: !_submitting,
              decoration: const InputDecoration(
                labelText: 'Class Name',
                hintText: 'e.g., CS301 Artificial Intelligence',
              ),
              validator: AppValidators.validateClassName,
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('create_class_desc_field'),
              controller: _descController,
              enabled: !_submitting,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
                hintText: 'Room, schedule, or course overview',
              ),
              validator: AppValidators.validateClassDescription,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('create_class_confirm_button'),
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
              : const Text('Create'),
        ),
      ],
    );
  }
}
