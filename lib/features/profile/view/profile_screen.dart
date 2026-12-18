import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/services/firebase_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/error_view.dart';
import '../../authentication/viewmodel/auth_viewmodel.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(authViewModelProvider.notifier).clearMessages();
      }
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final userAsync = ref.watch(authStateProvider);
    final authAction = ref.watch(authViewModelProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Profile & Account')),
      body: userAsync.when(
        loading: () => const AppLoadingView(),
        error: (err, _) => Padding(
          padding: const EdgeInsets.all(20),
          child: AppErrorBanner(message: err.toString()),
        ),
        data: (user) {
          if (user == null) {
            return const AppEmptyState(
              icon: Icons.person_off_outlined,
              title: 'Not signed in',
              subtitle: 'Please sign in to view your profile.',
            );
          }

          if (!_initialized) {
            _nameController.text = user.fullName;
            _initialized = true;
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: CircleAvatar(
                      radius: 40,
                      backgroundColor: AppTheme.primaryNavy,
                      child: Text(
                        user.fullName.isNotEmpty
                            ? user.fullName[0].toUpperCase()
                            : '?',
                        style: const TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: Chip(
                      label: Text(
                        user.isTeacher ? 'TEACHER' : 'STUDENT',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primaryNavy,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (authAction.failure != null) ...[
                    AppErrorBanner(message: authAction.failure!.message),
                    const SizedBox(height: 12),
                  ],
                  if (authAction.infoMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.acceptedGreenBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        authAction.infoMessage!,
                        style: const TextStyle(color: AppTheme.acceptedGreen),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextFormField(
                    controller: _nameController,
                    decoration: const InputDecoration(
                      labelText: 'Full Name',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                    validator: AppValidators.validateFullName,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    initialValue: user.email,
                    enabled: false,
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: authAction.isLoading
                        ? null
                        : () {
                            if (_formKey.currentState?.validate() ?? false) {
                              ref
                                  .read(authViewModelProvider.notifier)
                                  .updateFullName(
                                    uid: user.uid,
                                    fullName: _nameController.text,
                                  );
                            }
                          },
                    child: authAction.isLoading
                        ? const SizedBox(
                            height: 22,
                            width: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Save Changes'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => context.push('/firebase-check'),
                    icon: const Icon(Icons.cloud_done_outlined),
                    label: const Text('Check Firebase Connection'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: authAction.isLoading
                        ? null
                        : () =>
                            ref.read(authViewModelProvider.notifier).signOut(),
                    icon: const Icon(Icons.logout_rounded),
                    label: const Text('Sign Out'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
