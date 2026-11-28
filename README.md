# 课屿 MVP

初中英语单词学习 App 的 MVP 试用版。已接通的范围：分组学习（音节、图文点读、英音 / 美音）、逐词练习（读、选、拆、拼、写，含跟读回放、本地估算分和助拼键盘）、课外原句与预生成 AI 讲解、真题与错题本、打卡、艾宾浩斯复习、账号注销。词表支持无遮盖 / 遮中文 / 遮英文，并可进入专项练习（看英选义、看义选英、连连看、纸笔听写、拼写）。学完一组后解锁消消乐，只用本组词，每局最多 6 对。课文听读使用内容文件里的句子（示例为原创，不是教材原文），可中英对照、遮盖和逐句跟读。首页有轻松 / 标准 / 进阶三档，每日词数和跟读句数可配、暂定。

需求与选型见 [docs/](docs/)。MVP 相对技术方案的简化：后端用 Node + SQLite 单进程，不上 MySQL、Redis、云服务；发音用系统 TTS；网页版（PWA）先行。

| 目录 | 内容 |
| --- | --- |
| `api/` | 后端：Node 24 + Fastify + SQLite（`node:sqlite`），同时托管网页版 |
| `app/` | 学生端：Flutter 3.50（网页 / Android / iOS 同一套代码） |
| `data/` | 内容数据与格式说明，见 [data/README.md](data/README.md) |

## 环境

- Node.js 24 及以上
- Flutter SDK 在 `C:\src\flutter`。国内网络需先设置镜像：

```bash
export PATH="/c/src/flutter/bin:$PATH"
export PUB_HOSTED_URL=https://pub.flutter-io.cn FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn
```

## 编译与启动

在项目根目录打开 PowerShell：

```powershell
.\build.ps1 -Start     # 编译网页版并启动服务（首次会自动导入示例内容）
.\build.ps1            # 只编译
.\build.ps1 -Test      # 先跑全部测试再编译
```

如果提示"禁止运行脚本"，改用 `powershell -ExecutionPolicy Bypass -File .\build.ps1 -Start`。脚本会自动设置 Flutter 路径与国内镜像。

手动编译的等价命令：

```bash
cd app && flutter build web --release --no-web-resources-cdn && cd ..   # 构建网页版
cd api && npm install
npm run import -- ../data/content/sample.json                          # 首次导入内容
npm start                                                              # 默认端口 3000
```

同一局域网的平板和手机用浏览器打开 `http://<这台电脑的 IP>:3000`：

- iPad / iPhone：Safari 打开后点「分享 → 添加到主屏幕」，之后从桌面图标全屏打开。
- 安卓：Chrome 打开后选「添加到主屏幕」或「安装应用」。

可配置项（环境变量）：`PORT`、`DB_PATH`（默认 `data/keyu.db`）、`ADMIN_PASSWORD`（管理页密码）、`GROUP_SIZE`（默认 14）、`GROUP_MODE`（`chunk`：14+14+14+11；`even`：14+13+13+13）、`REVIEW_INTERVALS`（默认 `1,2,4,7,15` 天）、`PLAN_EASY` / `PLAN_STANDARD` / `PLAN_ADVANCED`（格式 `词数,句数`，默认 `7,2`、`14,4`、`28,8`）。分组口径、复习间隔和学习计划三档的数字都待产品确认，所以做成了可配。标准档的 14 词对齐默认一组，不是最终决定。

## 管理页与试用数据

`.\build.ps1 -Start` 会打印管理页地址 `http://<IP>:3000/admin` 和密码。密码来自环境变量 `ADMIN_PASSWORD`，没设置时脚本随机生成一个，只在本次运行有效；直接 `npm start` 且没设置时管理功能关闭。

- **内容导入**：下载模板或导出现有内容，Excel 改完上传，先校验再导入。按编号更新；文件里没有的词、原句、真题和课文只下架，不物理删除。校验会提示下架和新增的数量，有变化时须再确认。格式见 [data/README.md](data/README.md)。
- **试用数据**：学习流程每完成一步记录一次用时和对错。管理页显示：学完一组的用时（中位数）、完成率、各步骤平均用时与正确率、没学完就离开时停在哪一步、错误率最高的词、每位学生的学习情况。单步超过 5 分钟视为离开，不计入平均。原始记录可导出 CSV，用 Excel 直接打开。
- 学生注销账号时，其埋点记录一并删除。

## 开发

```bash
cd api && npm test && npm run typecheck     # 后端单测与类型检查
cd app && flutter analyze && flutter test   # 学生端静态检查与流程测试
cd app && flutter run -d chrome --dart-define=API_BASE=http://localhost:3000   # 前端调试
```

## 已知限制

- 网页版首次加载约 5 MB（引擎加内置中文字体），之后走浏览器缓存。
- iOS 上自动发音要等学生第一次点击后才生效（Safari 限制），点发音按钮不受影响。
- 学到一半退出，进度按步保存在服务端，下次从同一步继续；同一步里已经做了一半的操作（如拼了几个字母）不保存。专项练习和消消乐中途退出不保留当场进度，结束一整次才记结果。
- 连连看时限按每对 8 秒、至少 30 秒。需求只要求限时，具体秒数待确认。
- 消消乐每局固定最多 6 对，不随对错增减。一组超过 6 个词时分成多局，仍然只用本组的词。
- 跟读录音留在本机。停录后用本地音量估算完整度和流畅度（`local-energy`），不估发音准确度，也不上传。连续安静、出声和安静频繁交替、或拖得远超这个词的时长，都会把分数拉低；低于 60 分提示可以再试，高于 85 分提示读得不错。这两条线来自金句闯关的建议，这里不拦截继续。麦克风不可用或没采到音量时不打分，仍可继续。换评测时替换 `FollowScorer`。
- 课文听读只使用内容文件里的句子。示例短文是原创的，不是教材原文。正式课文须等出版社授权后再导入。
- 学完一组后可以看「课文高亮」。只按内容文件里标出的实际词形高亮本组的词，不按原形自动扫描。点词听发音并看释义，点「听这句」用系统 TTS 读整句。消消乐是否必须先完成才开放高亮，文档里的解锁判定还没定，这里和消消乐一样，学完本组就能看。
- 学习计划三档的默认目标是轻松 7 词 / 2 句、标准 14 词 / 4 句、进阶 28 词 / 8 句，暂定。实际学词仍按组，一组词数可能超过轻松档。
- 复习范围仍是全部已学词按曲线复习，错题在今日复习里靠前。文档里的另一种口径还没定。
- 正式 iOS 包须用 Mac（或云端 macOS 构建）与苹果开发者账号；Android APK 须先装 Android SDK。
- 试用服务器若放到公网：中国大陆服务器须先做 ICP 备案，并配置 HTTPS。
