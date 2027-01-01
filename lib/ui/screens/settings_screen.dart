import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/ai_config.dart';
import '../../core/models/online_source.dart';
import '../../core/models/subsonic_config.dart';
import '../../core/models/update_config.dart';
import '../../core/models/webdav_config.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/app_providers.dart';
import '../../services/audio_cache_service.dart';
import '../widgets/lyric_style_sheet.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _urlCtrl = TextEditingController();
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _rootCtrl = TextEditingController();

  final _aiBaseUrlCtrl = TextEditingController();
  final _aiKeyCtrl = TextEditingController();
  final _aiModelCtrl = TextEditingController();

  final _updateGithubRepoCtrl = TextEditingController();
  final _updateDirCtrl = TextEditingController();
  final _updateUrlCtrl = TextEditingController();

  final _subUrlCtrl = TextEditingController();
  final _subUserCtrl = TextEditingController();
  final _subPassCtrl = TextEditingController();

  bool _testing = false;
  bool _testingSubsonic = false;
  bool _checkingUpdate = false;
  bool _backingUp = false;
  AudioCacheStats _cacheStats =
      AudioCacheStats(fileCount: 0, totalBytes: 0);
  AppVersionInfo _currentVersion =
      AppVersionInfo(versionName: '1.5.1', buildNumber: 15);
  bool _obscurePassword = true;
  bool _obscureAiKey = true;
  String? _lastConnectionReport;
  bool _lastConnectionOk = false;
  bool _diagnosingAi = false;

  @override
  void initState() {
    super.initState();
    final cfg = ref.read(webDavConfigProvider);
    _urlCtrl.text = cfg.serverUrl;
    _userCtrl.text = cfg.username;
    _passCtrl.text = cfg.password;
    _rootCtrl.text = cfg.musicRootPath;

    final aiCfg = ref.read(aiConfigProvider);
    _aiBaseUrlCtrl.text = aiCfg.baseUrl;
    _aiKeyCtrl.text = aiCfg.apiKey;
    _aiModelCtrl.text = aiCfg.model;

    final updCfg = ref.read(updateConfigProvider);
    _updateGithubRepoCtrl.text = updCfg.githubRepo;
    _updateDirCtrl.text = updCfg.webDavUpdateDir;
    _updateUrlCtrl.text = updCfg.customManifestUrl;

    final subCfg = ref.read(subsonicConfigProvider);
    _subUrlCtrl.text = subCfg.serverUrl;
    _subUserCtrl.text = subCfg.username;
    _subPassCtrl.text = subCfg.password;

    _loadVersion();
    _loadCacheStats();
  }

  Future<void> _loadCacheStats() async {
    final stats = await ref.read(audioCacheServiceProvider).getCacheStats();
    if (mounted) setState(() => _cacheStats = stats);
  }

  Future<void> _clearAudioCache() async {
    await ref.read(audioCacheServiceProvider).clearCache();
    await _loadCacheStats();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('边听边缓存已清空')),
      );
    }
  }

  Future<void> _backupToWebDav() async {
    if (_backingUp) return;
    setState(() => _backingUp = true);
    final cfg = _buildWebDavConfig(ref.read(webDavConfigProvider));
    final res = await ref.read(backupServiceProvider).backupToWebDav(cfg);
    if (mounted) {
      setState(() => _backingUp = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.message)),
      );
    }
  }

  Future<void> _restoreFromWebDav() async {
    if (_backingUp) return;
    setState(() => _backingUp = true);
    final cfg = _buildWebDavConfig(ref.read(webDavConfigProvider));
    final res = await ref.read(backupServiceProvider).restoreFromWebDav(cfg);
    if (res.ok) {
      await ref.read(libraryProvider.notifier).loadLocalTracks();
      await ref.read(playlistsProvider.notifier).loadPlaylists();
    }
    if (mounted) {
      setState(() => _backingUp = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.message)),
      );
    }
  }

  Future<void> _loadVersion() async {
    final v = await ref.read(updateServiceProvider).getCurrentVersion();
    if (mounted) setState(() => _currentVersion = v);
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();
    _rootCtrl.dispose();
    _aiBaseUrlCtrl.dispose();
    _aiKeyCtrl.dispose();
    _aiModelCtrl.dispose();
    _updateGithubRepoCtrl.dispose();
    _updateDirCtrl.dispose();
    _updateUrlCtrl.dispose();
    _subUrlCtrl.dispose();
    _subUserCtrl.dispose();
    _subPassCtrl.dispose();
    super.dispose();
  }

  WebDavConfig _buildWebDavConfig(WebDavConfig current) {
    return current.copyWith(
      serverUrl: _urlCtrl.text.trim(),
      username: _userCtrl.text.trim(),
      password: _passCtrl.text,
      musicRootPath:
          _rootCtrl.text.trim().isEmpty ? '/' : _rootCtrl.text.trim(),
    );
  }

  AiConfig _buildAiConfig(AiConfig current) {
    return current.copyWith(
      baseUrl: _aiBaseUrlCtrl.text.trim(),
      apiKey: _aiKeyCtrl.text.trim(),
      model: _aiModelCtrl.text.trim(),
    );
  }

  Future<void> _testAndSave({bool syncAfter = false}) async {
    final current = ref.read(webDavConfigProvider);
    final cfg = _buildWebDavConfig(current);
    await ref.read(webDavConfigProvider.notifier).save(cfg);
    setState(() {
      _testing = true;
      _lastConnectionReport = null;
    });
    final res = await ref.read(webDavServiceProvider).testConnection(cfg);
    if (mounted) {
      setState(() {
        _testing = false;
        _lastConnectionOk = res.ok;
        _lastConnectionReport = res.message;
      });
      if (res.ok && syncAfter) {
        ref.read(libraryProvider.notifier).syncFromWebDav();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('连接成功，已开始扫描 WebDAV 曲库')),
        );
      }
    }
  }

  Future<void> _browseWebDavDirectory() async {
    final current = ref.read(webDavConfigProvider);
    final cfg = _buildWebDavConfig(current);
    if (!cfg.isValid) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('请先填写 WebDAV 服务器地址与账号密码')),
      );
      return;
    }

    var currentDir = '/';
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.xuanPaperSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return SizedBox(
            height: 460,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 12, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '选择目录：$currentDir',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      FilledButton(
                        onPressed: () {
                          _rootCtrl.text = currentDir;
                          Navigator.pop(ctx);
                        },
                        child: Text('选定此目录'),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1),
                Expanded(
                  child: FutureBuilder(
                    future: ref
                        .read(webDavServiceProvider)
                        .listSubDirectories(cfg, currentDir),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return Center(child: CircularProgressIndicator());
                      }
                      if (snapshot.hasError) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Text(
                              '无法列出目录：${snapshot.error}',
                              textAlign: TextAlign.center,
                              style:
                                  TextStyle(color: AppTheme.cinnabarRed),
                            ),
                          ),
                        );
                      }
                      final dirs = snapshot.data ?? const [];
                      if (dirs.isEmpty) {
                        return Center(child: Text('此目录下无子文件夹'));
                      }
                      return ListView.builder(
                        itemCount: dirs.length,
                        itemBuilder: (_, i) {
                          final entry = dirs[i];
                          return ListTile(
                            leading: Icon(
                              Icons.folder_rounded,
                              color: AppTheme.antiqueGold,
                            ),
                            title: Text(entry.name),
                            subtitle: Text(entry.path),
                            trailing: Icon(Icons.chevron_right_rounded),
                            onTap: () {
                              setSheetState(() => currentDir = entry.path);
                            },
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _aiDiagnoseConnection() async {
    if (_diagnosingAi || _lastConnectionReport == null) return;
    final aiCfg = ref.read(aiConfigProvider);
    if (!aiCfg.isReady) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('请先在下方开启并配置「灵枢 AI」API Key')),
      );
      return;
    }
    setState(() => _diagnosingAi = true);
    try {
      final advice = await ref
          .read(aiSkillServiceProvider)
          .diagnoseWebDavErrorSkill(
            aiCfg,
            serverUrl: _urlCtrl.text.trim(),
            rootPath: _rootCtrl.text.trim(),
            errorMessage: _lastConnectionReport!,
          );
      if (!mounted) return;
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppTheme.xuanPaperCard,
          title: Text('灵枢 AI · 连接排障建议'),
          content: SingleChildScrollView(child: Text(advice)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('知悉'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('AI 排障调用失败：$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _diagnosingAi = false);
    }
  }

  Future<void> _saveAiConfig() async {
    final current = ref.read(aiConfigProvider);
    await ref.read(aiConfigProvider.notifier).save(_buildAiConfig(current));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('灵枢 AI 配置已保存')),
      );
    }
  }

  void _applyAiPreset(String baseUrl, String model) {
    _aiBaseUrlCtrl.text = baseUrl;
    _aiModelCtrl.text = model;
    _saveAiConfig();
  }

  SubsonicConfig _buildSubsonicConfig(SubsonicConfig current) {
    return current.copyWith(
      serverUrl: _subUrlCtrl.text.trim(),
      username: _subUserCtrl.text.trim(),
      password: _subPassCtrl.text,
    );
  }

  Future<void> _testSubsonic({bool syncAfter = false}) async {
    final cfg = _buildSubsonicConfig(ref.read(subsonicConfigProvider));
    await ref.read(subsonicConfigProvider.notifier).save(cfg);
    setState(() => _testingSubsonic = true);
    final res = await ref.read(subsonicServiceProvider).testConnection(cfg);
    if (mounted) {
      setState(() => _testingSubsonic = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.message)),
      );
      if (res.ok && syncAfter) {
        ref.read(libraryProvider.notifier).syncFromSubsonic();
      }
    }
  }

  UpdateConfig _buildUpdateConfig(UpdateConfig current) {
    return current.copyWith(
      githubRepo: _updateGithubRepoCtrl.text.trim().isEmpty
          ? UpdateConfig.defaultGithubRepo
          : _updateGithubRepoCtrl.text.trim(),
      webDavUpdateDir: _updateDirCtrl.text.trim().isEmpty
          ? '/Updates'
          : _updateDirCtrl.text.trim(),
      customManifestUrl: _updateUrlCtrl.text.trim(),
    );
  }

  Future<void> _checkAndPromptUpdate() async {
    if (_checkingUpdate) return;
    final updCfg = _buildUpdateConfig(ref.read(updateConfigProvider));
    await ref.read(updateConfigProvider.notifier).save(updCfg);
    final webDavCfg = _buildWebDavConfig(ref.read(webDavConfigProvider));

    setState(() => _checkingUpdate = true);
    final res = await ref
        .read(updateServiceProvider)
        .checkForUpdate(updCfg, webDavCfg);
    if (!mounted) return;
    setState(() => _checkingUpdate = false);

    if (!res.hasUpdate || res.latest == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.message)),
      );
      return;
    }

    final release = res.latest!;
    var downloading = false;
    var progress = 0.0;
    var statusText = '点击下方按钮直接下载并拉起系统安装器';

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          backgroundColor: AppTheme.xuanPaperCard,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: AppTheme.antiqueGold, width: 1.2),
          ),
          title: Row(
            children: [
              Icon(Icons.system_update_rounded,
                  color: AppTheme.cinnabarRed),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  '发现新版 v${release.version}',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                release.buildNumber > 0
                    ? '当前版本：${res.current.display}\n最新构建：build ${release.buildNumber}'
                    : '当前版本：${res.current.display}\n最新版本：v${release.version}',
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppTheme.inkSecondary,
                ),
              ),
              SizedBox(height: 10),
              Text(
                release.notes,
                style: TextStyle(fontSize: 14, height: 1.55),
              ),
              SizedBox(height: 14),
              if (downloading) ...[
                LinearProgressIndicator(
                  value: progress > 0 ? progress : null,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(6),
                ),
                SizedBox(height: 6),
              ],
              Text(
                statusText,
                style: TextStyle(
                  fontSize: 12,
                  color: AppTheme.jadeTeal,
                ),
              ),
            ],
          ),
          actions: [
            if (!downloading)
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text('稍后再说'),
              ),
            FilledButton(
              onPressed: downloading
                  ? null
                  : () async {
                      setDlgState(() {
                        downloading = true;
                        statusText = '正在应用内下载安装包...';
                      });
                      try {
                        await ref
                            .read(updateServiceProvider)
                            .downloadAndInstallApk(
                          release,
                          webDavCfg,
                          onProgress: (p, received, total) {
                            final mbRecv =
                                (received / (1024 * 1024)).toStringAsFixed(1);
                            final mbTot = total > 0
                                ? (total / (1024 * 1024)).toStringAsFixed(1)
                                : '?';
                            setDlgState(() {
                              progress = p;
                              statusText =
                                  '正在下载：$mbRecv MB / $mbTot MB (${(p * 100).toStringAsFixed(0)}%)';
                            });
                          },
                        );
                        if (ctx.mounted) {
                          setDlgState(() {
                            downloading = false;
                            statusText = '下载完成，已唤起安卓系统安装界面';
                          });
                        }
                      } catch (e) {
                        if (ctx.mounted) {
                          setDlgState(() {
                            downloading = false;
                            statusText = '更新失败：$e';
                          });
                        }
                      }
                    },
              child: Text(downloading ? '下载中...' : '立即更新'),
            ),
          ],
        ),
      ),
    );
  }

  void _showAddSourceDialog() {
    final nameCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.xuanPaperCard,
        title: Text('添加自定义在线音源'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: InputDecoration(
                labelText: '音源名称',
                hintText: '如：我的自建音乐 API',
              ),
            ),
            SizedBox(height: 12),
            TextField(
              controller: urlCtrl,
              decoration: InputDecoration(
                labelText: '搜索接口模板（含 {keyword}）',
                hintText: 'https://example.com/api/search?q={keyword}',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              final name = nameCtrl.text.trim();
              final url = urlCtrl.text.trim();
              if (name.isEmpty || url.isEmpty) return;
              ref.read(onlineSourcesProvider.notifier).addSource(
                    CustomMusicSource(
                      id: 'custom_${DateTime.now().millisecondsSinceEpoch}',
                      name: name,
                      searchUrlTemplate: url,
                    ),
                  );
              Navigator.pop(ctx);
            },
            child: Text('添加'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(webDavConfigProvider);
    final aiConfig = ref.watch(aiConfigProvider);
    final style = ref.watch(lyricStyleProvider);
    final sources = ref.watch(onlineSourcesProvider);
    final updateConfig = ref.watch(updateConfigProvider);
    final subsonicConfig = ref.watch(subsonicConfigProvider);
    final themeMode = ref.watch(themeModeProvider);

    return Scaffold(
      appBar: AppBar(title: Text('连接与灵枢设置')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
        children: [
          // 0. Theme Style Customizer Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.palette_rounded, color: AppTheme.antiqueGold),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '界面风格自定义',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 6),
                  Text(
                    '支持在「金水相生 · 墨海星河」与「仿宣纸 · 古韵雅集」两套主题间一键切换。',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.inkSecondary,
                      height: 1.45,
                    ),
                  ),
                  SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<AppThemeMode>(
                      segments: const [
                        ButtonSegment(
                          value: AppThemeMode.jinShui,
                          label: Text('金水相生'),
                          icon: Icon(Icons.water_drop_outlined, size: 16),
                        ),
                        ButtonSegment(
                          value: AppThemeMode.xuanPaper,
                          label: Text('仿宣纸'),
                          icon: Icon(Icons.menu_book_outlined, size: 16),
                        ),
                      ],
                      selected: {themeMode},
                      onSelectionChanged: (sel) {
                        ref.read(themeModeProvider.notifier).setMode(sel.first);
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: 12),

          // 1. WebDAV Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.dns_rounded, color: AppTheme.cinnabarRed),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'WebDAV 服务器连接',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 14),
                  TextField(
                    controller: _urlCtrl,
                    decoration: InputDecoration(
                      labelText: 'WebDAV 服务器地址',
                      hintText: 'http://192.168.1.100:5005 或反代域名',
                    ),
                  ),
                  SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _rootCtrl,
                          decoration: InputDecoration(
                            labelText: '音乐根目录路径',
                            hintText: '/Music 或 /',
                          ),
                        ),
                      ),
                      SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: _browseWebDavDirectory,
                        icon: Icon(Icons.folder_open_rounded, size: 18),
                        label: Text('浏览'),
                      ),
                    ],
                  ),
                  SizedBox(height: 10),
                  TextField(
                    controller: _userCtrl,
                    decoration: InputDecoration(labelText: '用户名'),
                  ),
                  SizedBox(height: 10),
                  TextField(
                    controller: _passCtrl,
                    obscureText: _obscurePassword,
                    decoration: InputDecoration(
                      labelText: '密码',
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_off_rounded
                              : Icons.visibility_rounded,
                        ),
                        onPressed: () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                      ),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      '允许自签名 HTTPS 证书',
                      style: TextStyle(fontSize: 14),
                    ),
                    value: config.allowBadCertificate,
                    onChanged: (v) =>
                        ref.read(webDavConfigProvider.notifier).save(
                              _buildWebDavConfig(config)
                                  .copyWith(allowBadCertificate: v),
                            ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _testing ? null : () => _testAndSave(),
                          child: Text(_testing ? '测试中...' : '测试连接'),
                        ),
                      ),
                      SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          onPressed: _testing
                              ? null
                              : () => _testAndSave(syncAfter: true),
                          child: Text('保存并扫描'),
                        ),
                      ),
                    ],
                  ),
                  if (_lastConnectionReport != null) ...[
                    SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _lastConnectionOk
                            ? AppTheme.jadeTeal.withValues(alpha: 0.1)
                            : AppTheme.cinnabarRed.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _lastConnectionOk
                              ? AppTheme.jadeTeal.withValues(alpha: 0.4)
                              : AppTheme.cinnabarRed.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _lastConnectionReport!,
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.5,
                              color: _lastConnectionOk
                                  ? AppTheme.jadeTeal
                                  : AppTheme.cinnabarRed,
                            ),
                          ),
                          if (!_lastConnectionOk) ...[
                            SizedBox(height: 8),
                            TextButton.icon(
                              onPressed: _diagnosingAi
                                  ? null
                                  : _aiDiagnoseConnection,
                              icon: Icon(Icons.auto_awesome, size: 16),
                              label: Text(
                                _diagnosingAi ? 'AI 正在诊断...' : '让灵枢 AI 诊断此报错',
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          SizedBox(height: 12),

          // 1b. Subsonic / Navidrome Music Server Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.library_music_rounded,
                        color: AppTheme.jadeTeal,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Subsonic / Navidrome',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      SizedBox(width: 8),
                      Switch(
                        value: subsonicConfig.enabled,
                        onChanged: (v) => ref
                            .read(subsonicConfigProvider.notifier)
                            .save(
                              _buildSubsonicConfig(subsonicConfig)
                                  .copyWith(enabled: v),
                            ),
                      ),
                    ],
                  ),
                  Text(
                    '兼容飞牛 NAS 部署的 Navidrome / Subsonic 音乐服务端，秒级拉取万首曲库并支持移动端转码省流量。',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.inkSecondary,
                      height: 1.45,
                    ),
                  ),
                  if (subsonicConfig.enabled) ...[
                    SizedBox(height: 10),
                    TextField(
                      controller: _subUrlCtrl,
                      decoration: InputDecoration(
                        labelText: '服务端地址',
                        hintText: 'http://192.168.1.100:4533',
                      ),
                    ),
                    SizedBox(height: 10),
                    TextField(
                      controller: _subUserCtrl,
                      decoration: InputDecoration(labelText: '用户名'),
                    ),
                    SizedBox(height: 10),
                    TextField(
                      controller: _subPassCtrl,
                      obscureText: true,
                      decoration: InputDecoration(labelText: '密码（Keystore 加密存储）'),
                    ),
                    SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: subsonicConfig.transcodePreset,
                      decoration: InputDecoration(labelText: '移动端播放音质 / 转码'),
                      items: const [
                        DropdownMenuItem(value: 'raw', child: Text('原音直出（无损 FLAC/原文件）')),
                        DropdownMenuItem(value: 'mp3_320', child: Text('MP3 320 kbps（高品质省流）')),
                        DropdownMenuItem(value: 'mp3_192', child: Text('MP3 192 kbps（均衡省流）')),
                        DropdownMenuItem(value: 'mp3_128', child: Text('MP3 128 kbps（极速省流）')),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        ref.read(subsonicConfigProvider.notifier).save(
                              _buildSubsonicConfig(subsonicConfig)
                                  .copyWith(transcodePreset: v),
                            );
                      },
                    ),
                    SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed:
                                _testingSubsonic ? null : () => _testSubsonic(),
                            child: Text(_testingSubsonic ? '测试中...' : '测试连接'),
                          ),
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: FilledButton(
                            onPressed: _testingSubsonic
                                ? null
                                : () => _testSubsonic(syncAfter: true),
                            child: Text('保存并同步'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          SizedBox(height: 12),

          // 2. 灵枢 AI · Skill Engine Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.auto_awesome_rounded,
                        color: AppTheme.antiqueGold,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '灵枢 AI · 乐律 Skill',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      SizedBox(width: 8),
                      Switch(
                        value: aiConfig.enabled,
                        onChanged: (v) => ref
                            .read(aiConfigProvider.notifier)
                            .save(_buildAiConfig(aiConfig).copyWith(enabled: v)),
                      ),
                    ],
                  ),
                  Text(
                    '接入 OpenAI 兼容大模型，赋能智能洗名刮削、外语歌词信达雅翻译、玄学卦象乐评与 WebDAV 排障。',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.inkSecondary,
                      height: 1.45,
                    ),
                  ),
                  if (aiConfig.enabled) ...[
                    SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        ActionChip(
                          label: Text('DeepSeek'),
                          onPressed: () => _applyAiPreset(
                            'https://api.deepseek.com/v1',
                            'deepseek-chat',
                          ),
                        ),
                        ActionChip(
                          label: Text('通义千问'),
                          onPressed: () => _applyAiPreset(
                            'https://dashscope.aliyuncs.com/compatible-mode/v1',
                            'qwen-plus',
                          ),
                        ),
                        ActionChip(
                          label: Text('OpenAI'),
                          onPressed: () => _applyAiPreset(
                            'https://api.openai.com/v1',
                            'gpt-4o-mini',
                          ),
                        ),
                        ActionChip(
                          label: Text('本地 Ollama'),
                          onPressed: () => _applyAiPreset(
                            'http://192.168.1.100:11434/v1',
                            'qwen2.5:7b',
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 10),
                    TextField(
                      controller: _aiBaseUrlCtrl,
                      decoration: InputDecoration(
                        labelText: 'API Base URL',
                      ),
                    ),
                    SizedBox(height: 10),
                    TextField(
                      controller: _aiModelCtrl,
                      decoration: InputDecoration(
                        labelText: '模型名称 (Model)',
                      ),
                    ),
                    SizedBox(height: 10),
                    TextField(
                      controller: _aiKeyCtrl,
                      obscureText: _obscureAiKey,
                      decoration: InputDecoration(
                        labelText: 'API Key',
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscureAiKey
                                ? Icons.visibility_off_rounded
                                : Icons.visibility_rounded,
                          ),
                          onPressed: () =>
                              setState(() => _obscureAiKey = !_obscureAiKey),
                        ),
                      ),
                    ),
                    SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('刮削时启用 AI 洗名 Skill'),
                      subtitle: Text('自动提炼杂乱文件名中的标准歌名/歌手'),
                      value: aiConfig.useAiForScraping,
                      onChanged: (v) => ref.read(aiConfigProvider.notifier).save(
                            _buildAiConfig(aiConfig)
                                .copyWith(useAiForScraping: v),
                          ),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('刮削外语歌词时自动 AI 翻译'),
                      subtitle: Text('保持时间戳不变，追加雅致中文译文'),
                      value: aiConfig.autoTranslateForeignLyrics,
                      onChanged: (v) => ref.read(aiConfigProvider.notifier).save(
                            _buildAiConfig(aiConfig)
                                .copyWith(autoTranslateForeignLyrics: v),
                          ),
                    ),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _saveAiConfig,
                        child: Text('保存灵枢 AI 配置'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          SizedBox(height: 12),

          // 3. Lyrics Appearance
          Card(
            child: ListTile(
              leading:
                  Icon(Icons.lyrics_rounded, color: AppTheme.cinnabarRed),
              title: Text('词卷墨色、字体与自动适配'),
              subtitle: Text(
                '${style.fontPreset.label} · ${style.fontSize.toStringAsFixed(0)}px · '
                '${style.autoAdaptCoverColor ? "封面随色" : "古宣朱砂/墨色"}',
              ),
              trailing: Icon(Icons.chevron_right_rounded),
              onTap: () {
                showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  builder: (_) => LyricStyleSheet(),
                );
              },
            ),
          ),
          SizedBox(height: 12),

          // 4. Sidecar & Upload Policies
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: Text('刮削结果自动写回 WebDAV'),
                  subtitle: Text('以 .lrc / .info.json 旁挂保存，不改动音频本体'),
                  value: config.autoWriteSidecarOnScrape,
                  onChanged: (v) => ref.read(webDavConfigProvider.notifier).save(
                        _buildWebDavConfig(config)
                            .copyWith(autoWriteSidecarOnScrape: v),
                      ),
                ),
                Divider(height: 1),
                SwitchListTile(
                  title: Text('在线下载自动回传 WebDAV'),
                  subtitle: Text('下载完成后自动上传至音乐目录的 Downloads 文件夹'),
                  value: config.autoUploadDownloads,
                  onChanged: (v) => ref.read(webDavConfigProvider.notifier).save(
                        _buildWebDavConfig(config)
                            .copyWith(autoUploadDownloads: v),
                      ),
                ),
              ],
            ),
          ),
          SizedBox(height: 12),

          // 5. Plugin-style Online Sources
          Card(
            child: Column(
              children: [
                ListTile(
                  title: Text(
                    '在线音源管理（插件化）',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  trailing: TextButton.icon(
                    onPressed: _showAddSourceDialog,
                    icon: Icon(Icons.add_rounded, size: 18),
                    label: Text('添加'),
                  ),
                ),
                Divider(height: 1),
                ...sources.map(
                  (src) => SwitchListTile(
                    title: Text(src.name),
                    subtitle: Text(
                      src.searchUrlTemplate,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5),
                    ),
                    value: src.enabled,
                    onChanged: (_) => ref
                        .read(onlineSourcesProvider.notifier)
                        .toggleSource(src.id),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: 12),

          // 6. Cache & Cloud Backup Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.cloud_sync_rounded, color: AppTheme.jadeTeal),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '边听边缓存与 NAS 备份',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'LRU 音频缓存：${_cacheStats.fileCount} 首 · ${_cacheStats.formattedSize}（上限 1 GB）',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppTheme.inkSecondary,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: _cacheStats.fileCount == 0
                            ? null
                            : _clearAudioCache,
                        child: Text('清理缓存'),
                      ),
                    ],
                  ),
                  Text(
                    '将收藏、听歌习惯、歌单与歌词样式备份至 WebDAV（/PeanutBackup），换机或重装一键恢复，不含任何密码。',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.inkSecondary,
                      height: 1.45,
                    ),
                  ),
                  SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _backingUp ? null : _backupToWebDav,
                          icon: Icon(Icons.cloud_upload_outlined, size: 18),
                          label: Text('备份到 NAS'),
                        ),
                      ),
                      SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _backingUp ? null : _restoreFromWebDav,
                          icon: Icon(Icons.cloud_download_outlined, size: 18),
                          label: Text('从 NAS 恢复'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: 12),

          // 7. In-App Direct Updater Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.system_update_rounded,
                        color: AppTheme.cinnabarRed,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '应用内直接更新',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      SizedBox(width: 8),
                      Text(
                        _currentVersion.display,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.inkSecondary,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 6),
                  Text(
                    '无需跳转浏览器或手动去服务器下载，点击检查更新即可在 App 内下载并直接拉起系统安装升级。',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.inkSecondary,
                      height: 1.45,
                    ),
                  ),
                  SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<UpdateSourceType>(
                      segments: const [
                        ButtonSegment(
                          value: UpdateSourceType.github,
                          label: Text('GitHub'),
                        ),
                        ButtonSegment(
                          value: UpdateSourceType.webDav,
                          label: Text('WebDAV'),
                        ),
                        ButtonSegment(
                          value: UpdateSourceType.customUrl,
                          label: Text('自定义'),
                        ),
                      ],
                      selected: {updateConfig.sourceType},
                      onSelectionChanged: (selection) {
                        ref.read(updateConfigProvider.notifier).save(
                              _buildUpdateConfig(updateConfig)
                                  .copyWith(sourceType: selection.first),
                            );
                      },
                    ),
                  ),
                  SizedBox(height: 10),
                  if (updateConfig.sourceType == UpdateSourceType.github)
                    TextField(
                      controller: _updateGithubRepoCtrl,
                      decoration: InputDecoration(
                        labelText: 'GitHub 仓库 (owner/repo)',
                        hintText: 'xaminxan/peanutmusic',
                        helperText: '自动拉取最新 Release 中的 APK 直接安装',
                      ),
                    )
                  else if (updateConfig.sourceType == UpdateSourceType.webDav)
                    TextField(
                      controller: _updateDirCtrl,
                      decoration: InputDecoration(
                        labelText: 'WebDAV 更新目录',
                        hintText: '/Updates',
                        helperText: '在该目录放置 version.json 与 app-release.apk',
                      ),
                    )
                  else
                    TextField(
                      controller: _updateUrlCtrl,
                      decoration: InputDecoration(
                        labelText: '更新清单 version.json 地址',
                        hintText: 'https://example.com/peanut/version.json',
                      ),
                    ),
                  SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed:
                          _checkingUpdate ? null : _checkAndPromptUpdate,
                      icon: _checkingUpdate
                          ? SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Icon(Icons.refresh_rounded),
                      label: Text(_checkingUpdate ? '正在检查新版本...' : '检查并直接更新'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
