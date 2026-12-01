# powerbit

个人使用的离线优先力量举计划、训练执行、日志与统计应用，支持 Android 和 Windows。

## 下载安装

安装包通过 [GitHub Releases](../../releases) 发布，不放在仓库里：

- Android：`powerbit-<版本>.apk`（需要允许“安装未知来源应用”）
- Windows：`powerbit-Setup-<版本>.exe`（按当前用户安装，无需管理员权限）

每个版本同时提供 `SHA256SUMS.txt` 校验文件。

## 当前能力

- 问答式计划配置与 AI 周期计划生成。
- AI 先澄清需求、逐题确认并生成理解总结，确认后才生成或修改计划。
- 531、Sheiko、RTS 和自定义模板。
- 自定义模板支持从相册选图或从本机导入 PDF、TXT、CSV、XLSX、DOCX。
- 计划预览、未来训练日修改、错过训练处理。
- 逐组实际重量、次数、RPE 记录和断点继续。
- App 自带数字键盘：kg/lb 切换、热身组、递减组、加一组、一键改向上/向下、RPE。
- 可拖动的组间休息圆环，点击放大为全屏计时面板。
- 联网 RPE 负荷调整建议；断网时保持原计划。
- 训练完成感受、补充说明和周期复盘。
- 历史日历、训练记录纠正、SBD 容量与预估极限曲线。
- 可编辑的 AI 问答草稿、计划修改前后对比和异常重试。
- Android 与 Windows 同一 Wi-Fi 配对同步及冲突处理。
- 完整本地备份、恢复和最近三个自动恢复点。

## 数据与隐私

- 业务数据保存在各平台本地 SQLite 数据库。
- API Key 由 Android Keystore 或 Windows DPAPI 保护。
- 备份不包含 API Key 或设备同步凭据。
- AI 请求直接发送到用户配置的服务地址，不使用应用云数据库。
- 同 Wi-Fi 同步只在两端 App 均打开时运行。

## 技术要求

- Flutter 3.47
- Dart 3.13
- Android SDK 36 / NDK 28.2
- Windows 10 或 11，Visual Studio 2022 C++ Build Tools

## 开发验证

```powershell
dart format lib test --set-exit-if-changed
flutter analyze
flutter test
flutter build apk --release
flutter build windows --release
```

Windows 安装器构建（需安装 Inno Setup 6）：

```powershell
& "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe" "installer\windows.iss"
```

版本号需要同时修改三处：`pubspec.yaml`、`lib/features/backup/backup_service.dart`、`installer/windows.iss`。

## 本地数据位置

- Windows：`%LOCALAPPDATA%\PowerliftingTracker\`
- Android：应用私有目录

数据库文件不会纳入 Git，`.gitignore` 已排除 `dist` 下的安装包。

## 项目文档

- [PRD.md](PRD.md)：产品需求与验收标准
- [task_plan.md](task_plan.md)：实施阶段
- [findings.md](findings.md)：设计与技术决策
- [progress.md](progress.md)：开发与验证记录
- [HANDOFF.md](HANDOFF.md)：当前状态与约束
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)：代码结构与数据流
- [docs/UAT_REPORT.md](docs/UAT_REPORT.md)：验证报告
- [docs/RELEASE.md](docs/RELEASE.md)：安装与 AI 配置说明
