# SudokuSSS 更新说明上传

只更新 iOS 已有版本草稿中的「此版本新增内容」字段（`whatsNew`）。不会新建版本或语言，不修改标题、简介、关键词、截图和审核资料，也不会上传构建或提交审核。

## 使用方法

需要 Node.js 22 或更新版本，无需安装 npm 依赖。进入 `Sudoku/AppStore`。在 App Store Connect 创建对应版本的 iOS 草稿，确认已包含英文（美国）和简体中文。

```bash
./upload.sh
node --test scripts/*.test.mjs
```

以上命令只做本地校验和模拟测试。远端操作沿用 Pane 的团队 API Key。终端已配置以下三个环境变量时可以直接跳到远端检查。私钥保存在仓库外。

```bash
export ASC_KEY_ID='实际 Key ID'
export ASC_ISSUER_ID='实际 Issuer ID'
export ASC_KEY_PATH="$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8"
```

先运行只读检查。输出中的 `PATCH whatsNew` 表示计划变更。核对应用、版本、语言和文案后，再运行写入命令。

```bash
./upload.sh --check-remote
./upload.sh --apply
```

默认等同于 `--parts whatsNew`。可加 `--version 1.5.3` 核对目标版本，或加 `--locales zh-Hans` 只处理简体中文。检查和写入使用相同筛选条件。

写入前会核对数字 Apple ID 对应的 Bundle ID、唯一可编辑的 iOS 版本和全部选定语言。缺少语言时会列出远端已有语言并停止。若后台使用其他英语地区，请同步修改 release.json 中的语言代码、文件名及文件内的 locale。每种语言单独写入，成功后回读核对。中途失败可重新检查并执行，已同步的文案会跳过。

## 下次发版

1. 更新 [release.json](release.json) 的 version，与项目 [Base.xcconfig](../Base.xcconfig) 的 MARKETING_VERSION 保持一致。单独复制整个 AppStore 目录时，脚本使用 release.json 的版本。
2. 编辑 [英文](metadata/en-US.json) 和 [简体中文](metadata/zh-Hans.json) 的 `version.whatsNew`，每种语言最多 4000 个字符。
3. 重复本地校验、远端检查和写入。增加语言时在 release.json 的 locales 中加入代码，并添加对应的 metadata 文件及后台本地化。

[Apple 版本本地化更新接口](https://developer.apple.com/documentation/appstoreconnectapi/patch-v1-appstoreversionlocalizations-_id_)
