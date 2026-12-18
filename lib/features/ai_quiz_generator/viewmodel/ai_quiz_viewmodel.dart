import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/services/firebase_providers.dart';
import '../../../core/utils/validators.dart';
import '../../../data/models/quiz_models.dart';
import '../../../data/repositories/ai_quiz_repository.dart';

class AiQuizState extends Equatable {
  const AiQuizState({
    this.isGenerating = false,
    this.generatedQuestions = const [],
    this.lastLectureTitle = '',
    this.lastLatencyMs,
    this.lastModel,
    this.failure,
  });

  final bool isGenerating;
  final List<EditableQuizQuestion> generatedQuestions;
  final String lastLectureTitle;
  final int? lastLatencyMs;
  final String? lastModel;
  final AppFailure? failure;

  bool get usedLocalFallback => lastModel == 'local-draft-fallback';

  AiQuizState copyWith({
    bool? isGenerating,
    List<EditableQuizQuestion>? generatedQuestions,
    String? lastLectureTitle,
    int? lastLatencyMs,
    String? lastModel,
    AppFailure? failure,
    bool clearFailure = false,
  }) {
    return AiQuizState(
      isGenerating: isGenerating ?? this.isGenerating,
      generatedQuestions: generatedQuestions ?? this.generatedQuestions,
      lastLectureTitle: lastLectureTitle ?? this.lastLectureTitle,
      lastLatencyMs: lastLatencyMs ?? this.lastLatencyMs,
      lastModel: lastModel ?? this.lastModel,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }

  @override
  List<Object?> get props => [
        isGenerating,
        generatedQuestions,
        lastLectureTitle,
        lastLatencyMs,
        lastModel,
        failure,
      ];
}

class AiQuizViewModel extends StateNotifier<AiQuizState> {
  AiQuizViewModel({required AiQuizRepository aiQuizRepository})
      : _aiQuizRepository = aiQuizRepository,
        super(const AiQuizState());

  final AiQuizRepository _aiQuizRepository;

  Future<List<EditableQuizQuestion>?> generateQuestions(
    String lectureTitle,
  ) async {
    final titleError = AppValidators.validateLectureTitle(lectureTitle);
    if (titleError != null) {
      state = state.copyWith(
        failure: AppFailure(code: 'invalid-lecture-title', message: titleError),
      );
      return null;
    }

    state = state.copyWith(isGenerating: true, clearFailure: true);

    try {
      final result = await _aiQuizRepository.generateQuiz(
        lectureTitle: lectureTitle.trim(),
      );
      if (!mounted) return null;

      if (result.questions.length != 5 ||
          !result.questions.every((q) => q.isValid)) {
        state = state.copyWith(
          isGenerating: false,
          failure: const AppFailure(
            code: 'invalid-ai-questions',
            message:
                'AI returned incomplete questions. Please regenerate or edit manually.',
          ),
        );
        return null;
      }

      state = state.copyWith(
        isGenerating: false,
        generatedQuestions: List.unmodifiable(result.questions),
        lastLectureTitle: result.lectureTitle,
        lastLatencyMs: result.latencyMs,
        lastModel: result.model,
      );
      return result.questions;
    } catch (e) {
      if (!mounted) return null;
      state = state.copyWith(
        isGenerating: false,
        failure: AppFailure.fromObject(e),
      );
      return null;
    }
  }
}

final aiQuizViewModelProvider =
    StateNotifierProvider.autoDispose<AiQuizViewModel, AiQuizState>(
  (ref) => AiQuizViewModel(
    aiQuizRepository: ref.watch(aiQuizRepositoryProvider),
  ),
);
