# 歪果喵 (GlobalMeow) 🐱

**Open-source, local-first language learning app with multi-accent audio and FSRS spaced repetition.**

完全免费、开源、无后端服务器、本地优先的多口音语言学习应用（当前版本：`v0.0.1`，专注英语单词学习闭环，底层已为多语言 `de/es/ja`、俚语、句子与视频听力预留表结构）。

---

## 核心特性（v0.0.1）

- **全覆盖词书库 + 专属插画封面**：内置 11 本分类词书 + 1 本「全部随机混合」虚拟词书（自动跨词书去重）：
  - 考试必背：CET-4 四级核心、CET-6 六级进阶、TEM-4 专四词汇、TEM-8 专八精通、考研英语核心
  - 行业垂直：科技与编程 Tech、商业与管理 Business、金融与经济 Finance
  - 留学高阶：雅思核心 IELTS、托福学术 TOEFL、GRE 高阶词汇
- **深度学习卡片**：3D 翻面卡片，含英/美音标、词性、中英释义、**多条带翻译可朗读例句**、**近义 / 反义 / 形近 / 搭配 / 派生**辨析。
- **FSRS 遗忘曲线调度**：纯 Dart 实现 FSRS v4.5 算法（`忘了 / 模糊 / 认识 / 太简单`），动态计算记忆稳定性、难度与下次复习间隔。
- **每日目标与统计**：自定义每日新学目标与复习上限、连续打卡天数、近 7 天学习柱状图、各词书掌握进度、JSON 备份导出。
- **多口音发音（默认英音）**：支持英格兰英音（默认 `en-GB`）、美音、苏格兰、印度、澳大利亚、日本、爱尔兰、新加坡、南非口音快速切换，支持语速调节与自动朗读。
- **统一圆润设计系统 (`lib/design_system/`)**：封装 `LCButton`、`LCCard`、`LCFlipCard`、`LCSelect`（统一圆角底部弹窗下拉框，支持搜索）、`LCChip`、`LCProgressRing`、`LCSwitch`，拒绝原生粗糙控件。
- **GitHub Actions 自动打包 + 应用内一键更新**（借鉴自 [ISSH](https://github.com/666zhaobo666/ISSH)）：
  - 推送 `v*` tag 或手动触发 `workflow_dispatch`，自动执行 `flutter analyze` → `flutter test` → 编译签名 Release APK → 上传 GitHub Release。
  - App 设置页直连 `GitHub Releases API` 检查更新，支持应用内带进度下载并通过 `FileProvider` 调起系统安装器。
  - 预留 `--dart-define=ENABLE_SELF_UPDATE=false` 编译开关，未来上架 Google Play / App Store 时可一键关闭自更新。

---

## 本地开发与构建

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release --dart-define=ENABLE_SELF_UPDATE=true
```

### 词库扩展脚本

可使用 `tools/build_wordbooks.py` 将开源词库（如 `kajweb/dict` JSONL 格式）转换为 GlobalMeow 标准格式：

```bash
python3 tools/build_wordbooks.py \
  --input CET4_T.json \
  --book-id cet4 \
  --title "CET-4 四级核心" \
  --cover assets/covers/cet4.jpg \
  --output assets/data/wordbooks_en_full.json
```

### 配置固定签名 Keystore（强烈推荐）

为确保 GitHub Release 发布的 APK 每次都能**无缝覆盖安装更新**（不出现签名冲突），请在仓库 **Settings → Secrets and variables → Actions** 中配置：

- `ANDROID_KEYSTORE_BASE64`
- `ANDROID_KEYSTORE_PASSWORD`
- `ANDROID_KEY_ALIAS`

---

## 目录结构

```text
lib/
  data/             # 本地 SQLite 数据库（多语言 & 多内容类型预留）
  design_system/    # 统一圆润 UI 组件库 (LC*)
  domain/           # 数据模型与 FSRS v4.5 算法引擎
  screens/          # 首页 / 词书库 / 背词卡片 / 统计 / 设置与更新
  services/         # 多口音 TTS 音频服务 & GitHub Release 更新器
  state/            # 全局状态管理 (Provider)
assets/
  covers/           # 12 张词书专属封面插画
  data/             # 内置英语词库 JSON
  images/           # GlobalMeow 应用图标
tools/
  build_wordbooks.py
```

---

## License

MIT License
