// 与后端接口对应的数据类型。

enum Accent { us, uk }

class Me {
  Me({required this.nickname, required this.accent, required this.streak, required this.checkedInToday,
      required this.learnedWords, required this.dueReviews, required this.wrongQuestions});
  final String nickname;
  final Accent accent;
  final int streak;
  final bool checkedInToday;
  final int learnedWords;
  final int dueReviews;
  final int wrongQuestions;

  factory Me.fromJson(Map<String, dynamic> j) {
    final u = j['user'] as Map<String, dynamic>;
    final s = j['stats'] as Map<String, dynamic>;
    return Me(
      nickname: u['nickname'] as String,
      accent: u['accent'] == 'uk' ? Accent.uk : Accent.us,
      streak: s['streak'] as int,
      checkedInToday: s['checkedInToday'] as bool,
      learnedWords: s['learnedWords'] as int,
      dueReviews: s['dueReviews'] as int,
      wrongQuestions: s['wrongQuestions'] as int,
    );
  }
}

class UnitSummary {
  UnitSummary(this.id, this.seq, this.title, this.wordCount, this.groupCount, this.completedGroups);
  final int id, seq, wordCount, groupCount, completedGroups;
  final String title;
  factory UnitSummary.fromJson(Map<String, dynamic> j) => UnitSummary(j['id'] as int, j['seq'] as int,
      j['title'] as String, j['wordCount'] as int, j['groupCount'] as int, j['completedGroups'] as int);
}

class Textbook {
  Textbook(this.id, this.name, this.units);
  final int id;
  final String name;
  final List<UnitSummary> units;
  factory Textbook.fromJson(Map<String, dynamic> j) => Textbook(j['id'] as int, j['name'] as String,
      (j['units'] as List).map((e) => UnitSummary.fromJson(e as Map<String, dynamic>)).toList());
}

class GroupInfo {
  GroupInfo(this.index, this.size, this.completed, this.unlocked, this.preview, [this.percent, this.matchCompleted = false]);
  final int index, size;
  final bool completed, unlocked;

  /// 本组消消乐已打完一局
  final bool matchCompleted;
  final List<String> preview;

  /// 学到一半时的完成百分比，未开始或已完成为 null
  final int? percent;
  bool get inProgress => percent != null;
  factory GroupInfo.fromJson(Map<String, dynamic> j) => GroupInfo(j['index'] as int, j['size'] as int,
      j['completed'] as bool, j['unlocked'] as bool, (j['preview'] as List).cast<String>(), j['percent'] as int?,
      j['matchCompleted'] == true);
}

class UnitGroups {
  UnitGroups(this.unitId, this.title, this.groups);
  final int unitId;
  final String title;
  final List<GroupInfo> groups;
  factory UnitGroups.fromJson(Map<String, dynamic> j) {
    final u = j['unit'] as Map<String, dynamic>;
    return UnitGroups(u['id'] as int, u['title'] as String,
        (j['groups'] as List).map((e) => GroupInfo.fromJson(e as Map<String, dynamic>)).toList());
  }
}

class Word {
  Word({required this.id, required this.headword, this.phonetic, this.pos, required this.meaning,
      required this.syllables, this.syllableAudio = const [], this.exampleEn, this.exampleCn, this.image,
      required this.choices, this.headwordChoices = const []});
  final int id;
  final String headword, meaning;
  final String? phonetic, pos, exampleEn, exampleCn, image;
  final List<String> syllables;

  /// 与音节对齐。空字符串表示这一段没有教研切片，用系统 TTS。
  final List<String> syllableAudio;
  final List<String> choices;

  /// 看义选英的四个单词选项。主路径不用
  final List<String> headwordChoices;

  factory Word.fromJson(Map<String, dynamic> j) => Word(
        id: j['id'] as int,
        headword: j['headword'] as String,
        phonetic: j['phonetic'] as String?,
        pos: j['pos'] as String?,
        meaning: j['meaning'] as String,
        syllables: (j['syllables'] as List).cast<String>(),
        syllableAudio: (j['syllableAudio'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        exampleEn: j['exampleEn'] as String?,
        exampleCn: j['exampleCn'] as String?,
        image: j['image'] as String?,
        choices: (j['choices'] as List).cast<String>(),
        headwordChoices: (j['headwordChoices'] as List?)?.cast<String>() ?? const [],
      );
}

/// 词表里的一条：未解锁的组只有单词，没有释义
class LexiconWord {
  LexiconWord({required this.groupIndex, required this.unlocked, required this.learned, required this.learnedToday,
      required this.due, required this.word});
  final int groupIndex;
  final bool unlocked, learned, learnedToday, due;
  final Word word;

  factory LexiconWord.fromJson(Map<String, dynamic> j) {
    final unlocked = j['unlocked'] as bool;
    return LexiconWord(
      groupIndex: j['groupIndex'] as int,
      unlocked: unlocked,
      learned: j['learned'] == true,
      learnedToday: j['learnedToday'] == true,
      due: j['due'] == true,
      word: unlocked
          ? Word.fromJson(j)
          : Word(id: j['id'] as int, headword: j['headword'] as String, meaning: '', syllables: const [], choices: const []),
    );
  }
}

class UnitLexicon {
  UnitLexicon(this.unitId, this.title, this.words);
  final int unitId;
  final String title;
  final List<LexiconWord> words;
  factory UnitLexicon.fromJson(Map<String, dynamic> j) {
    final u = j['unit'] as Map<String, dynamic>;
    return UnitLexicon(u['id'] as int, u['title'] as String,
        (j['words'] as List).map((e) => LexiconWord.fromJson(e as Map<String, dynamic>)).toList());
  }
}

class Sentence {
  Sentence(this.id, this.wordId, this.before, this.answer, this.after, this.translation, this.explanation);
  final int id, wordId;
  final String before, answer, after;
  final String? translation, explanation;
  String get full => '$before$answer$after';
  factory Sentence.fromJson(Map<String, dynamic> j) => Sentence(j['id'] as int, j['wordId'] as int,
      j['before'] as String, j['answer'] as String, j['after'] as String, j['translation'] as String?,
      j['explanation'] as String?);
}

class Question {
  Question(this.id, this.wordId, this.type, this.stem, this.options);
  final int id, wordId;
  final String type, stem;
  final List<String>? options;
  bool get isChoice => type == 'choice';
  factory Question.fromJson(Map<String, dynamic> j) => Question(j['id'] as int, j['wordId'] as int,
      j['type'] as String, j['stem'] as String, (j['options'] as List?)?.cast<String>());
}

class WrongQuestion extends Question {
  WrongQuestion(super.id, super.wordId, super.type, super.stem, super.options, this.headword, this.wrongCount);
  final String headword;
  final int wrongCount;
  factory WrongQuestion.fromJson(Map<String, dynamic> j) => WrongQuestion(j['id'] as int, j['wordId'] as int,
      j['type'] as String, j['stem'] as String, (j['options'] as List?)?.cast<String>(), j['headword'] as String,
      j['wrongCount'] as int);
}

/// 学到一半的进度：下次打开时从 step 继续
class Resume {
  Resume(this.step, this.stepCount, this.correct, this.answered);
  final int step, stepCount, correct, answered;
  factory Resume.fromJson(Map<String, dynamic> j) =>
      Resume(j['step'] as int, j['stepCount'] as int, j['correct'] as int, j['answered'] as int);
}

class GroupContent {
  GroupContent(this.unitId, this.unitTitle, this.index, this.total, this.words, this.sentences, this.questions,
      [this.resume]);
  final int unitId, index, total;
  final String unitTitle;
  final List<Word> words;
  final List<Sentence> sentences;
  final List<Question> questions;
  final Resume? resume;
  factory GroupContent.fromJson(Map<String, dynamic> j) {
    final u = j['unit'] as Map<String, dynamic>;
    return GroupContent(
      u['id'] as int,
      u['title'] as String,
      j['index'] as int,
      j['total'] as int,
      (j['words'] as List).map((e) => Word.fromJson(e as Map<String, dynamic>)).toList(),
      (j['sentences'] as List).map((e) => Sentence.fromJson(e as Map<String, dynamic>)).toList(),
      (j['questions'] as List).map((e) => Question.fromJson(e as Map<String, dynamic>)).toList(),
      j['resume'] == null ? null : Resume.fromJson(j['resume'] as Map<String, dynamic>),
    );
  }
}

class AnswerResult {
  AnswerResult(this.correct, this.answer, this.analysis);
  final bool correct;
  final String answer;
  final String? analysis;
  factory AnswerResult.fromJson(Map<String, dynamic> j) =>
      AnswerResult(j['correct'] as bool, j['answer'] as String, j['analysis'] as String?);
}

class PassageLine {
  PassageLine(this.seq, this.en, this.cn);
  final int seq;
  final String en, cn;
  factory PassageLine.fromJson(Map<String, dynamic> j) =>
      PassageLine(j['seq'] as int, j['en'] as String, j['cn'] as String);
}

class Passage {
  Passage(this.key, this.title, this.note, this.lines);
  final String key, title;
  final String? note;
  final List<PassageLine> lines;
  factory Passage.fromJson(Map<String, dynamic> j) => Passage(j['key'] as String, j['title'] as String,
      j['note'] as String?, (j['lines'] as List).map((e) => PassageLine.fromJson(e as Map<String, dynamic>)).toList());
}

class PassageMark {
  PassageMark(this.start, this.end, this.form, this.wordId, this.headword, this.meaning);
  final int start, end, wordId;
  final String form, headword, meaning;
  factory PassageMark.fromJson(Map<String, dynamic> j) => PassageMark(
        j['start'] as int, j['end'] as int, j['form'] as String, j['wordId'] as int,
        j['headword'] as String, j['meaning'] as String);
}

class HighlightLine {
  HighlightLine(this.seq, this.en, this.cn, this.marks);
  final int seq;
  final String en, cn;
  final List<PassageMark> marks;
  factory HighlightLine.fromJson(Map<String, dynamic> j) => HighlightLine(
        j['seq'] as int, j['en'] as String, j['cn'] as String,
        (j['marks'] as List).map((e) => PassageMark.fromJson(e as Map<String, dynamic>)).toList());
}

class HighlightPassage {
  HighlightPassage(this.key, this.title, this.note, this.lines);
  final String key, title;
  final String? note;
  final List<HighlightLine> lines;
  factory HighlightPassage.fromJson(Map<String, dynamic> j) => HighlightPassage(
        j['key'] as String, j['title'] as String, j['note'] as String?,
        (j['lines'] as List).map((e) => HighlightLine.fromJson(e as Map<String, dynamic>)).toList());
}

class HighlightSet {
  HighlightSet(this.index, this.notice, this.passages);
  final int index;
  final String notice;
  final List<HighlightPassage> passages;
  factory HighlightSet.fromJson(Map<String, dynamic> j) => HighlightSet(
        j['index'] as int, j['notice'] as String,
        (j['passages'] as List).map((e) => HighlightPassage.fromJson(e as Map<String, dynamic>)).toList());
}

class PassageSet {
  PassageSet(this.unitId, this.title, this.notice, this.passages);
  final int unitId;
  final String title, notice;
  final List<Passage> passages;
  factory PassageSet.fromJson(Map<String, dynamic> j) {
    final u = j['unit'] as Map<String, dynamic>;
    return PassageSet(u['id'] as int, u['title'] as String, j['notice'] as String,
        (j['passages'] as List).map((e) => Passage.fromJson(e as Map<String, dynamic>)).toList());
  }
}

class PlanTierOption {
  PlanTierOption(this.id, this.label, this.words, this.lines);
  final String id, label;
  final int words, lines;
  factory PlanTierOption.fromJson(Map<String, dynamic> j) =>
      PlanTierOption(j['id'] as String, j['label'] as String, j['words'] as int, j['lines'] as int);
}

class StudyPlan {
  StudyPlan({required this.tier, required this.note, required this.tiers, required this.wordsLearned,
      required this.linesFollowed, required this.wordsTarget, required this.linesTarget, required this.dueReviews});
  final String tier, note;
  final List<PlanTierOption> tiers;
  final int wordsLearned, linesFollowed, wordsTarget, linesTarget, dueReviews;

  String get label {
    for (final t in tiers) {
      if (t.id == tier) return t.label;
    }
    return tier;
  }

  factory StudyPlan.fromJson(Map<String, dynamic> j) {
    final today = j['today'] as Map<String, dynamic>;
    return StudyPlan(
      tier: j['tier'] as String,
      note: j['note'] as String,
      tiers: (j['tiers'] as List).map((e) => PlanTierOption.fromJson(e as Map<String, dynamic>)).toList(),
      wordsLearned: today['wordsLearned'] as int,
      linesFollowed: today['linesFollowed'] as int,
      wordsTarget: today['wordsTarget'] as int,
      linesTarget: today['linesTarget'] as int,
      dueReviews: today['dueReviews'] as int,
    );
  }
}

class CompleteResult {
  CompleteResult(this.streak, this.nextIndex);
  final int streak;
  final int? nextIndex;
  factory CompleteResult.fromJson(Map<String, dynamic> j) => CompleteResult(j['streak'] as int, j['nextIndex'] as int?);
}

class QuoteItem {
  QuoteItem(this.key, this.seq, this.text, this.plain, this.translation, this.note);
  final String key, text, plain, translation;
  final int seq;
  final String? note;
  factory QuoteItem.fromJson(Map<String, dynamic> j) => QuoteItem(
        j['key'] as String, j['seq'] as int, j['text'] as String, j['plain'] as String,
        j['translation'] as String, j['note'] as String?);
}

class QuoteProgress {
  QuoteProgress(this.key, this.stage, this.outcome, this.degraded, this.provisional);
  final String key, stage, outcome;
  final bool degraded, provisional;
  factory QuoteProgress.fromJson(Map<String, dynamic> j) => QuoteProgress(
        j['key'] as String, j['stage'] as String, j['outcome'] as String,
        j['degraded'] == true, j['provisional'] == true);
}

class QuoteSet {
  QuoteSet(this.notice, this.unlockNote, this.provisional, this.quotes, this.progress);
  final String notice, unlockNote;
  final bool provisional;
  final List<QuoteItem> quotes;
  final List<QuoteProgress> progress;
  factory QuoteSet.fromJson(Map<String, dynamic> j) => QuoteSet(
        j['notice'] as String, j['unlockNote'] as String, j['provisional'] == true,
        (j['quotes'] as List).map((e) => QuoteItem.fromJson(e as Map<String, dynamic>)).toList(),
        (j['progress'] as List).map((e) => QuoteProgress.fromJson(e as Map<String, dynamic>)).toList());
}

class QuoteDecision {
  QuoteDecision({required this.advance, required this.outcome, required this.provisional, required this.official,
      required this.unlocksModule4, required this.message, this.localScore});
  final bool advance, provisional, official, unlocksModule4;
  final String outcome, message;
  final int? localScore;
  factory QuoteDecision.fromJson(Map<String, dynamic> j) => QuoteDecision(
        advance: j['advance'] as bool,
        outcome: j['outcome'] as String,
        provisional: j['provisional'] == true,
        official: j['official'] == true,
        unlocksModule4: j['unlocksModule4'] == true,
        message: j['message'] as String,
        localScore: j['localScore'] as int?,
      );
}

class ShortSentenceItem {
  ShortSentenceItem(this.key, this.seq, this.text, this.plain, this.translation, this.note);
  final String key, text, plain, translation;
  final int seq;
  final String? note;
  factory ShortSentenceItem.fromJson(Map<String, dynamic> j) => ShortSentenceItem(
        j['key'] as String, j['seq'] as int, j['text'] as String, j['plain'] as String,
        j['translation'] as String, j['note'] as String?);
}

class ShortSentenceSet {
  ShortSentenceSet(this.notice, this.unlockNote, this.sentences);
  final String notice, unlockNote;
  final List<ShortSentenceItem> sentences;
  factory ShortSentenceSet.fromJson(Map<String, dynamic> j) => ShortSentenceSet(
        j['notice'] as String, j['unlockNote'] as String,
        (j['sentences'] as List).map((e) => ShortSentenceItem.fromJson(e as Map<String, dynamic>)).toList());
}

class ShortSentenceCheck {
  ShortSentenceCheck({required this.correct, required this.expected, required this.expectedBlanks, required this.mode});
  final bool correct;
  final String expected, mode;
  final List<String> expectedBlanks;
  factory ShortSentenceCheck.fromJson(Map<String, dynamic> j) => ShortSentenceCheck(
        correct: j['correct'] == true,
        expected: j['expected'] as String,
        expectedBlanks: (j['expectedBlanks'] as List).cast<String>(),
        mode: j['mode'] as String,
      );
}

/// 填空与拼写的模糊匹配，与后端规则一致：忽略大小写、首尾空白、多余空格与弯引号差异
String normalizeAnswer(String s) =>
    s.trim().toLowerCase().replaceAll(RegExp('[‘’]'), "'").replaceAll(RegExp(r'\s+'), ' ');

bool answerMatches(String input, String expected) => normalizeAnswer(input) == normalizeAnswer(expected);
