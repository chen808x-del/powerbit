# 发布与安装说明

## 平台

- Android：API 36 编译，按当前 Flutter 模板的最低 Android 版本运行。
- Windows：Windows 10/11 x64。

## 构建

```powershell
flutter pub get
flutter analyze
flutter test
flutter build apk --release
flutter build windows --release
```

产物：

- Android：`build/app/outputs/flutter-apk/app-release.apk`
- Windows：`build/windows/x64/runner/Release/powerlifting_tracker.exe`

## 首次使用

1. 在“我的 > 个人资料”填写生日、性别、身高和体重。
2. 在“我的 > AI 接入设置”填写兼容聊天接口的服务地址、模型名称和 API Key。
3. 在“计划 > 制定计划”完成任务、背景、训练条件、模板解释确认和生成。
4. 检查 AI 生成的计划，必要时手动或通过 AI 修改，最后确认使用。
5. 当天从首页点击“开始今天训练”。

## AI 接口

- 请求采用聊天接口格式。
- 服务地址可填写基础地址或完整的 `/chat/completions` 地址。
- 自定义模板包含图片时，所选模型必须支持图片输入。
- API Key 只保存在本机安全存储，不写入业务数据库和默认备份。
- DeepSeek 推荐填写 `https://api.deepseek.com/chat/completions`，模型使用 `deepseek-flash`。

## 设备同步

1. 确认 Android 与 Windows 均连接同一 Wi-Fi。
2. 两端都打开 App。
3. 在 Windows 的“我的 > 设备同步”生成配对码并查看本机地址。
4. 在 Android 输入 Windows 地址和配对码，完成一次性配对。
5. 之后两端打开时自动同步；冲突需手动选择保留哪一版或合并。

Windows 防火墙可能要求允许该 App 访问专用网络。

## 备份

- 在“我的 > 备份与恢复”导出 `.zip` 文件。
- 恢复前会二次确认并自动创建当前数据恢复点。
- 恢复 API Key 和设备配对信息不会包含在备份中，需要重新配置。
