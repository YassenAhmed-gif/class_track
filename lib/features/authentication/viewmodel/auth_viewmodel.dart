import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/services/firebase_providers.dart';
import '../../../core/utils/validators.dart';
import '../../../data/models/user_profile.dart';
import '../../../data/repositories/auth_repository.dart';

class AuthActionState extends Equatable {
  const AuthActionState({
    this.isLoading = false,
    this.user,
    this.failure,
    this.infoMessage,
  });

  final bool isLoading;
  final UserProfile? user;
  final AppFailure? failure;
  final String? infoMessage;

  AuthActionState copyWith({
    bool? isLoading,
    UserProfile? user,
    AppFailure? failure,
    bool clearFailure = false,
    String? infoMessage,
    bool clearInfo = false,
  }) {
    return AuthActionState(
      isLoading: isLoading ?? this.isLoading,
      user: user ?? this.user,
      failure: clearFailure ? null : (failure ?? this.failure),
      infoMessage: clearInfo ? null : (infoMessage ?? this.infoMessage),
    );
  }

  @override
  List<Object?> get props => [isLoading, user, failure, infoMessage];
}

class AuthViewModel extends StateNotifier<AuthActionState> {
  AuthViewModel({required AuthRepository authRepository})
      : _authRepository = authRepository,
        super(const AuthActionState());

  final AuthRepository _authRepository;

  void clearMessages() {
    state = state.copyWith(clearFailure: true, clearInfo: true);
  }

  Future<bool> signIn({
    required String email,
    required String password,
  }) async {
    final emailError = AppValidators.validateEmail(email);
    if (emailError != null) {
      state = state.copyWith(
        failure: AppFailure(code: 'invalid-email', message: emailError),
        clearInfo: true,
      );
      return false;
    }
    final passError = AppValidators.validatePassword(password);
    if (passError != null) {
      state = state.copyWith(
        failure: AppFailure(code: 'invalid-password', message: passError),
        clearInfo: true,
      );
      return false;
    }

    state = state.copyWith(
      isLoading: true,
      clearFailure: true,
      clearInfo: true,
    );

    try {
      final profile = await _authRepository.signIn(
        email: email.trim(),
        password: password,
      );
      state = state.copyWith(isLoading: false, user: profile);
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        failure: AppFailure.fromObject(e),
      );
      return false;
    }
  }

  Future<bool> registerStudent({
    required String fullName,
    required String email,
    required String password,
  }) async {
    final nameError = AppValidators.validateFullName(fullName);
    if (nameError != null) {
      state = state.copyWith(
        failure: AppFailure(code: 'invalid-name', message: nameError),
        clearInfo: true,
      );
      return false;
    }
    final emailError = AppValidators.validateEmail(email);
    if (emailError != null) {
      state = state.copyWith(
        failure: AppFailure(code: 'invalid-email', message: emailError),
        clearInfo: true,
      );
      return false;
    }
    final passError = AppValidators.validatePassword(password);
    if (passError != null) {
      state = state.copyWith(
        failure: AppFailure(code: 'invalid-password', message: passError),
        clearInfo: true,
      );
      return false;
    }

    state = state.copyWith(
      isLoading: true,
      clearFailure: true,
      clearInfo: true,
    );

    try {
      final profile = await _authRepository.registerStudent(
        fullName: fullName.trim(),
        email: email.trim(),
        password: password,
      );
      state = state.copyWith(isLoading: false, user: profile);
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        failure: AppFailure.fromObject(e),
      );
      return false;
    }
  }

  Future<bool> sendPasswordReset(String email) async {
    final emailError = AppValidators.validateEmail(email);
    if (emailError != null) {
      state = state.copyWith(
        failure: AppFailure(code: 'invalid-email', message: emailError),
        clearInfo: true,
      );
      return false;
    }

    state = state.copyWith(
      isLoading: true,
      clearFailure: true,
      clearInfo: true,
    );

    try {
      await _authRepository.sendPasswordResetEmail(email.trim());
      state = state.copyWith(
        isLoading: false,
        infoMessage: 'Password reset link sent to ${email.trim()}.',
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        failure: AppFailure.fromObject(e),
      );
      return false;
    }
  }

  Future<bool> updateFullName({
    required String uid,
    required String fullName,
  }) async {
    final nameError = AppValidators.validateFullName(fullName);
    if (nameError != null) {
      state = state.copyWith(
        failure: AppFailure(code: 'invalid-name', message: nameError),
        clearInfo: true,
      );
      return false;
    }

    state = state.copyWith(
      isLoading: true,
      clearFailure: true,
      clearInfo: true,
    );

    try {
      final updated = await _authRepository.updateProfile(
        uid: uid,
        fullName: fullName.trim(),
      );
      state = state.copyWith(
        isLoading: false,
        user: updated,
        infoMessage: 'Profile updated successfully.',
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        failure: AppFailure.fromObject(e),
      );
      return false;
    }
  }

  Future<void> signOut() async {
    state = state.copyWith(isLoading: true, clearFailure: true);
    try {
      await _authRepository.signOut();
      state = const AuthActionState();
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        failure: AppFailure.fromObject(e),
      );
    }
  }
}

final authViewModelProvider =
    StateNotifierProvider<AuthViewModel, AuthActionState>(
  (ref) => AuthViewModel(
    authRepository: ref.watch(authRepositoryProvider),
  ),
);
