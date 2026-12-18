import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/datasources/firebase_ai_quiz_repository.dart';
import '../../data/datasources/firebase_attendance_repository.dart';
import '../../data/datasources/firebase_auth_repository.dart';
import '../../data/datasources/firebase_class_repository.dart';
import '../../data/datasources/firebase_session_repository.dart';
import '../../data/models/user_profile.dart';
import '../../data/repositories/ai_quiz_repository.dart';
import '../../data/repositories/attendance_repository.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/class_repository.dart';
import '../../data/repositories/session_repository.dart';
import '../../firebase_options.dart';
import 'firebase_diagnostics_service.dart';
import 'location_service.dart';

// Runtime Firebase initialization & App Check status (overridden in main.dart)
final firebaseInitStatusProvider = Provider<FirebaseInitStatus>(
  (ref) => const FirebaseInitStatus(
    initialized: false,
    projectId: 'classtrack-2962a',
    appId: '',
    usingEmulator: DefaultFirebaseOptions.useFirebaseEmulator,
    emulatorHost: DefaultFirebaseOptions.emulatorHost,
    appCheckActivated: false,
  ),
);

// Low-level SDK providers (overridable in integration tests)
final firebaseAuthProvider = Provider<FirebaseAuth>(
  (ref) => FirebaseAuth.instance,
);

final firebaseFirestoreProvider = Provider<FirebaseFirestore>(
  (ref) => FirebaseFirestore.instance,
);

final firebaseFunctionsProvider = Provider<FirebaseFunctions>(
  (ref) => FirebaseFunctions.instance,
);

final firebaseStorageProvider = Provider<FirebaseStorage>(
  (ref) => FirebaseStorage.instance,
);

final firebaseDiagnosticsServiceProvider = Provider<FirebaseDiagnosticsService>(
  (ref) {
    final initStatus = ref.watch(firebaseInitStatusProvider);
    if (!initStatus.initialized) {
      return FirebaseDiagnosticsService(initStatus: initStatus);
    }
    return FirebaseDiagnosticsService(
      initStatus: initStatus,
      auth: ref.watch(firebaseAuthProvider),
      firestore: ref.watch(firebaseFirestoreProvider),
      functions: ref.watch(firebaseFunctionsProvider),
      storage: ref.watch(firebaseStorageProvider),
    );
  },
);

// Location Service provider (overridable with fake in unit/widget tests)
final locationServiceProvider = Provider<LocationService>(
  (ref) => const GeolocatorLocationService(),
);

// Repository providers (overridable with Fake Repositories in tests)
final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => FirebaseAuthRepository(
    auth: ref.watch(firebaseAuthProvider),
    firestore: ref.watch(firebaseFirestoreProvider),
  ),
);

final classRepositoryProvider = Provider<ClassRepository>(
  (ref) => FirebaseClassRepository(
    firestore: ref.watch(firebaseFirestoreProvider),
    auth: ref.watch(firebaseAuthProvider),
  ),
);

final sessionRepositoryProvider = Provider<SessionRepository>(
  (ref) => FirebaseSessionRepository(
    firestore: ref.watch(firebaseFirestoreProvider),
    auth: ref.watch(firebaseAuthProvider),
  ),
);

final attendanceRepositoryProvider = Provider<AttendanceRepository>(
  (ref) => FirebaseAttendanceRepository(
    firestore: ref.watch(firebaseFirestoreProvider),
    auth: ref.watch(firebaseAuthProvider),
  ),
);

final aiQuizRepositoryProvider = Provider<AiQuizRepository>(
  (ref) => FirebaseAiQuizRepository(
    auth: ref.watch(firebaseAuthProvider),
  ),
);

// Reactive current authenticated user profile stream
final authStateProvider = StreamProvider<UserProfile?>(
  (ref) {
    final status = ref.watch(firebaseInitStatusProvider);
    if (!status.initialized && status.initError != null) {
      return Stream<UserProfile?>.value(null);
    }
    return ref.watch(authRepositoryProvider).watchAuthState();
  },
);
