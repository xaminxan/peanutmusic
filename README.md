# 花生音乐 (Peanut Music)

一款专为 **飞牛 fnOS / WebDAV 私有音乐库** 打造的 Flutter 跨端音乐播放器，采用温润古宣纸与朱砂印泥视觉风格，支持无损流式播放、智能歌词适配与双语翻译、元数据刮削、插件化在线音源以及 **App 内一键直装更新**。

---

## 核心特性

- **WebDAV 私有曲库直连**：支持 HTTP / HTTPS（含自签名证书），可视化浏览目录、自动递归扫描曲库与本地 SQLite 缓存。
- **高阶歌词体验**：支持 LRC 时间轴同步、双语歌词合并、偏移校准、字体与墨色自定义、以及随封面主色自适应配色。
- **元数据刮削与旁挂写回**：自动匹配歌曲封面、歌手与歌词，支持以 `.lrc` / `.info.json` 旁挂方式写回 WebDAV，不破坏原始无损音频文件。
- **灵枢 AI · 乐律 Skill**：兼容 OpenAI 接口格式（预设 DeepSeek、通义千问、OpenAI、本地 Ollama），内置 429 限流退避重试，支持智能洗名刮削、外语歌词信达雅翻译、智能分卷建单、**一句话场景点歌（灵枢 DJ）**、**播放页同韵续播**、玄学卦象乐评与 WebDAV 排障诊断。
- **插件化在线音源**：支持扩展自定义搜索音源，在线试听与下载后可自动回传至 WebDAV `Downloads` 目录。
- **应用内直接更新（无需浏览器）**：支持在 App 设置页一键检测新版本、实时进度条下载 APK，并通过 Android 原生 `FileProvider` 直接拉起系统安装器完成升级。

---

## 下载与安装

前往本仓库的 **[GitHub Releases](https://github.com/xaminxan/peanutmusic/releases/latest)** 下载最新的 `app-release.apk` 并安装到 Android 设备。

> 首次安装或首次在应用内升级时，Android 系统可能会提示「允许安装未知来源应用」，授权后即可一键完成更新。

---

## 应用内直接更新说明

进入 App 底部 **「设置」→「应用内直接更新」**，支持三种更新源，均在 App 内直接下载并调起系统安装器（无需跳转浏览器或手动去服务器下载）：

### 1. GitHub Releases（默认，零配置）
- 默认指向仓库 `xaminxan/peanutmusic`。
- 每次在本仓库发布新的 GitHub Release 并上传 `.apk` 附件后，App 点击 **「检查并直接更新」** 即可自动识别新版本并直装。

### 2. WebDAV 更新目录
- 切换更新源为 **WebDAV**，在 NAS 的指定更新目录（默认 `/Updates`）中放入 `version.json` 与 `app-release.apk`。
- `version.json` 示例（参考项目根目录 [version.json.example](version.json.example)）：

```json
{
  "version": "1.0.2",
  "buildNumber": 3,
  "apkPath": "app-release.apk",
  "notes": "1. 优化歌词同步流畅度\n2. 新增应用内一键直装更新"
}
```

### 3. 自定义清单 URL
- 切换更新源为 **自定义**，填写任意可访问的 `version.json` 完整 HTTP(S) 地址，其中 `apkUrl` 可填绝对链接或相对路径。

---

## 技术栈

- **框架**：Flutter / Dart (`sdk: ^3.12.2`)
- **状态管理**：`flutter_riverpod`
- **音频播放**：`just_audio` + `audio_session`
- **网络与协议**：`dio`、`xml`（WebDAV PROPFIND）
- **本地持久化**：`sqflite`、`shared_preferences`、`cached_network_image`
- **原生能力**：Android `MethodChannel` + `androidx.core.content.FileProvider` 应用内 APK 直装

---

## 项目结构

```text
lib/
├── app.dart                     # 应用入口与古宣纸主题
├── main.dart                    # 启动初始化
├── core/
│   ├── models/                  # Track / Playlist / Lyric / WebDAV / AI / Update 模型
│   ├── storage/                 # SQLite 曲库与 SharedPreferences 配置
│   └── theme/                   # 古宣纸、朱砂红、黛青等主题配色
├── providers/                   # Riverpod 全局状态管理
├── services/                    # WebDAV、音频播放、歌词、刮削、AI Skill、应用内更新服务
└── ui/
    ├── screens/                 # 曲库、发现/刮削、播放器、设置页
    └── widgets/                 # 迷你播放器、封面、歌词视图与样式面板
android/app/src/main/
├── AndroidManifest.xml          # 权限与 FileProvider 声明
├── res/xml/file_paths.xml       # 安装包共享路径配置
└── kotlin/.../MainActivity.kt   # 版本查询与原生 APK 安装通道
```

---

## 本地开发与构建

### 环境要求
- Flutter SDK（Dart `^3.12.2`）
- Android SDK & JDK 17+

### 常用命令

```bash
# 安装依赖
flutter pub get

# 静态代码检查
flutter analyze

# 运行单元测试
flutter test

# 构建 Android Release APK
flutter build apk --release
```

构建产物位于：`build/app/outputs/flutter-apk/app-release.apk`
