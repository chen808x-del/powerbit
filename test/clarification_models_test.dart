import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_tracker/features/ai/clarification_models.dart';

void main() {
  test('clarification sessions preserve answers and supplemental text', () {
    final question = ClarificationQuestion(
      id: 'q1',
      prompt: '是否保持现有日程？',
      type: ClarificationQuestionType.yesNo,
      options: const ['是', '否'],
    ).copyWithAnswer(selectedOptions: const ['是'], customText: '周三和周六训练');
    final session = const ClarificationSession()
        .addRound(ClarificationRound(analysis: '需要确认日程', questions: [question]))
        .withSupplement('肩膀不适，暂不增加肩推');

    final restored = ClarificationSession.decode(session.encode());

    expect(restored.rounds, hasLength(1));
    expect(restored.rounds.single.questions.single.selectedOptions, ['是']);
    expect(restored.rounds.single.questions.single.customText, '周三和周六训练');
    expect(restored.supplementalText, '肩膀不适，暂不增加肩推');
    expect(restored.promptTranscript, contains('用户补充信息'));
    expect(restored.allQuestionsAnswered, isTrue);
  });

  test('new clarification rounds keep prior answers editable', () {
    final first = const ClarificationSession().addRound(
      const ClarificationRound(
        analysis: '',
        questions: [
          ClarificationQuestion(
            id: 'q1',
            prompt: '一周几推？',
            type: ClarificationQuestionType.singleChoice,
            options: ['1', '2'],
          ),
        ],
      ),
    );
    final answered = first.replaceQuestion(
      0,
      0,
      first.rounds[0].questions[0].copyWithAnswer(selectedOptions: const ['2']),
    );
    final second = answered.addRound(
      const ClarificationRound(
        analysis: '',
        questions: [
          ClarificationQuestion(
            id: 'q2',
            prompt: '哪几天卧推？',
            type: ClarificationQuestionType.text,
          ),
        ],
      ),
    );

    expect(second.rounds[0].questions[0].answerSummary, '2');
    expect(second.allQuestionsAnswered, isFalse);
  });
}
