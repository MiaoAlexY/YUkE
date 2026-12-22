import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  addDays, answerMatches, checkShortSentence, groupRange, groupSizes, joinSyllableAudio, judgeQuote, linkTimeLimitSeconds, localDate,
  locateForm, matchBoards, nextReview, parseBlank, parseQuoteText, parseShortSentence, quoteBlanksMatch, quotePlain, resolveQuoteWordKeys,
  shortSentencePlain, splitSyllableAudio, streak,
} from '../src/domain.ts';

test('分组：53 词按 chunk 与 even 两种口径切分', () => {
  assert.deepEqual(groupSizes(53, 14, 'chunk'), [14, 14, 14, 11]);
  assert.deepEqual(groupSizes(53, 14, 'even'), [14, 13, 13, 13]);
  assert.deepEqual(groupSizes(56, 14, 'chunk'), [14, 14, 14, 14]);
  assert.deepEqual(groupSizes(0, 14, 'chunk'), []);
  assert.deepEqual(groupRange([14, 14, 14, 11], 3), [42, 53]);
  assert.throws(() => groupRange([14], 1));
});

test('日期按上海时区计算', () => {
  // UTC 16:30 已是上海次日 00:30
  assert.equal(localDate(new Date('2026-11-18T16:30:00Z'), 'Asia/Shanghai'), '2026-11-19');
  assert.equal(addDays('2026-12-31', 1), '2027-01-01');
});

test('复习调度：答对进阶，答错回到第一档，走完即掌握', () => {
  const iv = [1, 2, 4];
  assert.deepEqual(nextReview(0, true, '2026-11-19', iv), { stage: 1, dueDate: '2026-11-21' });
  assert.deepEqual(nextReview(2, false, '2026-11-19', iv), { stage: 0, dueDate: '2026-11-20' });
  assert.deepEqual(nextReview(2, true, '2026-11-19', iv), { stage: 3, dueDate: null });
});

test('答案模糊匹配：大小写、空白与引号', () => {
  assert.ok(answerMatches('  Grammar ', 'grammar'));
  assert.ok(answerMatches('don’t  know', "don't know"));
  assert.ok(!answerMatches('grammer', 'grammar'));
});

test('连续打卡天数', () => {
  assert.equal(streak(['2026-11-17', '2026-11-18', '2026-11-19'], '2026-11-19'), 3);
  assert.equal(streak(['2026-11-17', '2026-11-18'], '2026-11-19'), 2); // 今天还没打卡，不断签
  assert.equal(streak(['2026-11-16'], '2026-11-19'), 0);
});

test('解析挖空标记', () => {
  assert.deepEqual(parseBlank('We [[discovered]] it.'), { before: 'We ', answer: 'discovered', after: ' it.' });
  assert.throws(() => parseBlank('no marker'));
});

test('音节音频按竖线分段，全空当作没填', () => {
  assert.equal(splitSyllableAudio(undefined), undefined);
  assert.equal(splitSyllableAudio('  '), undefined);
  assert.deepEqual(splitSyllableAudio('https://example.com/cu.mp3| |https://example.com/ous.mp3'),
    ['https://example.com/cu.mp3', '', 'https://example.com/ous.mp3']);
  assert.equal(joinSyllableAudio(['', '']), undefined);
  assert.equal(joinSyllableAudio(['https://example.com/cu.mp3', '', 'https://example.com/ous.mp3']),
    'https://example.com/cu.mp3||https://example.com/ous.mp3');
});

test('课文标注只认实际词形', () => {
  const en = 'She discovered a patient way to improve her memory.';
  assert.equal(locateForm(en, 'discovered').start, en.indexOf('discovered'));
  assert.throws(() => locateForm(en, 'discover'), /不在这一句里/);
  assert.throws(() => locateForm('Daily practices can increase what you keep.', 'practice'), /不在这一句里/);
  const twice = 'practice, then practice';
  assert.throws(() => locateForm(twice, 'practice'), /起始位置/);
  assert.equal(locateForm(twice, 'practice', 1).start, 0);
  assert.equal(locateForm(twice, 'practice', twice.lastIndexOf('practice') + 1).start, twice.lastIndexOf('practice'));
});

test('金句挖空可有多处，变形必须点名原形', () => {
  const text = 'She [[discovered]] a [[patient]] way.';
  const parsed = parseQuoteText(text);
  assert.deepEqual(parsed.forms, ['discovered', 'patient']);
  assert.equal(quotePlain(text), 'She discovered a patient way.');
  assert.equal(quoteBlanksMatch(parsed.forms, [' Discovered ', 'patient']), true);
  assert.equal(quoteBlanksMatch(parsed.forms, ['discover', 'patient']), false);
  const catalog = [
    { key: 's1-discover', headword: 'discover' },
    { key: 's1-patient', headword: 'patient' },
  ];
  assert.deepEqual(resolveQuoteWordKeys(text, catalog, ['discover', 's1-patient']), ['s1-discover', 's1-patient']);
  assert.throws(() => resolveQuoteWordKeys(text, catalog), /discovered/);
  assert.throws(() => parseQuoteText('no blanks'), /目标词/);
});

test('课本短句：听写和中译英比对整句，挖空比对各空，大小写不敏感', () => {
  const text = 'Please [[listen]] to the short sentence.';
  assert.deepEqual(parseShortSentence(text).forms, ['listen']);
  assert.equal(shortSentencePlain(text), 'Please listen to the short sentence.');
  assert.equal(checkShortSentence({
    mode: 'dictation', text, answerText: '  PLEASE LISTEN TO THE SHORT SENTENCE. ',
  }).correct, true);
  assert.equal(checkShortSentence({
    mode: 'translate', text, answerText: 'please listen to the short sentence.',
  }).correct, true);
  assert.equal(checkShortSentence({
    mode: 'cloze', text, blanks: [' Listen '],
  }).correct, true);
  assert.equal(checkShortSentence({
    mode: 'cloze', text, blanks: ['listens'],
  }).correct, false);
  assert.throws(() => parseShortSentence('no blanks'), /挖空/);
});

test('金句三关：低于 60 再试，60–85 可先过但不算定论，高于 85 是暂代分', () => {
  const low = judgeQuote({ stage: 'shadow', degraded: false, localScore: 59, textCorrect: null });
  assert.equal(low.advance, false);
  assert.equal(low.outcome, 'retry');
  assert.equal(low.message, '再试一次');
  assert.equal(low.coins, null);
  assert.equal(low.unlocksModule4, false);
  assert.equal(low.official, false);

  const mid = judgeQuote({ stage: 'shadow', degraded: false, localScore: 60, textCorrect: null });
  assert.equal(mid.advance, false);
  assert.equal(mid.outcome, 'choose');
  assert.match(mid.message, /先过/);
  assert.match(mid.message, /还待确认/);

  const skip = judgeQuote({ stage: 'shadow', degraded: false, localScore: 84, textCorrect: null, midChoice: 'skip' });
  assert.equal(skip.advance, true);
  assert.equal(skip.outcome, 'provisional_skip');
  assert.equal(skip.provisional, true);
  assert.equal(skip.coins, null);

  const high = judgeQuote({ stage: 'recite', degraded: false, localScore: 85, textCorrect: null });
  assert.equal(high.advance, true);
  assert.equal(high.outcome, 'provisional_high');
  assert.match(high.message, /通关成功/);
  assert.match(high.message, /不发学币/);
  assert.equal(high.official, false);

  const typed = judgeQuote({ stage: 'cloze', degraded: false, localScore: 10, textCorrect: true });
  assert.equal(typed.outcome, 'text_ok');
  assert.match(typed.message, /打字比对/);

  const wrong = judgeQuote({ stage: 'recite', degraded: false, localScore: 99, textCorrect: false });
  assert.equal(wrong.advance, false);
  assert.equal(wrong.outcome, 'text_wrong');

  const degraded = judgeQuote({ stage: 'shadow', degraded: true, localScore: 99, textCorrect: true });
  assert.equal(degraded.advance, true);
  assert.equal(degraded.outcome, 'degraded');
  assert.match(degraded.message, /降级完成/);
  assert.match(degraded.message, /暂定/);
  assert.equal(degraded.unlocksModule4, false);
  assert.equal(degraded.coins, null);
});

test('消消乐分局固定对数，连连看时限有下限', () => {
  assert.deepEqual(matchBoards(0), []);
  assert.deepEqual(matchBoards(6), [6]);
  assert.deepEqual(matchBoards(7), [6, 1]);
  assert.deepEqual(matchBoards(14), [6, 6, 2]);
  assert.equal(linkTimeLimitSeconds(1), 30);
  assert.equal(linkTimeLimitSeconds(4), 32);
  assert.equal(linkTimeLimitSeconds(14), 112);
  assert.throws(() => matchBoards(3, 0));
});
