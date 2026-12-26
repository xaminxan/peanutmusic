import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

import '../core/models/ai_config.dart';
import '../core/models/playlist.dart';
import '../core/models/track.dart';

class AiCleanedMetadata {
  final String title;
  final String artist;
  final String album;
  final String searchQuery;

  const AiCleanedMetadata({
    required this.title,
    required this.artist,
    required this.album,
    required this.searchQuery,
  });
}

/// 灵枢 AI · 乐律 Skill 引擎（OpenAI 兼容协议）
/// 支持：智能洗名刮削 Skill、歌词双语翻译 Skill、玄学乐评卦象 Skill、WebDAV 排障 Skill
class AiSkillService {
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 60),
    ),
  );

  Future<String> _chat(
    AiConfig config, {
    required String systemPrompt,
    required String userPrompt,
    double temperature = 0.3,
  }) async {
    if (!config.isReady) {
      throw Exception('请先在「设置 → 灵枢 AI」中开启并填写 API Key');
    }
    final resp = await _dio.post<dynamic>(
      '${config.normalizedBaseUrl}/chat/completions',
      options: Options(
        headers: {
          'Authorization': 'Bearer ${config.apiKey.trim()}',
          'Content-Type': 'application/json',
        },
      ),
      data: {
        'model': config.model.trim(),
        'temperature': temperature,
        'messages': [
          {'role': 'system', 'content': systemPrompt},
          {'role': 'user', 'content': userPrompt},
        ],
      },
    );

    final data = resp.data is String
        ? jsonDecode(resp.data as String)
        : resp.data;
    if (data is Map<String, dynamic>) {
      final choices = data['choices'] as List<dynamic>?;
      if (choices != null && choices.isNotEmpty) {
        final msg = (choices.first as Map<String, dynamic>)['message']
            as Map<String, dynamic>?;
        final content = msg?['content']?.toString().trim();
        if (content != null && content.isNotEmpty) {
          return content;
        }
      }
    }
    throw Exception('AI 返回内容为空');
  }

  /// Skill 1: 智能清洗杂乱的 NAS 音乐文件名，输出精准标准元数据与搜索词
  Future<AiCleanedMetadata?> cleanMetadataSkill(
    AiConfig config,
    Track track,
  ) async {
    if (!config.isReady) return null;
    try {
      final raw = await _chat(
        config,
        systemPrompt:
            '你是音乐元数据刮削专家。请根据音频路径和原始文件名，精准识别标准歌名、歌手、专辑名和最适合用于搜索歌词/封面的关键词。'
            '只输出合法 JSON，不要任何解释文字，格式：{"title":"","artist":"","album":"","searchQuery":""}',
        userPrompt: '路径: ${track.remotePath}\n'
            '当前解析歌名: ${track.title}\n'
            '当前解析歌手: ${track.artist}\n'
            '当前目录/专辑: ${track.album}',
        temperature: 0.1,
      );
      final cleaned = raw
          .replaceAll(RegExp(r'^```json\s*'), '')
          .replaceAll(RegExp(r'^```\s*'), '')
          .replaceAll(RegExp(r'\s*```$'), '')
          .trim();
      final map = jsonDecode(cleaned) as Map<String, dynamic>;
      return AiCleanedMetadata(
        title: (map['title'] as String?)?.trim().isNotEmpty == true
            ? (map['title'] as String).trim()
            : track.title,
        artist: (map['artist'] as String?)?.trim().isNotEmpty == true
            ? (map['artist'] as String).trim()
            : track.artist,
        album: (map['album'] as String?)?.trim().isNotEmpty == true
            ? (map['album'] as String).trim()
            : track.album,
        searchQuery: (map['searchQuery'] as String?)?.trim().isNotEmpty == true
            ? (map['searchQuery'] as String).trim()
            : '${track.title} ${track.artist}',
      );
    } catch (_) {
      return null;
    }
  }

  /// Skill 2: 歌词信达雅翻译（保留原 LRC 时间戳，逐行追加中文译文）
  Future<String> translateLyricsSkill(
    AiConfig config,
    String rawLrc,
  ) async {
    final result = await _chat(
      config,
      systemPrompt:
          '你是专业歌词翻译师。请将输入的 LRC 歌词翻译为雅致、贴合意境的中文。\n'
          '规则：\n'
          '1. 严格保留每一行的原始时间戳和原文；\n'
          '2. 在每句外语歌词紧接着的下一行，使用完全相同的时间戳输出中文翻译；\n'
          '3. 如果原歌词本身已是中文，请保持原样不重复翻译；\n'
          '4. 只输出最终 LRC 文本，不要加任何说明或 Markdown 代码块。',
      userPrompt: rawLrc,
      temperature: 0.3,
    );
    return result
        .replaceAll(RegExp(r'^```[a-zA-Z]*\s*'), '')
        .replaceAll(RegExp(r'\s*```$'), '')
        .trim();
  }

  /// Skill 3: 玄学雅韵乐评 / 卦象意境赏析
  Future<String> divineTrackAppreciationSkill(
    AiConfig config,
    Track track,
  ) async {
    return _chat(
      config,
      systemPrompt:
          '你是一位精通音律与东方易理美学的雅士。请用克制、温润、富有宣纸水墨感的文字（120字以内），'
          '为这首曲目给出一个意境卦象（如「风雷益」「水火既济」等）、对应五行气韵，以及一句适合此刻听歌的批注。',
      userPrompt: '曲名：《${track.title}》\n歌者：${track.artist}\n专辑：${track.album}',
      temperature: 0.75,
    );
  }

  /// Skill 4: WebDAV 连接排障助手
  Future<String> diagnoseWebDavErrorSkill(
    AiConfig config, {
    required String serverUrl,
    required String rootPath,
    required String errorMessage,
  }) async {
    return _chat(
      config,
      systemPrompt:
          '你是资深 NAS 与 Nginx/Cloudflare 反向代理排障专家。请针对用户的 WebDAV 连接报错，'
          '给出 3-4 条最核心、可立刻操作的排查步骤，简明扼要。',
      userPrompt:
          '服务器地址: $serverUrl\n音乐目录: $rootPath\n报错信息: $errorMessage',
      temperature: 0.2,
    );
  }

  /// Skill 5: 灵枢智能分卷建单 Skill
  /// 根据已扫描的曲库，分批交由 AI 自动归类生成「古风」「流行」「国语」「经典」等歌单。
  Future<List<SmartPlaylist>> generateSmartPlaylistsSkill(
    AiConfig config,
    List<Track> tracks, {
    String customCategoriesHint = '',
    void Function(String progress)? onProgress,
  }) async {
    if (tracks.isEmpty) {
      throw Exception('曲库为空，请先同步扫描 WebDAV 音乐后再建单');
    }
    if (!config.isReady) {
      throw Exception('请先在「设置 → 灵枢 AI」中启用并填写 API Key');
    }

    const batchSize = 100;
    final totalBatches = (tracks.length / batchSize).ceil();
    final mergedByName = <String, _PlaylistAccumulator>{};

    final hintLine = customCategoriesHint.trim().isNotEmpty
        ? '用户特别希望包含以下分类方向：${customCategoriesHint.trim()}。'
        : '请优先按曲风与语种划分为常见雅致分类（如：古风雅韵、华语流行、国语经典、粤语金曲、民谣轻音、欧美日韩、纯音器乐等，仅保留曲库中实际有歌的分类，4到8个为宜）。';

    for (var batchIdx = 0; batchIdx < totalBatches; batchIdx++) {
      final start = batchIdx * batchSize;
      final end = (start + batchSize).clamp(0, tracks.length);
      final slice = tracks.sublist(start, end);

      onProgress?.call(
        '灵枢 AI 正在研读曲目并分卷（第 ${batchIdx + 1}/$totalBatches 批，共 ${tracks.length} 曲）...',
      );

      final existingNames = mergedByName.keys.toList();
      final existingHint = existingNames.isEmpty
          ? ''
          : '前面批次已创建的歌单名有：${existingNames.join("、")}，同类歌曲请尽量复用这些歌单名以自动合并。';

      final catalogBuffer = StringBuffer();
      for (var i = 0; i < slice.length; i++) {
        final t = slice[i];
        catalogBuffer.writeln('$i|${t.title}|${t.artist}|${t.album}');
      }

      final raw = await _chat(
        config,
        systemPrompt:
            '你是一位精通音乐分类与东方美学的乐律策展人。请将用户提供的歌曲列表（每行格式：序号|歌名|歌手|专辑）自动归纳为多个歌单。\n'
            '$hintLine\n'
            '$existingHint\n'
            '规则：\n'
            '1. 一首歌可以归入 1~2 个最贴切的歌单，尽量让每首歌都有归属；\n'
            '2. 歌单名称简洁有质感（2~6个字，如「古风雅韵」「国语经典」「华语流行」）；\n'
            '3. 为每个歌单配一个 2~4 字的玄学/意境标签（moodTag，如「清风」「怀旧」「红尘」「竹林」）和一句简短寄语（description，25字以内）；\n'
            '4. 只输出严格合法的 JSON 数组，不要任何 Markdown 围栏或多余说明：\n'
            '[{"name":"古风雅韵","moodTag":"竹林听雨","description":"古韵悠长，一曲入画","indices":[0,3,5]}]',
        userPrompt: catalogBuffer.toString(),
        temperature: 0.25,
      );

      final parsedList = _parsePlaylistJsonArray(raw);
      for (final item in parsedList) {
        final name = (item['name'] ?? '').toString().trim();
        if (name.isEmpty) continue;
        final desc = (item['description'] ?? '').toString().trim();
        final tag = (item['moodTag'] ?? '雅集').toString().trim();
        final rawIndices = item['indices'] as List<dynamic>? ?? const [];

        final acc = mergedByName.putIfAbsent(
          name,
          () => _PlaylistAccumulator(
            name: name,
            description: desc,
            moodTag: tag.isEmpty ? '雅集' : tag,
          ),
        );
        if (acc.description.isEmpty && desc.isNotEmpty) {
          acc.description = desc;
        }
        for (final idxVal in rawIndices) {
          final idx = idxVal is int ? idxVal : int.tryParse(idxVal.toString());
          if (idx != null && idx >= 0 && idx < slice.length) {
            acc.trackIds.add(slice[idx].id);
          }
        }
      }
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final result = mergedByName.values
        .where((e) => e.trackIds.isNotEmpty)
        .map((e) {
          final id = md5.convert(utf8.encode('ai_pl_${e.name}')).toString();
          return SmartPlaylist(
            id: id,
            name: e.name,
            description: e.description.isEmpty
                ? '灵枢 AI 自动归类收录 ${e.trackIds.length} 曲'
                : e.description,
            moodTag: e.moodTag,
            trackIds: e.trackIds.toList(),
            isAiGenerated: true,
            updatedAt: now,
          );
        })
        .toList()
      ..sort((a, b) => b.trackIds.length.compareTo(a.trackIds.length));

    if (result.isEmpty) {
      throw Exception('AI 未能解析出有效歌单，请稍后重试或检查模型响应');
    }
    return result;
  }

  List<Map<String, dynamic>> _parsePlaylistJsonArray(String raw) {
    var cleaned = raw
        .replaceAll(RegExp(r'^```json\s*', multiLine: true), '')
        .replaceAll(RegExp(r'^```\s*', multiLine: true), '')
        .replaceAll(RegExp(r'\s*```$', multiLine: true), '')
        .trim();
    final startIdx = cleaned.indexOf('[');
    final endIdx = cleaned.lastIndexOf(']');
    if (startIdx >= 0 && endIdx > startIdx) {
      cleaned = cleaned.substring(startIdx, endIdx + 1);
    }
    final decoded = jsonDecode(cleaned);
    if (decoded is List) {
      return decoded.whereType<Map<String, dynamic>>().toList();
    }
    return const [];
  }
}

class _PlaylistAccumulator {
  final String name;
  String description;
  final String moodTag;
  final Set<String> trackIds = {};

  _PlaylistAccumulator({
    required this.name,
    required this.description,
    required this.moodTag,
  });
}
