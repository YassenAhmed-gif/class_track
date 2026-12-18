import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_constants.dart';
import '../../../data/models/quiz_models.dart';

class QuizBuilderState extends Equatable {
  const QuizBuilderState({
    required this.title,
    required this.questions,
    this.validationError,
  });

  final String title;
  final List<EditableQuizQuestion> questions;
  final String? validationError;

  factory QuizBuilderState.initial({
    String title = '',
    List<EditableQuizQuestion>? initialQuestions,
  }) {
    final questions = (initialQuestions != null &&
            initialQuestions.length == AppConstants.requiredQuizQuestions)
        ? List<EditableQuizQuestion>.from(initialQuestions)
        : List<EditableQuizQuestion>.generate(
            AppConstants.requiredQuizQuestions,
            EditableQuizQuestion.empty,
          );
    return QuizBuilderState(title: title, questions: questions);
  }

  bool get isComplete =>
      title.trim().length >= 2 &&
      title.trim().length <= 150 &&
      questions.length == AppConstants.requiredQuizQuestions &&
      questions.every((q) => q.isValid);

  QuizBuilderState copyWith({
    String? title,
    List<EditableQuizQuestion>? questions,
    String? validationError,
    bool clearError = false,
  }) {
    return QuizBuilderState(
      title: title ?? this.title,
      questions: questions ?? this.questions,
      validationError:
          clearError ? null : (validationError ?? this.validationError),
    );
  }

  @override
  List<Object?> get props => [title, questions, validationError];
}

class QuizBuilderViewModel extends StateNotifier<QuizBuilderState> {
  QuizBuilderViewModel({
    String initialTitle = '',
    List<EditableQuizQuestion>? initialQuestions,
  }) : super(
          QuizBuilderState.initial(
            title: initialTitle,
            initialQuestions: initialQuestions,
          ),
        );

  /// Public read-only access to the current builder state.
  QuizBuilderState get currentState => state;

  void setTitle(String title) {
    state = state.copyWith(title: title, clearError: true);
  }

  void applyAiDraft({
    required String lectureTitle,
    required List<EditableQuizQuestion> draftQuestions,
  }) {
    if (draftQuestions.length != AppConstants.requiredQuizQuestions) return;
    state = state.copyWith(
      title: lectureTitle,
      questions: List<EditableQuizQuestion>.from(draftQuestions),
      clearError: true,
    );
  }

  void updateQuestionPrompt(int questionIndex, String prompt) {
    final updated = List<EditableQuizQuestion>.from(state.questions);
    updated[questionIndex] = updated[questionIndex].copyWith(prompt: prompt);
    state = state.copyWith(questions: updated, clearError: true);
  }

  void updateOptionText(int questionIndex, int optionIndex, String text) {
    final updated = List<EditableQuizQuestion>.from(state.questions);
    final options = List<String>.from(updated[questionIndex].options);
    options[optionIndex] = text;
    updated[questionIndex] = updated[questionIndex].copyWith(options: options);
    state = state.copyWith(questions: updated, clearError: true);
  }

  void setCorrectOption(int questionIndex, int correctOptionIndex) {
    final updated = List<EditableQuizQuestion>.from(state.questions);
    updated[questionIndex] = updated[questionIndex].copyWith(
      correctOptionIndex: correctOptionIndex.clamp(0, 3),
    );
    state = state.copyWith(questions: updated, clearError: true);
  }

  bool validateForSave() {
    final trimmedTitle = state.title.trim();
    if (trimmedTitle.length < 2 || trimmedTitle.length > 150) {
      state = state.copyWith(
        validationError: 'Quiz title must be between 2 and 150 characters.',
      );
      return false;
    }
    if (state.questions.length != AppConstants.requiredQuizQuestions) {
      state = state.copyWith(
        validationError: 'Quiz must contain exactly 5 questions.',
      );
      return false;
    }
    for (var i = 0; i < state.questions.length; i++) {
      if (!state.questions[i].isValid) {
        state = state.copyWith(
          validationError:
              'Question ${i + 1} needs a prompt (5-500 chars) and 4 distinct non-empty options (max 250 chars each).',
        );
        return false;
      }
    }
    state = state.copyWith(clearError: true);
    return true;
  }
}
