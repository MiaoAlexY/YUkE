// 运行配置。尚待产品确认的口径（分组规则、复习间隔）都做成可配，默认值见 PRD v0.5。

export type GroupMode = 'chunk' | 'even';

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
  timeZone: 'Asia/Shanghai',
  /** 管理页密码（/admin）。未设置时管理功能关闭 */
  adminPassword: process.env.ADMIN_PASSWORD ?? '',
};
