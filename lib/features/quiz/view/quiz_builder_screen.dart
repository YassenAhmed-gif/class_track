import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/error_view.dart';
import '../../../data/models/quiz_models.dart';
import '../../ai_quiz_generator/view/ai_quiz_generator_screen.dart';
import '../../attendance/view/start_session_screen.dart';
import '../viewmodel/quiz_builder_viewmodel.dart';

class QuizBuilderScreen extends StatefulWidget {
  const QuizBuilderScreen({
    super.key,
    this.initialTitle = '',
    this.initialQuestions = const [],
    this.openAiGeneratorInitially = false,
  });

  final String initialTitle;
  final List<EditableQuizQuestion> initialQuestions;
  final bool openAiGeneratorInitially;

  @override
  State<QuizBuilderScreen> createState() => _QuizBuilderScreenState();
}

class _QuizBuilderScreenState extends State<QuizBuilderScreen> {
  late final QuizBuilderViewModel _vm;
  late final TextEditingController _titleController;
  late final List<TextEditingController> _promptControllers;
  late final List<List<TextEditingController>> _optionControllers;

  @override
  void initState() {
    super.initState();
    _vm = QuizBuilderViewModel(
      initialTitle: widget.initialTitle,
      initialQuestions: widget.initialQuestions,
    );
    final initial = _vm.currentState;
    _titleController = TextEditingController(text: initial.title);
    _promptControllers = initial.questions
        .map((q) => TextEditingController(text: q.prompt))
        .toList();
    _optionControllers = initial.questions
        .map(
          (q) => q.options
              .map((opt) => TextEditingController(text: opt))
              .toList(),
        )
        .toList();

    if (widget.openAiGeneratorInitially) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openAiGenerator();
      });
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    for (final c in _promptControllers) {
      c.dispose();
    }
    for (final group in _optionControllers) {
      for (final c in group) {
        c.dispose();
      }
    }
    _vm.dispose();
    super.dispose();
  }

  void _syncControllersFromState() {
    final current = _vm.currentState;
    _titleController.text = current.title;
    for (var i = 0; i < current.questions.length; i++) {
      _promptControllers[i].text = current.questions[i].prompt;
      for (var j = 0; j < 4; j++) {
        _optionControllers[i][j].text = current.questions[i].options[j];
      }
    }
  }

  Future<void> _openAiGenerator() async {
    final draft = await Navigator.of(context).push<AiGeneratedDraftResult>(
      MaterialPageRoute(
        builder: (_) => AiQuizGeneratorScreen(
          initialLectureTitle: _titleController.text,
        ),
      ),
    );

    if (draft != null && mounted) {
      setState(() {
        _vm.applyAiDraft(
          lectureTitle: draft.lectureTitle,
          draftQuestions: draft.questions,
        );
        _syncControllersFromState();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'AI draft loaded. Review and edit every question before saving.',
          ),
        ),
      );
    }
  }

  void _saveQuiz() {
    if (!_vm.validateForSave()) {
      setState(() {});
      return;
    }
    final current = _vm.currentState;
    Navigator.of(context).pop(
      QuizBuilderResult(
        title: current.title.trim(),
        questions: current.questions,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = _vm.currentState;
    return Scaffold(
      appBar: AppBar(
        title: const Text('5-Question Quiz Builder'),
        actions: [
          TextButton.icon(
            onPressed: _openAiGenerator,
            icon: const Icon(Icons.auto_awesome_rounded, color: Colors.white),
            label: const Text(
              'AI Draft',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (state.validationError != null) ...[
            AppErrorBanner(message: state.validationError!),
            const SizedBox(height: 12),
          ],
          TextField(
            key: const Key('quiz_title_field'),
            controller: _titleController,
            decoration: const InputDecoration(
              labelText: 'Quiz / Lecture Title',
              hintText: 'e.g., Lecture 4 – Neural Networks',
            ),
            onChanged: (v) => setState(() => _vm.setTitle(v)),
          ),
          const SizedBox(height: 16),
          ...List.generate(5, (qIdx) {
            final q = state.questions[qIdx];
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Question ${qIdx + 1} of 5',
                          style:
                              Theme.of(context).textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.primaryNavy,
                                  ),
                        ),
                        Icon(
                          q.isValid
                              ? Icons.check_circle_rounded
                              : Icons.pending_outlined,
                          size: 20,
                          color: q.isValid
                              ? AppTheme.acceptedGreen
                              : Colors.blueGrey,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      key: Key('quiz_q${qIdx}_prompt'),
                      controller: _promptControllers[qIdx],
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Question Text',
                      ),
                      onChanged: (v) => setState(
                        () => _vm.updateQuestionPrompt(qIdx, v),
                      ),
                    ),
                    const SizedBox(height: 10),
                    RadioGroup<int>(
                      groupValue: q.correctOptionIndex,
                      onChanged: (val) {
                        if (val != null) {
                          setState(
                            () => _vm.setCorrectOption(qIdx, val),
                          );
                        }
                      },
                      child: Column(
                        children: List.generate(4, (optIdx) {
                          final letter = String.fromCharCode(65 + optIdx);
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              children: [
                                Radio<int>(value: optIdx),
                                Expanded(
                                  child: TextField(
                                    key: Key('quiz_q${qIdx}_opt$optIdx'),
                                    controller: _optionControllers[qIdx][optIdx],
                                    decoration: InputDecoration(
                                      labelText: 'Option $letter',
                                      suffixText: q.correctOptionIndex == optIdx
                                          ? 'Correct'
                                          : null,
                                      suffixStyle: const TextStyle(
                                        color: AppTheme.acceptedGreen,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    onChanged: (v) => setState(
                                      () => _vm.updateOptionText(qIdx, optIdx, v),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            key: const Key('save_quiz_button'),
            onPressed: _saveQuiz,
            icon: const Icon(Icons.save_rounded),
            label: const Text('Save Approved 5-Question Quiz'),
          ),
        ],
      ),
    );
  }
}
