import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  addDays, answerMatches, groupRange, groupSizes, joinSyllableAudio, linkTimeLimitSeconds, localDate, locateForm,
  matchBoards, nextReview, parseBlank, splitSyllableAudio, streak,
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
