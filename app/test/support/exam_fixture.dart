import 'package:viaggio/domain/assessment/unit_exam.dart';

/// An approved Rome exam for widget tests.
const exam = UnitExam(
  id: 'exam-rome',
  regionId: 'rome',
  storyTitle: 'Ciao, Roma!',
  audioUrl: 'https://cdn/exam.mp3',
  listeningQuestions: [
    ExamQuestion(
      prompt: 'Where does Sara arrive?',
      options: ['Roma', 'Milano'],
      answer: 0,
      topic: 'places',
    ),
    ExamQuestion(
      prompt: 'What does she order?',
      options: ['Un tè', 'Un caffè'],
      answer: 1,
      topic: 'ordering at the bar',
    ),
  ],
  readingText: 'Mi chiamo Luca. Sono di Napoli.',
  readingQuestions: [
    ExamQuestion(
      prompt: 'What is his name?',
      options: ['Marco', 'Luca'],
      answer: 1,
      topic: 'mi chiamo',
    ),
    ExamQuestion(
      prompt: 'Where is he from?',
      options: ['Napoli', 'Roma'],
      answer: 0,
      topic: 'essere di',
    ),
  ],
  speakingTask: 'Order a coffee and ask for the bill.',
  speakingPhrases: ['Vorrei un caffè', 'Il conto, per favore'],
  writingPrompt: 'Tell Gatto about your day in Rome.',
);
