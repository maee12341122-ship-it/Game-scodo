import 'dart:io';

import 'package:maydan_quiz/quiz/question_bank.dart';

void main() {
  final errors = <String>[];
  final ids = <String>{};
  var total = 0;

  for (final category in QuizQuestionBank.categories) {
    final questions = QuizQuestionBank.byCategory(category.id);
    if (questions.isEmpty) {
      errors.add('Category ${category.id} has no questions.');
    }
    for (final question in questions) {
      total++;
      if (!ids.add(question.id)) {
        errors.add('Duplicate question id: ${question.id}.');
      }
      if (question.options.length != 4) {
        errors.add('Question ${question.id} must have exactly four options.');
      }
      if (!question.hasValidAnswer) {
        errors.add('Question ${question.id} has an invalid answer index.');
      }
      if (question.options.toSet().length != question.options.length) {
        errors.add('Question ${question.id} has duplicate options.');
      }
      if (question.prompt.trim().length < 8) {
        errors.add('Question ${question.id} has a prompt that is too short.');
      }
      if (question.explanation.trim().isEmpty) {
        errors.add('Question ${question.id} has no explanation.');
      }
      if (question.sourceLabel.trim().isEmpty) {
        errors.add('Question ${question.id} has no source label.');
      }
    }
  }

  stdout.writeln('Maydan prototype question bank audit');
  stdout.writeln('Categories: ${QuizQuestionBank.categories.length}');
  stdout.writeln('Questions: $total');
  stdout.writeln('Unique identifiers: ${ids.length}');
  stdout.writeln('Structural errors: ${errors.length}');
  for (final error in errors) {
    stderr.writeln('ERROR: $error');
  }
  if (errors.isNotEmpty) exitCode = 1;
  stdout.writeln(
    'Content status: prototype only; editorial source verification is still required.',
  );
}
