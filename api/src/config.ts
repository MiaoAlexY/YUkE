// 运行配置。尚待产品确认的口径（分组规则、复习间隔）都做成可配，默认值见 PRD v0.5。

export type GroupMode = 'chunk' | 'even';

export interface PlanTier {
  id: 'easy' | 'standard' | 'advanced';
  label: string;
  words: number;
  lines: number;
}

/**
 * 学习计划一档。环境变量格式「词数,句数」，例如 14,4。
 * 缺省时标准档按默认一组 14 词；轻松约半组，进阶约两组。句数同样暂定，待 PRD 确认。
 */
export function parsePlanTier(id: PlanTier['id'], label: string, raw: string | undefined, words: number, lines: number): PlanTier {
  if (!raw) return { id, label, words, lines };
  const [w, l] = raw.split(',').map((s) => Number(s.trim()));
  if (!Number.isInteger(w) || !Number.isInteger(l) || w < 1 || l < 1) {
    throw new Error(`学习计划「${label}」配置无效：${raw}（格式：词数,句数）`);
  }
  return { id, label, words: w, lines: l };
}

function intList(raw: string | undefined, fallback: number[]): number[] {
  if (!raw) return fallback;
  const list = raw.split(',').map((s) => Number(s.trim()));
  if (list.length === 0 || list.some((n) => !Number.isInteger(n) || n <= 0)) {
    throw new Error(`复习间隔配置无效：${raw}`);
  }
  return list;
}

export const config = {
  port: Number(process.env.PORT ?? 3000),
  host: process.env.HOST ?? '0.0.0.0',
  dbPath: process.env.DB_PATH ?? 'data/keyu.db',
  /** Flutter Web 构建产物目录，存在时由本服务一并托管 */
  webDir: process.env.WEB_DIR ?? '../app/build/web',
  /** 每组词数，PRD 默认 14 */
  groupSize: Number(process.env.GROUP_SIZE ?? 14),
  /**
   * chunk：前几组满 14，最后一组放余数（53 = 14+14+14+11）
   * even：组数不变，各组尽量平均（53 = 14+13+13+13）
   * 待 PRD 第 9 条确认
   */
  groupMode: (process.env.GROUP_MODE ?? 'chunk') as GroupMode,
  /** 艾宾浩斯复习间隔（天），待 PRD 确认 */
  reviewIntervals: intList(process.env.REVIEW_INTERVALS, [1, 2, 4, 7, 15]),
  /**
   * 难度档的每日词数和跟读句数。数字暂定，可用 PLAN_EASY / PLAN_STANDARD / PLAN_ADVANCED 覆盖。
   * 标准档对齐 GROUP_SIZE 默认 14，不是最终产品决定。
   */
  planTiers: [
    parsePlanTier('easy', '轻松', process.env.PLAN_EASY, 7, 2),
    parsePlanTier('standard', '标准', process.env.PLAN_STANDARD, 14, 4),
    parsePlanTier('advanced', '进阶', process.env.PLAN_ADVANCED, 28, 8),
  ],
  timeZone: 'Asia/Shanghai',
  /** 管理页密码（/admin）。未设置时管理功能关闭 */
  adminPassword: process.env.ADMIN_PASSWORD ?? '',
};
