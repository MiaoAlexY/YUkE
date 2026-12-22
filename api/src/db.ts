// SQLite 存储（MVP）。表结构按技术方案的内容模型设计，后续迁 MySQL 时业务不变。

import { DatabaseSync } from 'node:sqlite';
import { mkdirSync } from 'node:fs';
import { dirname } from 'node:path';

const SCHEMA = `
PRAGMA foreign_keys = ON;
PRAGMA journal_mode = WAL;

-- 内容：教材 → 单元 → 词条 → 课外原句 / 真题
CREATE TABLE IF NOT EXISTS textbook (
  id INTEGER PRIMARY KEY,
  code TEXT NOT NULL UNIQUE,            -- 例：pep-g9a（新人教版九年级上册）
  name TEXT NOT NULL,
  content_version INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS unit (
  id INTEGER PRIMARY KEY,
  textbook_id INTEGER NOT NULL REFERENCES textbook(id),
  seq INTEGER NOT NULL,
  title TEXT NOT NULL,
  UNIQUE (textbook_id, seq)
);

CREATE TABLE IF NOT EXISTS word (
  id INTEGER PRIMARY KEY,
  key TEXT NOT NULL UNIQUE,             -- 稳定 ID，重新导入不丢学生进度
  unit_id INTEGER NOT NULL REFERENCES unit(id),
  seq INTEGER NOT NULL,
  headword TEXT NOT NULL,
  phonetic TEXT,
  pos TEXT,
  meaning TEXT NOT NULL,
  syllables TEXT,                       -- 教研录入，例：com-pu-ter
  example_en TEXT,
  example_cn TEXT,
  image_url TEXT,
  syllable_audio TEXT,                   -- JSON 数组，与音节一一对应；空字符串表示该段用系统 TTS
  archived INTEGER NOT NULL DEFAULT 0    -- 0 在用，1 下架。重新导入不物理删除
);
CREATE INDEX IF NOT EXISTS idx_word_unit ON word(unit_id, seq);

CREATE TABLE IF NOT EXISTS sentence (
  id INTEGER PRIMARY KEY,
  key TEXT NOT NULL UNIQUE,
  word_id INTEGER NOT NULL REFERENCES word(id),
  text TEXT NOT NULL,                   -- 含 [[实际词形]] 挖空标记
  translation TEXT,
  explanation TEXT,                     -- AI 讲解，离线预生成
  explanation_status TEXT NOT NULL DEFAULT 'none'
    CHECK (explanation_status IN ('none', 'draft', 'approved')),
  archived INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS question (
  id INTEGER PRIMARY KEY,
  key TEXT NOT NULL UNIQUE,
  word_id INTEGER NOT NULL REFERENCES word(id),
  type TEXT NOT NULL CHECK (type IN ('choice', 'spelling')),
  stem TEXT NOT NULL,
  options TEXT,                         -- JSON 数组，选择题用
  answer TEXT NOT NULL,
  analysis TEXT,
  archived INTEGER NOT NULL DEFAULT 0
);

-- 用户与学习进度。MVP 只采集昵称，坚持最小必要。
CREATE TABLE IF NOT EXISTS app_user (
  id INTEGER PRIMARY KEY,
  nickname TEXT NOT NULL,
  token TEXT NOT NULL UNIQUE,
  accent TEXT NOT NULL DEFAULT 'us' CHECK (accent IN ('us', 'uk')),
  -- 学习计划难度档。各档词数和句数仍待产品确认，这里只记学生选了哪一档
  plan_tier TEXT NOT NULL DEFAULT 'standard' CHECK (plan_tier IN ('easy', 'standard', 'advanced')),
  created_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS user_word (
  user_id INTEGER NOT NULL REFERENCES app_user(id) ON DELETE CASCADE,
  word_id INTEGER NOT NULL REFERENCES word(id),
  learned_at TEXT,
  stage INTEGER NOT NULL DEFAULT 0,
  due_date TEXT,                        -- NULL 且 learned_at 非空 = 已掌握
  wrong_count INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (user_id, word_id)
);
CREATE INDEX IF NOT EXISTS idx_user_word_due ON user_word(user_id, due_date);

CREATE TABLE IF NOT EXISTS group_progress (
  user_id INTEGER NOT NULL REFERENCES app_user(id) ON DELETE CASCADE,
  unit_id INTEGER NOT NULL REFERENCES unit(id),
  group_index INTEGER NOT NULL,
  completed_at TEXT NOT NULL,
  PRIMARY KEY (user_id, unit_id, group_index)
);

-- 学到一半的分组：记录走到第几步，下次从这里继续；完成该组后删除
CREATE TABLE IF NOT EXISTS group_session (
  user_id INTEGER NOT NULL REFERENCES app_user(id) ON DELETE CASCADE,
  unit_id INTEGER NOT NULL REFERENCES unit(id),
  group_index INTEGER NOT NULL,
  step INTEGER NOT NULL,
  step_count INTEGER NOT NULL,          -- 保存时的总步数；内容变动导致步数不同则作废
  correct INTEGER NOT NULL DEFAULT 0,
  answered INTEGER NOT NULL DEFAULT 0,
  updated_at TEXT NOT NULL,
  PRIMARY KEY (user_id, unit_id, group_index)
);

-- 试用埋点：学习流程中每完成一步记一条，用于分析用时与正确率。注销账号时一并删除
CREATE TABLE IF NOT EXISTS study_event (
  id INTEGER PRIMARY KEY,
  user_id INTEGER NOT NULL REFERENCES app_user(id) ON DELETE CASCADE,
  unit_id INTEGER NOT NULL REFERENCES unit(id),
  group_index INTEGER NOT NULL,
  step INTEGER NOT NULL,
  kind TEXT NOT NULL,                   -- learn / choose / split / spell / write / sentence / question
  word_id INTEGER REFERENCES word(id),
  correct INTEGER,                      -- 1 对，0 错，NULL 不计对错（如「学」）
  duration_ms INTEGER NOT NULL,
  created_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_event_user ON study_event(user_id, unit_id, group_index);

CREATE TABLE IF NOT EXISTS wrong_question (
  user_id INTEGER NOT NULL REFERENCES app_user(id) ON DELETE CASCADE,
  question_id INTEGER NOT NULL REFERENCES question(id),
  wrong_count INTEGER NOT NULL DEFAULT 1,
  last_wrong_at TEXT NOT NULL,
  resolved INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (user_id, question_id)
);

-- 课文听读。未获教材授权前只导入原创示例，不放课文原文
CREATE TABLE IF NOT EXISTS passage (
  id INTEGER PRIMARY KEY,
  key TEXT NOT NULL UNIQUE,
  unit_id INTEGER NOT NULL REFERENCES unit(id),
  seq INTEGER NOT NULL,
  title TEXT NOT NULL,
  note TEXT,
  archived INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS passage_line (
  id INTEGER PRIMARY KEY,
  passage_id INTEGER NOT NULL REFERENCES passage(id) ON DELETE CASCADE,
  seq INTEGER NOT NULL,
  en TEXT NOT NULL,
  cn TEXT NOT NULL
);

-- 课文里本组词的实际词形。由教研标注，不按原形自动扫描
CREATE TABLE IF NOT EXISTS passage_mark (
  id INTEGER PRIMARY KEY,
  passage_id INTEGER NOT NULL REFERENCES passage(id) ON DELETE CASCADE,
  line_seq INTEGER NOT NULL,
  word_id INTEGER NOT NULL REFERENCES word(id),
  form TEXT NOT NULL,
  start_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_passage_mark ON passage_mark(passage_id, line_seq);

-- 课本短句练习。未获教材授权前只导入原创示例。text 用 [[ ]] 标出挖空，供听写、中译英、挖空共用
CREATE TABLE IF NOT EXISTS short_sentence (
  id INTEGER PRIMARY KEY,
  key TEXT NOT NULL UNIQUE,
  unit_id INTEGER NOT NULL REFERENCES unit(id),
  seq INTEGER NOT NULL,
  text TEXT NOT NULL,
  translation TEXT NOT NULL,
  note TEXT,
  archived INTEGER NOT NULL DEFAULT 0
);

-- 金句闯关。未获教材授权前只导入原创示例。text 用 [[实际词形]] 标出挖空
CREATE TABLE IF NOT EXISTS quote (
  id INTEGER PRIMARY KEY,
  key TEXT NOT NULL UNIQUE,
  unit_id INTEGER NOT NULL REFERENCES unit(id),
  seq INTEGER NOT NULL,
  text TEXT NOT NULL,
  translation TEXT NOT NULL,
  note TEXT,
  words TEXT,                           -- JSON 数组：与挖空对应的词条编号
  archived INTEGER NOT NULL DEFAULT 0
);

-- 闯过的一关。只记结果，不存录音。provisional 在厂商确定前恒为 1。degraded 为 1 表示降级完成（暂定）
CREATE TABLE IF NOT EXISTS quote_attempt (
  id INTEGER PRIMARY KEY,
  user_id INTEGER NOT NULL REFERENCES app_user(id) ON DELETE CASCADE,
  quote_id INTEGER NOT NULL REFERENCES quote(id),
  stage TEXT NOT NULL,                  -- shadow / cloze / recite
  outcome TEXT NOT NULL,
  local_score INTEGER,
  degraded INTEGER NOT NULL DEFAULT 0,
  provisional INTEGER NOT NULL DEFAULT 1,
  created_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_quote_attempt_user ON quote_attempt(user_id, quote_id);

-- 当天跟读过的句子。同一句同一天只记一次，供学习计划对照句数目标
CREATE TABLE IF NOT EXISTS follow_log (
  user_id INTEGER NOT NULL REFERENCES app_user(id) ON DELETE CASCADE,
  line_key TEXT NOT NULL,
  date TEXT NOT NULL,
  unit_id INTEGER NOT NULL,
  created_at TEXT NOT NULL,
  PRIMARY KEY (user_id, line_key, date)
);

CREATE TABLE IF NOT EXISTS checkin (
  user_id INTEGER NOT NULL REFERENCES app_user(id) ON DELETE CASCADE,
  date TEXT NOT NULL,
  PRIMARY KEY (user_id, date)
);

-- 专项练习与消消乐的一次结果。注销账号时一并删除
CREATE TABLE IF NOT EXISTS practice_session (
  id INTEGER PRIMARY KEY,
  user_id INTEGER NOT NULL REFERENCES app_user(id) ON DELETE CASCADE,
  unit_id INTEGER NOT NULL REFERENCES unit(id),
  group_index INTEGER,                  -- NULL 表示本次练的是已解锁的全部词
  mode TEXT NOT NULL,                   -- en2cn / cn2en / link / dictation / spell / match
  correct INTEGER NOT NULL,
  total INTEGER NOT NULL,
  wrong INTEGER NOT NULL DEFAULT 0,     -- 点错或「不会」的次数，可以大于 total（连连看、消消乐）
  duration_ms INTEGER NOT NULL,
  created_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_practice_user ON practice_session(user_id, unit_id);

-- 模块解锁记录。match = 本组消消乐已打完一局。degraded 预留给课文背诵的降级完成，本路径写 0
CREATE TABLE IF NOT EXISTS module_progress (
  user_id INTEGER NOT NULL REFERENCES app_user(id) ON DELETE CASCADE,
  unit_id INTEGER NOT NULL REFERENCES unit(id),
  group_index INTEGER NOT NULL,
  module TEXT NOT NULL,
  completed_at TEXT NOT NULL,
  degraded INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (user_id, unit_id, group_index, module)
);
`;

export type DB = DatabaseSync;

const ARCHIVED_TABLES = ['word', 'sentence', 'question', 'passage', 'quote', 'short_sentence'] as const;

/** 旧库补 archived。已有行默认 0（仍在用）。表不存在时跳过，方便单测造一张旧表。 */
export function ensureArchivedColumns(db: DB) {
  for (const table of ARCHIVED_TABLES) {
    const exists = db.prepare("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?").get(table);
    if (!exists) continue;
    const cols = db.prepare(`PRAGMA table_info(${table})`).all() as { name: string }[];
    if (!cols.some((c) => c.name === 'archived')) {
      db.exec(`ALTER TABLE ${table} ADD COLUMN archived INTEGER NOT NULL DEFAULT 0`);
    }
  }
}

function migrate(db: DB) {
  const cols = db.prepare('PRAGMA table_info(app_user)').all() as { name: string }[];
  if (cols.length && !cols.some((c) => c.name === 'plan_tier')) {
    db.exec("ALTER TABLE app_user ADD COLUMN plan_tier TEXT NOT NULL DEFAULT 'standard'");
  }
  ensureArchivedColumns(db);
  const wordCols = db.prepare('PRAGMA table_info(word)').all() as { name: string }[];
  if (wordCols.length && !wordCols.some((c) => c.name === 'syllable_audio')) {
    db.exec('ALTER TABLE word ADD COLUMN syllable_audio TEXT');
  }
}

export function openDb(path: string): DB {
  if (path !== ':memory:') mkdirSync(dirname(path), { recursive: true });
  const db = new DatabaseSync(path);
  db.exec(SCHEMA);
  migrate(db);
  return db;
}

/** 在事务中执行，出错回滚 */
export function tx<T>(db: DB, fn: () => T): T {
  db.exec('BEGIN');
  try {
    const result = fn();
    db.exec('COMMIT');
    return result;
  } catch (e) {
    db.exec('ROLLBACK');
    throw e;
  }
}
