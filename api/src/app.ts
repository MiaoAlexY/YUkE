// HTTP 接口。单词主路径，加上词表、专项练习和学完一组后的消消乐。

import Fastify, { type FastifyInstance, type FastifyRequest } from 'fastify';
import compress from '@fastify/compress';
import cors from '@fastify/cors';
import fastifyStatic from '@fastify/static';
import { randomBytes } from 'node:crypto';
import { existsSync } from 'node:fs';
import { resolve } from 'node:path';
import { tx, type DB } from './db.ts';
import { config as defaultConfig } from './config.ts';
import { registerAdmin } from './admin.ts';
import { KIND_LABEL } from './report.ts';
import {
  answerMatches, checkShortSentence, firstReview, groupRange, groupSizes, judgeQuote, localDate, nextReview, parseBlank, parseQuoteText,
  PRACTICE_LABEL, QUOTE_STAGES, quoteBlanksMatch, quotePlain, SHORT_SENTENCE_MODES, shortSentencePlain, streak,
  type QuoteStage, type ShortSentenceMode,
} from './domain.ts';

type Config = typeof defaultConfig;

interface WordRow {
  id: number; key: string; unit_id: number; seq: number; headword: string; phonetic: string | null;
  pos: string | null; meaning: string; syllables: string | null; example_en: string | null;
  example_cn: string | null; image_url: string | null; syllable_audio: string | null;
}
interface User { id: number; nickname: string; accent: 'us' | 'uk'; plan_tier: string }

import { HttpError, intParam } from './errors.ts';

function shuffle<T>(arr: T[]): T[] {
  const a = [...arr];
  for (let i = a.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [a[i], a[j]] = [a[j], a[i]];
  }
  return a;
}

export function buildApp(db: DB, cfg: Config = defaultConfig, now: () => Date = () => new Date()): FastifyInstance {
  const app = Fastify({ logger: process.env.NODE_ENV !== 'test' });
  const today = () => localDate(now(), cfg.timeZone);

  app.register(cors, { origin: true });
  // 网页版引擎与字体约 12.7 MB，gzip 后约 5 MB；wasm 默认不在压缩类型里，单独加上
  app.register(compress, {
    threshold: 1024,
    customTypes: /^(text\/|application\/(javascript|json|wasm)|font\/|application\/font)/,
  });

  app.setErrorHandler((err: Error & { statusCode?: number; validation?: unknown }, _req, reply) => {
    const status = err.statusCode ?? 500;
    if (status >= 500) app.log.error(err);
    reply.status(status).send({ error: status >= 500 ? '服务器内部错误' : err.message });
  });

  // ---------- 鉴权 ----------
  const userStmt = db.prepare('SELECT id, nickname, accent, plan_tier FROM app_user WHERE token = ?');
  function auth(req: FastifyRequest): User {
    const m = /^Bearer (.+)$/.exec(req.headers.authorization ?? '');
    const user = m ? (userStmt.get(m[1]) as User | undefined) : undefined;
    if (!user) throw new HttpError(401, '请先登录');
    return user;
  }

  // ---------- 内容查询 ----------
  const unitWords = (unitId: number) =>
    db.prepare('SELECT * FROM word WHERE unit_id = ? AND archived = 0 ORDER BY seq').all(unitId) as unknown as WordRow[];

  function requireUnit(unitId: number) {
    const unit = db.prepare('SELECT id, seq, title, textbook_id FROM unit WHERE id = ?').get(unitId) as
      { id: number; seq: number; title: string; textbook_id: number } | undefined;
    if (!unit) throw new HttpError(404, '单元不存在');
    return unit;
  }

  function completedGroups(userId: number, unitId: number): Set<number> {
    const rows = db.prepare('SELECT group_index FROM group_progress WHERE user_id = ? AND unit_id = ?')
      .all(userId, unitId) as { group_index: number }[];
    return new Set(rows.map((r) => r.group_index));
  }

  /** 单元内顺序解锁：第 0 组开放，其余须前一组已完成（已完成的组可随时回看） */
  const isUnlocked = (done: Set<number>, index: number) => index === 0 || done.has(index) || done.has(index - 1);

  function groupIndexAt(sizes: number[], offset: number): number {
    let cursor = 0;
    for (let g = 0; g < sizes.length; g++) {
      if (offset < cursor + sizes[g]) return g;
      cursor += sizes[g];
    }
    return Math.max(0, sizes.length - 1);
  }

  /** 干扰项只能来自已解锁的词，避免还锁着的组把释义泄出去 */
  function unlockedWords(userId: number, unitId: number): WordRow[] {
    const words = unitWords(unitId);
    const sizes = groupSizes(words.length, cfg.groupSize, cfg.groupMode);
    const done = completedGroups(userId, unitId);
    return words.filter((_, i) => isUnlocked(done, groupIndexAt(sizes, i)));
  }

  /** 四选一：正确答案加最多 3 个不重复的干扰项。干扰项取 pool，不足 4 个就少几个 */
  function optionList(correct: string, pool: string[]): string[] {
    const others = shuffle(pool.filter((x) => x !== correct));
    return shuffle([correct, ...[...new Set(others)].slice(0, 3)]);
  }

  function wordDto(w: WordRow, pool: WordRow[]) {
    const syllables = w.syllables ? w.syllables.split('-') : [w.headword];
    let syllableAudio: string[] | undefined;
    if (w.syllable_audio) {
      try {
        const parsed = JSON.parse(w.syllable_audio) as unknown;
        if (Array.isArray(parsed)) syllableAudio = parsed.map((x) => (typeof x === 'string' ? x : ''));
      } catch { /* 坏数据不当成切片 */ }
    }
    return {
      id: w.id, key: w.key, headword: w.headword, phonetic: w.phonetic, pos: w.pos, meaning: w.meaning,
      syllables,
      ...(syllableAudio?.some((u) => u.trim()) ? { syllableAudio } : {}),
      exampleEn: w.example_en, exampleCn: w.example_cn, image: w.image_url,
      choices: optionList(w.meaning, pool.map((x) => x.meaning)),
      headwordChoices: optionList(w.headword, pool.map((x) => x.headword)),
    };
  }

  function sentencesFor(wordIds: number[]) {
    if (wordIds.length === 0) return [];
    const rows = db.prepare(
      `SELECT id, word_id, text, translation, explanation, explanation_status FROM sentence
       WHERE archived = 0 AND word_id IN (${wordIds.map(() => '?').join(',')}) ORDER BY id`,
    ).all(...wordIds) as { id: number; word_id: number; text: string; translation: string | null;
      explanation: string | null; explanation_status: string }[];
    return rows.map((s) => ({
      id: s.id, wordId: s.word_id, ...parseBlank(s.text), translation: s.translation,
      // 只展示教研审核通过的讲解
      explanation: s.explanation_status === 'approved' ? s.explanation : null,
    }));
  }

  function questionsFor(wordIds: number[]) {
    if (wordIds.length === 0) return [];
    const rows = db.prepare(
      `SELECT id, word_id, type, stem, options FROM question
       WHERE archived = 0 AND word_id IN (${wordIds.map(() => '?').join(',')}) ORDER BY id`,
    ).all(...wordIds) as { id: number; word_id: number; type: string; stem: string; options: string | null }[];
    // 不下发答案，由服务端判定并记录错题
    return rows.map((q) => ({ id: q.id, wordId: q.word_id, type: q.type, stem: q.stem,
      options: q.options ? (JSON.parse(q.options) as string[]) : null }));
  }

  // ---------- 接口 ----------
  app.get('/api/health', async () => ({ ok: true }));

  app.post('/api/users', async (req) => {
    const nickname = String((req.body as { nickname?: unknown })?.nickname ?? '').trim();
    if (nickname.length < 1 || nickname.length > 20) throw new HttpError(400, '昵称须为 1–20 个字');
    const token = randomBytes(24).toString('base64url');
    const r = db.prepare('INSERT INTO app_user (nickname, token, created_at) VALUES (?, ?, ?)')
      .run(nickname, token, now().toISOString());
    return { token, user: { id: Number(r.lastInsertRowid), nickname, accent: 'us' } };
  });

  app.get('/api/me', async (req) => {
    const user = auth(req);
    const dates = (db.prepare('SELECT date FROM checkin WHERE user_id = ?').all(user.id) as { date: string }[])
      .map((r) => r.date);
    const t = today();
    const counts = db.prepare(
      `SELECT COUNT(uw.learned_at) AS learned,
              SUM(CASE WHEN uw.due_date IS NOT NULL AND uw.due_date <= ? THEN 1 ELSE 0 END) AS due
       FROM user_word uw JOIN word w ON w.id = uw.word_id
       WHERE uw.user_id = ? AND w.archived = 0`,
    ).get(t, user.id) as { learned: number; due: number | null };
    const wrong = db.prepare(
      `SELECT COUNT(*) AS n FROM wrong_question wq
       JOIN question q ON q.id = wq.question_id JOIN word w ON w.id = q.word_id
       WHERE wq.user_id = ? AND wq.resolved = 0 AND q.archived = 0 AND w.archived = 0`,
    ).get(user.id) as { n: number };
    return {
      user,
      stats: { streak: streak(dates, t), checkedInToday: dates.includes(t), learnedWords: counts.learned,
        dueReviews: counts.due ?? 0, wrongQuestions: wrong.n },
    };
  });

  app.patch('/api/me', async (req) => {
    const user = auth(req);
    const accent = (req.body as { accent?: unknown })?.accent;
    if (accent !== 'us' && accent !== 'uk') throw new HttpError(400, 'accent 只能是 us 或 uk');
    db.prepare('UPDATE app_user SET accent = ? WHERE id = ?').run(accent, user.id);
    return { user: { ...user, accent } };
  });

  function planView(user: User) {
    const tier = cfg.planTiers.find((t) => t.id === user.plan_tier) ?? cfg.planTiers[1];
    const t = today();
    const learned = (db.prepare(
      `SELECT uw.learned_at AS learned_at FROM user_word uw JOIN word w ON w.id = uw.word_id
       WHERE uw.user_id = ? AND uw.learned_at IS NOT NULL AND w.archived = 0`,
    ).all(user.id) as { learned_at: string }[])
      .filter((r) => localDate(new Date(r.learned_at), cfg.timeZone) === t).length;
    const lines = db.prepare('SELECT COUNT(*) AS n FROM follow_log WHERE user_id = ? AND date = ?')
      .get(user.id, t) as { n: number };
    const due = db.prepare(
      `SELECT COUNT(*) AS n FROM user_word uw JOIN word w ON w.id = uw.word_id
       WHERE uw.user_id = ? AND w.archived = 0 AND uw.due_date IS NOT NULL AND uw.due_date <= ?`,
    ).get(user.id, t) as { n: number };
    return {
      tier: tier.id,
      provisional: true,
      note: '各档每日词数和跟读句数暂定，待产品确认。标准档按默认一组 14 个词；轻松约半组，进阶约两组。学习仍按组进行，一组的词数可能超过轻松档。',
      tiers: cfg.planTiers,
      today: {
        wordsLearned: learned, linesFollowed: lines.n, wordsTarget: tier.words, linesTarget: tier.lines, dueReviews: due.n,
      },
    };
  }

  app.get('/api/plan', async (req) => planView(auth(req)));

  app.patch('/api/plan', async (req) => {
    const user = auth(req);
    const tier = String((req.body as { tier?: unknown })?.tier ?? '');
    if (!cfg.planTiers.some((t) => t.id === tier)) throw new HttpError(400, '难度档只能是 easy、standard 或 advanced');
    db.prepare('UPDATE app_user SET plan_tier = ? WHERE id = ?').run(tier, user.id);
    return planView({ ...user, plan_tier: tier });
  });

  // 账号注销：删除该学生的全部数据
  app.delete('/api/me', async (req, reply) => {
    const user = auth(req);
    db.prepare('DELETE FROM app_user WHERE id = ?').run(user.id);
    reply.status(204).send();
  });

  app.get('/api/textbooks', async (req) => {
    const user = auth(req);
    const books = db.prepare('SELECT id, code, name FROM textbook ORDER BY id').all() as
      { id: number; code: string; name: string }[];
    return books.map((b) => ({
      ...b,
      units: (db.prepare(
        `SELECT u.id, u.seq, u.title, COUNT(w.id) AS wordCount FROM unit u
         LEFT JOIN word w ON w.unit_id = u.id AND w.archived = 0
         WHERE u.textbook_id = ? GROUP BY u.id ORDER BY u.seq`,
      ).all(b.id) as { id: number; seq: number; title: string; wordCount: number }[]).map((u) => ({
        ...u,
        groupCount: groupSizes(u.wordCount, cfg.groupSize, cfg.groupMode).length,
        completedGroups: completedGroups(user.id, u.id).size,
      })),
    }));
  });

  app.get('/api/units/:unitId/passages', async (req) => {
    auth(req);
    const unit = requireUnit(intParam((req.params as { unitId: string }).unitId, 'unitId'));
    const passages = db.prepare('SELECT id, key, title, note FROM passage WHERE unit_id = ? AND archived = 0 ORDER BY seq, id')
      .all(unit.id) as { id: number; key: string; title: string; note: string | null }[];
    const linesOf = db.prepare('SELECT seq, en, cn FROM passage_line WHERE passage_id = ? ORDER BY seq, id');
    return {
      unit: { id: unit.id, seq: unit.seq, title: unit.title },
      notice: '未获教材授权前，这里只应出现原创示例，不要放入课文原文。',
      passages: passages.map((p) => ({
        key: p.key, title: p.title, note: p.note,
        lines: linesOf.all(p.id) as { seq: number; en: string; cn: string }[],
      })),
    };
  });

  // 学完本组后看课文高亮。只返回本组词、且由教研标出的实际词形。
  // 消消乐是否必须先打完才开放，解锁判定表仍待确认，这里与消消乐相同：学完本组即可看。
  app.get('/api/units/:unitId/groups/:index/highlights', async (req) => {
    const user = auth(req);
    const p = req.params as { unitId: string; index: string };
    const unit = requireUnit(intParam(p.unitId, 'unitId'));
    const index = intParam(p.index, 'index');
    const words = unitWords(unit.id);
    const sizes = groupSizes(words.length, cfg.groupSize, cfg.groupMode);
    if (index >= sizes.length) throw new HttpError(404, '分组不存在');
    if (!completedGroups(user.id, unit.id).has(index)) throw new HttpError(403, '请先学完这一组');
    const [s, e] = groupRange(sizes, index);
    const passages = db.prepare('SELECT id, key, title, note FROM passage WHERE unit_id = ? AND archived = 0 ORDER BY seq, id')
      .all(unit.id) as { id: number; key: string; title: string; note: string | null }[];
    const linesOf = db.prepare('SELECT seq, en, cn FROM passage_line WHERE passage_id = ? ORDER BY seq, id');
    const groupIds = words.slice(s, e).map((w) => w.id);
    const marksOf = groupIds.length === 0 ? null : db.prepare(
      `SELECT pm.line_seq AS lineSeq, pm.start_at AS startAt, pm.form, w.id AS wordId, w.headword, w.meaning
       FROM passage_mark pm JOIN word w ON w.id = pm.word_id
       WHERE pm.passage_id = ? AND w.archived = 0 AND w.id IN (${groupIds.map(() => '?').join(',')})
       ORDER BY pm.line_seq, pm.start_at`,
    );
    const out = [];
    for (const passage of passages) {
      const lines = linesOf.all(passage.id) as { seq: number; en: string; cn: string }[];
      const marks = (marksOf ? marksOf.all(passage.id, ...groupIds) : []) as {
        lineSeq: number; startAt: number; form: string; wordId: number; headword: string; meaning: string;
      }[];
      if (marks.length === 0) continue;
      const byLine = new Map<number, typeof marks>();
      for (const m of marks) {
        const list = byLine.get(m.lineSeq) ?? [];
        list.push(m);
        byLine.set(m.lineSeq, list);
      }
      out.push({
        key: passage.key, title: passage.title, note: passage.note,
        lines: lines.map((line) => ({
          seq: line.seq, en: line.en, cn: line.cn,
          marks: (byLine.get(line.seq) ?? []).map((m) => ({
            start: m.startAt, end: m.startAt + m.form.length, form: m.form,
            wordId: m.wordId, headword: m.headword, meaning: m.meaning,
          })),
        })),
      });
    }
    return {
      index,
      notice: '只高亮内容里标出的实际词形，不按单词原形自动扫描。学完本组即可查看。',
      passages: out,
    };
  });

  app.post('/api/units/:unitId/follow', async (req) => {
    const user = auth(req);
    const unit = requireUnit(intParam((req.params as { unitId: string }).unitId, 'unitId'));
    const b = (req.body ?? {}) as { key?: unknown; seq?: unknown };
    const key = String(b.key ?? '');
    const seq = intParam(b.seq, 'seq');
    const passage = db.prepare('SELECT id FROM passage WHERE key = ? AND unit_id = ? AND archived = 0').get(key, unit.id) as { id: number } | undefined;
    if (!passage) throw new HttpError(404, '课文不存在');
    if (!db.prepare('SELECT 1 FROM passage_line WHERE passage_id = ? AND seq = ?').get(passage.id, seq)) {
      throw new HttpError(404, '句子不存在');
    }
    db.prepare(
      `INSERT OR IGNORE INTO follow_log (user_id, line_key, date, unit_id, created_at) VALUES (?, ?, ?, ?, ?)`,
    ).run(user.id, `${key}#${seq}`, today(), unit.id, now().toISOString());
    return { ok: true };
  });

  const quoteNotice = '这些句子是原创示例，不是教材原文。语音评测厂商还没选定，分数是本机音量暂代，不是正式语音评测分。录音只留在这台设备上。';
  const quoteUnlockNote = '60–85 分是否算通关、是否发学币，以及降级完成是否算通过、是否解锁模块四，都还待确认。本次不发学币，也不据此解锁模块四。';

  function requireQuotesUnlocked(userId: number, unitId: number) {
    // 文档里模块三要模块一和模块二都完成。消消乐是否必须先打完，解锁判定仍待确认。
    // 这里与课文高亮相同：学完一组即可进入，不把消消乐写成硬条件。
    if (completedGroups(userId, unitId).size === 0) throw new HttpError(403, '请先学完一组再闯关');
  }

  app.get('/api/units/:unitId/quotes', async (req) => {
    const user = auth(req);
    const unit = requireUnit(intParam((req.params as { unitId: string }).unitId, 'unitId'));
    requireQuotesUnlocked(user.id, unit.id);
    const rows = db.prepare(
      'SELECT id, key, seq, text, translation, note FROM quote WHERE unit_id = ? AND archived = 0 ORDER BY seq, id',
    ).all(unit.id) as { id: number; key: string; seq: number; text: string; translation: string; note: string | null }[];
    const progress = db.prepare(
      `SELECT q.key AS key, a.stage AS stage, a.outcome AS outcome, a.degraded AS degraded,
              a.provisional AS provisional, a.local_score AS localScore
       FROM quote_attempt a JOIN quote q ON q.id = a.quote_id
       WHERE a.user_id = ? AND q.unit_id = ? AND q.archived = 0
       ORDER BY a.id`,
    ).all(user.id, unit.id) as {
      key: string; stage: string; outcome: string; degraded: number; provisional: number; localScore: number | null;
    }[];
    return {
      unit: { id: unit.id, seq: unit.seq, title: unit.title },
      notice: quoteNotice,
      unlockNote: quoteUnlockNote,
      provisional: true,
      official: false,
      quotes: rows.map((q) => ({
        key: q.key, seq: q.seq, text: q.text, plain: quotePlain(q.text), translation: q.translation, note: q.note,
      })),
      progress: progress.map((p) => ({
        key: p.key, stage: p.stage, outcome: p.outcome, degraded: p.degraded === 1,
        provisional: p.provisional === 1, localScore: p.localScore,
      })),
    };
  });

  app.post('/api/units/:unitId/quotes/:key', async (req) => {
    const user = auth(req);
    const params = req.params as { unitId: string; key: string };
    const unit = requireUnit(intParam(params.unitId, 'unitId'));
    requireQuotesUnlocked(user.id, unit.id);
    const body = (req.body ?? {}) as Record<string, unknown>;
    for (const banned of ['audio', 'recording', 'clip', 'samples', 'blob', 'pcm']) {
      if (banned in body) throw new HttpError(400, '录音不上传，只留在这台设备上');
    }
    const stage = body.stage;
    if (stage !== 'shadow' && stage !== 'cloze' && stage !== 'recite') throw new HttpError(400, '关卡不正确');
    const quote = db.prepare(
      'SELECT id, text FROM quote WHERE key = ? AND unit_id = ? AND archived = 0',
    ).get(params.key, unit.id) as { id: number; text: string } | undefined;
    if (!quote) throw new HttpError(404, '金句不存在');
    const prev = QUOTE_STAGES[QUOTE_STAGES.indexOf(stage) - 1] as QuoteStage | undefined;
    if (prev && !db.prepare('SELECT 1 FROM quote_attempt WHERE user_id = ? AND quote_id = ? AND stage = ?').get(user.id, quote.id, prev)) {
      throw new HttpError(409, '请先完成上一关');
    }
    const degraded = body.degraded === true;
    let localScore: number | null = null;
    if (body.localScore != null && body.localScore !== '') {
      if (typeof body.localScore !== 'number' || !Number.isInteger(body.localScore) || body.localScore < 0 || body.localScore > 100) {
        throw new HttpError(400, '本地暂代分须为 0–100 的整数');
      }
      localScore = body.localScore;
    }
    let blanks: string[] | null = null;
    if (body.blanks != null) {
      if (!Array.isArray(body.blanks) || body.blanks.some((x) => typeof x !== 'string')) throw new HttpError(400, '填空须为字符串数组');
      blanks = body.blanks;
    }
    let text: string | null = null;
    if (body.text != null) {
      if (typeof body.text !== 'string') throw new HttpError(400, '原句须为文本');
      text = body.text;
    }
    const midChoice = body.midChoice == null ? null : body.midChoice;
    if (midChoice != null && midChoice !== 'retry' && midChoice !== 'skip') throw new HttpError(400, '先过或再试的选择不正确');
    const { forms } = parseQuoteText(quote.text);
    const plain = quotePlain(quote.text);
    let textCorrect: boolean | null = null;
    if (stage === 'shadow') {
      if (degraded && blanks) textCorrect = quoteBlanksMatch(forms, blanks);
    } else if (stage === 'cloze') {
      if (blanks) textCorrect = quoteBlanksMatch(forms, blanks);
    } else if (text != null) {
      textCorrect = answerMatches(text, plain);
    }
    const decision = judgeQuote({
      stage, degraded, localScore, textCorrect, midChoice: midChoice as 'retry' | 'skip' | null,
    });
    const scored = !degraded && textCorrect == null && localScore != null;
    if (decision.advance) {
      db.prepare(
        `INSERT INTO quote_attempt (user_id, quote_id, stage, outcome, local_score, degraded, provisional, created_at)
         VALUES (?, ?, ?, ?, ?, ?, 1, ?)`,
      ).run(user.id, quote.id, stage, decision.outcome, scored ? localScore : null, degraded ? 1 : 0, now().toISOString());
    }
    return {
      ...decision,
      localScore: scored ? localScore : null,
      scoreSource: scored ? 'local-energy' : null,
    };
  });

  // 课本短句练习。与课文听读、课外原句、金句闯关分开。
  // 入口暂定与课文听读相同：进入单元即可练，不要求先学完一组。是否改口径还待确认。
  const shortNotice = '这些短句是原创示例，不是教材原文。听写用系统朗读，答案写在屏幕上。这不是词表里的纸笔听写，也不是金句闯关。';
  const shortUnlockNote = '入口暂定与课文听读相同：打开单元就能练，不要求先学完一组。是否改成学完一组后才开放、按单元还是按组出题，都还待确认。这里按单元出题。';

  app.get('/api/units/:unitId/short-sentences', async (req) => {
    auth(req);
    const unit = requireUnit(intParam((req.params as { unitId: string }).unitId, 'unitId'));
    const rows = db.prepare(
      'SELECT key, seq, text, translation, note FROM short_sentence WHERE unit_id = ? AND archived = 0 ORDER BY seq, id',
    ).all(unit.id) as { key: string; seq: number; text: string; translation: string; note: string | null }[];
    return {
      unit: { id: unit.id, seq: unit.seq, title: unit.title },
      notice: shortNotice,
      unlockNote: shortUnlockNote,
      sentences: rows.map((line) => ({
        key: line.key, seq: line.seq, text: line.text, plain: shortSentencePlain(line.text),
        translation: line.translation, note: line.note,
      })),
    };
  });

  app.post('/api/units/:unitId/short-sentences/:key', async (req) => {
    auth(req);
    const params = req.params as { unitId: string; key: string };
    const unit = requireUnit(intParam(params.unitId, 'unitId'));
    const body = (req.body ?? {}) as Record<string, unknown>;
    const mode = body.mode;
    if (!SHORT_SENTENCE_MODES.includes(mode as ShortSentenceMode)) throw new HttpError(400, '练习方式不正确');
    const line = db.prepare(
      'SELECT text FROM short_sentence WHERE key = ? AND unit_id = ? AND archived = 0',
    ).get(params.key, unit.id) as { text: string } | undefined;
    if (!line) throw new HttpError(404, '短句不存在');
    let answerText: string | null = null;
    if (body.text != null) {
      if (typeof body.text !== 'string') throw new HttpError(400, '答案须为文本');
      answerText = body.text;
    }
    let blanks: string[] | null = null;
    if (body.blanks != null) {
      if (!Array.isArray(body.blanks) || body.blanks.some((x) => typeof x !== 'string')) throw new HttpError(400, '填空须为字符串数组');
      blanks = body.blanks;
    }
    const checked = checkShortSentence({
      mode: mode as ShortSentenceMode, text: line.text, answerText, blanks,
    });
    return {
      correct: checked.correct,
      expected: checked.expected,
      expectedBlanks: checked.expectedBlanks,
      mode,
    };
  });

  app.get('/api/units/:unitId/groups', async (req) => {
    const user = auth(req);
    const unit = requireUnit(intParam((req.params as { unitId: string }).unitId, 'unitId'));
    const words = unitWords(unit.id);
    const sizes = groupSizes(words.length, cfg.groupSize, cfg.groupMode);
    const done = completedGroups(user.id, unit.id);
    const sessions = new Map(
      (db.prepare('SELECT group_index, step, step_count FROM group_session WHERE user_id = ? AND unit_id = ?')
        .all(user.id, unit.id) as { group_index: number; step: number; step_count: number }[])
        .map((r) => [r.group_index, Math.round((r.step / r.step_count) * 100)]),
    );
    const matched = new Set(
      (db.prepare(`SELECT group_index FROM module_progress WHERE user_id = ? AND unit_id = ? AND module = 'match'`)
        .all(user.id, unit.id) as { group_index: number }[]).map((r) => r.group_index),
    );
    return {
      unit: { id: unit.id, seq: unit.seq, title: unit.title },
      groups: sizes.map((size, index) => {
        const [s, e] = groupRange(sizes, index);
        return { index, size, completed: done.has(index), unlocked: isUnlocked(done, index),
          matchCompleted: matched.has(index),
          percent: sessions.get(index) ?? null,
          preview: words.slice(s, e).map((w) => w.headword) };
      }),
    };
  });

  // 词表：已解锁的组给完整词卡（含看义选英的干扰项），未解锁的组只给单词，避免提前看到释义
  app.get('/api/units/:unitId/words', async (req) => {
    const user = auth(req);
    const unit = requireUnit(intParam((req.params as { unitId: string }).unitId, 'unitId'));
    const words = unitWords(unit.id);
    const sizes = groupSizes(words.length, cfg.groupSize, cfg.groupMode);
    const done = completedGroups(user.id, unit.id);
    const t = today();
    const learned = new Map(
      (db.prepare('SELECT word_id, learned_at, due_date FROM user_word WHERE user_id = ?').all(user.id) as {
        word_id: number; learned_at: string | null; due_date: string | null;
      }[]).map((r) => [r.word_id, r]),
    );
    const groupAt = (offset: number) => {
      let cursor = 0;
      for (let g = 0; g < sizes.length; g++) {
        if (offset < cursor + sizes[g]) return g;
        cursor += sizes[g];
      }
      return Math.max(0, sizes.length - 1);
    };
    // 干扰项优先取本组；本组不足 4 个时只用已解锁的词，不把还锁着的组泄出去
    const unlockedRows = words.filter((_, i) => isUnlocked(done, groupAt(i)));
    return {
      unit: { id: unit.id, seq: unit.seq, title: unit.title },
      words: words.map((w, i) => {
        const groupIndex = groupAt(i);
        const unlocked = isUnlocked(done, groupIndex);
        const row = learned.get(w.id);
        const isLearned = Boolean(row?.learned_at);
        const learnedToday = isLearned && localDate(new Date(row!.learned_at!), cfg.timeZone) === t;
        const due = Boolean(row?.due_date && row.due_date <= t);
        if (!unlocked) {
          return { id: w.id, headword: w.headword, groupIndex, unlocked: false,
            learned: false, learnedToday: false, due: false };
        }
        const [s, e] = groupRange(sizes, groupIndex);
        const group = words.slice(s, e);
        return {
          ...wordDto(w, group.length >= 4 ? group : unlockedRows),
          groupIndex, unlocked: true, learned: isLearned, learnedToday, due,
        };
      }),
    };
  });

  app.get('/api/units/:unitId/groups/:index', async (req) => {
    const user = auth(req);
    const p = req.params as { unitId: string; index: string };
    const unit = requireUnit(intParam(p.unitId, 'unitId'));
    const index = intParam(p.index, 'index');
    const words = unitWords(unit.id);
    const sizes = groupSizes(words.length, cfg.groupSize, cfg.groupMode);
    if (index >= sizes.length) throw new HttpError(404, '分组不存在');
    if (!isUnlocked(completedGroups(user.id, unit.id), index)) throw new HttpError(403, '请先完成上一组');
    const [s, e] = groupRange(sizes, index);
    const group = words.slice(s, e);
    const pool = group.length >= 4 ? group : unlockedWords(user.id, unit.id);
    const ids = group.map((w) => w.id);
    const session = db.prepare(
      'SELECT step, step_count, correct, answered FROM group_session WHERE user_id = ? AND unit_id = ? AND group_index = ?',
    ).get(user.id, unit.id, index) as { step: number; step_count: number; correct: number; answered: number } | undefined;
    return {
      unit: { id: unit.id, seq: unit.seq, title: unit.title },
      index, total: sizes.length,
      words: group.map((w) => wordDto(w, pool)),
      sentences: sentencesFor(ids),
      questions: questionsFor(ids),
      resume: session
        ? { step: session.step, stepCount: session.step_count, correct: session.correct, answered: session.answered }
        : null,
    };
  });

  // 保存学到一半的进度（每完成一步调用一次）
  app.put('/api/units/:unitId/groups/:index/progress', async (req) => {
    const user = auth(req);
    const p = req.params as { unitId: string; index: string };
    const unit = requireUnit(intParam(p.unitId, 'unitId'));
    const index = intParam(p.index, 'index');
    const b = (req.body ?? {}) as Record<string, unknown>;
    const step = intParam(b.step, 'step');
    const stepCount = intParam(b.stepCount, 'stepCount');
    const correct = intParam(b.correct, 'correct');
    const answered = intParam(b.answered, 'answered');
    if (stepCount === 0 || step >= stepCount || correct > answered) throw new HttpError(400, '进度数据无效');
    const sizes = groupSizes(unitWords(unit.id).length, cfg.groupSize, cfg.groupMode);
    if (index >= sizes.length) throw new HttpError(404, '分组不存在');
    if (!isUnlocked(completedGroups(user.id, unit.id), index)) throw new HttpError(403, '请先完成上一组');
    db.prepare(
      `INSERT INTO group_session (user_id, unit_id, group_index, step, step_count, correct, answered, updated_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?)
       ON CONFLICT(user_id, unit_id, group_index) DO UPDATE SET step = excluded.step, step_count = excluded.step_count,
         correct = excluded.correct, answered = excluded.answered, updated_at = excluded.updated_at`,
    ).run(user.id, unit.id, index, step, stepCount, correct, answered, now().toISOString());
    return { ok: true };
  });

  // 放弃进度，从头学
  app.delete('/api/units/:unitId/groups/:index/progress', async (req, reply) => {
    const user = auth(req);
    const p = req.params as { unitId: string; index: string };
    db.prepare('DELETE FROM group_session WHERE user_id = ? AND unit_id = ? AND group_index = ?')
      .run(user.id, intParam(p.unitId, 'unitId'), intParam(p.index, 'index'));
    reply.status(204).send();
  });

  // 试用埋点：学习流程每完成一步上报一次
  const EVENT_KINDS = new Set(Object.keys(KIND_LABEL));
  app.post('/api/events', async (req) => {
    const user = auth(req);
    const b = (req.body ?? {}) as Record<string, unknown>;
    const unitId = intParam(b.unitId, 'unitId');
    const groupIndex = intParam(b.groupIndex, 'groupIndex');
    const step = intParam(b.step, 'step');
    const durationMs = intParam(b.durationMs, 'durationMs');
    const kind = String(b.kind ?? '');
    if (!EVENT_KINDS.has(kind)) throw new HttpError(400, 'kind 无效');
    if (b.correct != null && typeof b.correct !== 'boolean') throw new HttpError(400, 'correct 须为布尔值');
    const wordId = b.wordId == null ? null : intParam(b.wordId, 'wordId');
    requireUnit(unitId);
    if (wordId != null && !db.prepare('SELECT 1 FROM word WHERE id = ? AND archived = 0').get(wordId)) throw new HttpError(400, '单词不存在');
    db.prepare(
      `INSERT INTO study_event (user_id, unit_id, group_index, step, kind, word_id, correct, duration_ms, created_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
    ).run(user.id, unitId, groupIndex, step, kind, wordId, b.correct == null ? null : b.correct ? 1 : 0,
      Math.min(durationMs, 24 * 3600 * 1000), now().toISOString());
    return { ok: true };
  });

  // 逐词练习中答错一次，计入该词的错误次数（用于后续复习加密）
  app.post('/api/words/:wordId/mistake', async (req) => {
    const user = auth(req);
    const wordId = intParam((req.params as { wordId: string }).wordId, 'wordId');
    if (!db.prepare('SELECT 1 FROM word WHERE id = ? AND archived = 0').get(wordId)) throw new HttpError(404, '单词不存在');
    db.prepare(
      `INSERT INTO user_word (user_id, word_id, wrong_count) VALUES (?, ?, 1)
       ON CONFLICT(user_id, word_id) DO UPDATE SET wrong_count = wrong_count + 1`,
    ).run(user.id, wordId);
    return { ok: true };
  });

  app.post('/api/questions/:questionId/answer', async (req) => {
    const user = auth(req);
    const qid = intParam((req.params as { questionId: string }).questionId, 'questionId');
    const input = String((req.body as { answer?: unknown })?.answer ?? '');
    const q = db.prepare(
      `SELECT q.id, q.type, q.answer, q.analysis, w.id AS word_id, w.unit_id
       FROM question q JOIN word w ON w.id = q.word_id
       WHERE q.id = ? AND q.archived = 0 AND w.archived = 0`,
    ).get(qid) as { id: number; type: string; answer: string; analysis: string | null; word_id: number; unit_id: number } | undefined;
    if (!q) throw new HttpError(404, '题目不存在');
    const words = unitWords(q.unit_id);
    const sizes = groupSizes(words.length, cfg.groupSize, cfg.groupMode);
    const at = words.findIndex((w) => w.id === q.word_id);
    if (at < 0 || !isUnlocked(completedGroups(user.id, q.unit_id), groupIndexAt(sizes, at))) {
      throw new HttpError(403, '请先完成上一组');
    }
    const correct = q.type === 'spelling' ? answerMatches(input, q.answer) : input === q.answer;
    const ts = now().toISOString();
    if (correct) {
      db.prepare('UPDATE wrong_question SET resolved = 1 WHERE user_id = ? AND question_id = ?').run(user.id, qid);
    } else {
      db.prepare(
        `INSERT INTO wrong_question (user_id, question_id, last_wrong_at) VALUES (?, ?, ?)
         ON CONFLICT(user_id, question_id) DO UPDATE SET wrong_count = wrong_count + 1,
           last_wrong_at = excluded.last_wrong_at, resolved = 0`,
      ).run(user.id, qid, ts);
    }
    return { correct, answer: q.answer, analysis: q.analysis };
  });

  app.post('/api/units/:unitId/groups/:index/complete', async (req) => {
    const user = auth(req);
    const p = req.params as { unitId: string; index: string };
    const unit = requireUnit(intParam(p.unitId, 'unitId'));
    const index = intParam(p.index, 'index');
    const words = unitWords(unit.id);
    const sizes = groupSizes(words.length, cfg.groupSize, cfg.groupMode);
    if (index >= sizes.length) throw new HttpError(404, '分组不存在');
    if (!isUnlocked(completedGroups(user.id, unit.id), index)) throw new HttpError(403, '请先完成上一组');
    const started = db.prepare(
      `SELECT 1 FROM study_event WHERE user_id = ? AND unit_id = ? AND group_index = ?
       UNION SELECT 1 FROM group_session WHERE user_id = ? AND unit_id = ? AND group_index = ? LIMIT 1`,
    ).get(user.id, unit.id, index, user.id, unit.id, index);
    if (!started) throw new HttpError(403, '请先学习这一组');
    const [s, e] = groupRange(sizes, index);
    const t = today();
    const ts = now().toISOString();
    const first = firstReview(t, cfg.reviewIntervals);
    tx(db, () => {
      db.prepare('INSERT OR IGNORE INTO group_progress (user_id, unit_id, group_index, completed_at) VALUES (?, ?, ?, ?)')
        .run(user.id, unit.id, index, ts);
      // 已学过的词不重置复习进度
      const up = db.prepare(
        `INSERT INTO user_word (user_id, word_id, learned_at, stage, due_date) VALUES (?, ?, ?, ?, ?)
         ON CONFLICT(user_id, word_id) DO UPDATE SET learned_at = excluded.learned_at, stage = excluded.stage,
           due_date = excluded.due_date WHERE user_word.learned_at IS NULL`,
      );
      for (const w of words.slice(s, e)) up.run(user.id, w.id, ts, first.stage, first.dueDate);
      db.prepare('INSERT OR IGNORE INTO checkin (user_id, date) VALUES (?, ?)').run(user.id, t);
      db.prepare('DELETE FROM group_session WHERE user_id = ? AND unit_id = ? AND group_index = ?').run(user.id, unit.id, index);
    });
    const dates = (db.prepare('SELECT date FROM checkin WHERE user_id = ?').all(user.id) as { date: string }[])
      .map((r) => r.date);
    return { streak: streak(dates, t), nextIndex: index + 1 < sizes.length ? index + 1 : null };
  });

  // 专项练习或消消乐结束时记一次。消消乐必须是已学完的组，并且消除本组全部词才记入模块进度
  app.post('/api/units/:unitId/practice', async (req) => {
    const user = auth(req);
    const unit = requireUnit(intParam((req.params as { unitId: string }).unitId, 'unitId'));
    const b = (req.body ?? {}) as Record<string, unknown>;
    const mode = String(b.mode ?? '');
    if (!Object.hasOwn(PRACTICE_LABEL, mode)) throw new HttpError(400, 'mode 无效');
    const correct = intParam(b.correct, 'correct');
    const total = intParam(b.total, 'total');
    const wrong = b.wrong == null ? total - correct : intParam(b.wrong, 'wrong');
    const durationMs = Math.min(intParam(b.durationMs, 'durationMs'), 24 * 3600 * 1000);
    if (total < 1 || correct > total) throw new HttpError(400, '练习数据无效');
    const groupIndex = b.groupIndex == null ? null : intParam(b.groupIndex, 'groupIndex');
    const words = unitWords(unit.id);
    const sizes = groupSizes(words.length, cfg.groupSize, cfg.groupMode);
    const done = completedGroups(user.id, unit.id);
    if (groupIndex != null && groupIndex >= sizes.length) throw new HttpError(404, '分组不存在');
    const cleared = b.cleared === true;
    if (mode === 'match') {
      if (groupIndex == null) throw new HttpError(400, '消消乐须指定分组');
      if (!done.has(groupIndex)) throw new HttpError(403, '请先学完这一组');
      if (cleared && (total !== sizes[groupIndex] || correct !== total)) {
        throw new HttpError(400, '须消除本组全部单词');
      }
      if (total > sizes[groupIndex]) throw new HttpError(400, '练习数据无效');
    } else if (groupIndex == null) {
      const unlocked = sizes.reduce((n, size, i) => n + (isUnlocked(done, i) ? size : 0), 0);
      if (total > unlocked) throw new HttpError(400, '练习数据无效');
    } else if (!isUnlocked(done, groupIndex) || total > sizes[groupIndex]) {
      if (!isUnlocked(done, groupIndex)) throw new HttpError(403, '请先完成上一组');
      throw new HttpError(400, '练习数据无效');
    }
    const ts = now().toISOString();
    tx(db, () => {
      db.prepare(
        `INSERT INTO practice_session (user_id, unit_id, group_index, mode, correct, total, wrong, duration_ms, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
      ).run(user.id, unit.id, groupIndex, mode, correct, total, wrong, durationMs, ts);
      if (mode === 'match' && cleared && groupIndex != null) {
        db.prepare(
          `INSERT OR IGNORE INTO module_progress (user_id, unit_id, group_index, module, completed_at, degraded)
           VALUES (?, ?, ?, 'match', ?, 0)`,
        ).run(user.id, unit.id, groupIndex, ts);
      }
    });
    const recorded = db.prepare(
      `SELECT 1 FROM module_progress WHERE user_id = ? AND unit_id = ? AND group_index = ? AND module = 'match'`,
    ).get(user.id, unit.id, groupIndex ?? -1);
    return { ok: true, matchCompleted: Boolean(recorded) };
  });

  app.get('/api/review/today', async (req) => {
    const user = auth(req);
    const rows = db.prepare(
      `SELECT w.* FROM user_word uw JOIN word w ON w.id = uw.word_id
       WHERE uw.user_id = ? AND w.archived = 0 AND uw.due_date IS NOT NULL AND uw.due_date <= ?
       ORDER BY uw.wrong_count DESC, uw.due_date`,
    ).all(user.id, today()) as unknown as WordRow[];
    const pools = new Map<number, WordRow[]>();
    const poolFor = (unitId: number) => {
      if (!pools.has(unitId)) pools.set(unitId, unlockedWords(user.id, unitId));
      return pools.get(unitId)!;
    };
    return { words: rows.map((w) => wordDto(w, poolFor(w.unit_id))) };
  });

  app.post('/api/review/:wordId', async (req) => {
    const user = auth(req);
    const wordId = intParam((req.params as { wordId: string }).wordId, 'wordId');
    const correct = (req.body as { correct?: unknown })?.correct;
    if (typeof correct !== 'boolean') throw new HttpError(400, 'correct 须为布尔值');
    const row = db.prepare(
      `SELECT uw.stage, uw.learned_at FROM user_word uw JOIN word w ON w.id = uw.word_id
       WHERE uw.user_id = ? AND uw.word_id = ? AND w.archived = 0`,
    ).get(user.id, wordId) as { stage: number; learned_at: string | null } | undefined;
    if (!row?.learned_at) throw new HttpError(404, '该词尚未学习');
    const next = nextReview(row.stage, correct, today(), cfg.reviewIntervals);
    db.prepare(
      `UPDATE user_word SET stage = ?, due_date = ?, wrong_count = wrong_count + ? WHERE user_id = ? AND word_id = ?`,
    ).run(next.stage, next.dueDate, correct ? 0 : 1, user.id, wordId);
    return next;
  });

  app.get('/api/wrong-questions', async (req) => {
    const user = auth(req);
    const rows = db.prepare(
      `SELECT q.id, q.word_id, q.type, q.stem, q.options, w.headword, wq.wrong_count, wq.last_wrong_at
       FROM wrong_question wq JOIN question q ON q.id = wq.question_id JOIN word w ON w.id = q.word_id
       WHERE wq.user_id = ? AND wq.resolved = 0 AND q.archived = 0 AND w.archived = 0
       ORDER BY wq.last_wrong_at DESC`,
    ).all(user.id) as { id: number; word_id: number; type: string; stem: string; options: string | null;
      headword: string; wrong_count: number; last_wrong_at: string }[];
    return {
      questions: rows.map((r) => ({ id: r.id, wordId: r.word_id, type: r.type, stem: r.stem,
        options: r.options ? (JSON.parse(r.options) as string[]) : null, headword: r.headword,
        wrongCount: r.wrong_count, lastWrongAt: r.last_wrong_at })),
    };
  });

  // ---------- 托管 Flutter Web 构建产物（同一地址提供页面与接口） ----------
  registerAdmin(app, db, cfg);
  const webDir = resolve(cfg.webDir);
  if (existsSync(webDir)) {
    app.register(fastifyStatic, { root: webDir, wildcard: false });
    app.setNotFoundHandler((req, reply) => {
      if (req.url.startsWith('/api/')) return reply.status(404).send({ error: '接口不存在' });
      return reply.sendFile('index.html');
    });
  }

  return app;
}
