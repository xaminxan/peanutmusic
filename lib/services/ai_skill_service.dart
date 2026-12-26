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

class AiCuratedQueue {
  final String title;
  final String intro;
  final List<Track> tracks;

  const AiCuratedQueue({
    required this.title,
    required this.intro,
    required this.tracks,
  });
}

/// 灵枢 AI · 乐律 Skill 引擎（OpenAI 兼容协议）
/// 支持：智能洗名刮削 Skill、歌词双语翻译 Skill、玄学乐评卦象 Skill、WebDAV 排障 Skill、智能分卷建单 Skill
/// 内置 429 限流指数退避重试、单批容错与清晰中文错误提示。
class AiSkillService {
  static const int maxRetries = 3;

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 120),
      validateStatus: (_) => true,
    ),
  );

  /// Parse Retry-After header (seconds) with sane bounds [1, 30].
  static int? parseRetryAfterSeconds(String? headerVal) {
    if (headerVal == null || headerVal.trim().isEmpty) return null;
    final secs = int.tryParse(headerVal.trim());
    if (secs != null && secs > 0) {
      return secs.clamp(1, 30);
    }
    return null;
  }

  /// Convert HTTP status + optional API error message into clear Chinese guidance.
  static String formatHttpError(int statusCode, String? serverMsg) {
    final detail =
        (serverMsg != null && serverMsg.trim().isNotEmpty) ? '（${serverMsg.trim()}）' : '';
    switch (statusCode) {
      case 401:
        return 'API Key 无效或已过期（HTTP 401）$detail，请检查「设置 → 灵枢 AI」';
      case 402:
        return 'API 账户余额不足（HTTP 402）$detail，请先充值后再试';
      case 403:
        return '当前 API Key 无权访问该模型（HTTP 403）$detail';
      case 404:
        return '模型名称或 API Base URL 不存在（HTTP 404）$detail';
      case 429:
        return '触发 API 每分钟限流（HTTP 429）$detail，已自动重试仍受限，请稍等片刻再试';
      case 500:
      case 502:
      case 503:
      case 504:
        return 'AI 服务端暂时繁忙或不可用（HTTP $statusCode）$detail，请稍后重试';
      default:
        return 'AI 请求失败（HTTP $statusCode）$detail';
    }
  }

  static String? _extractServerErrorMessage(dynamic rawData) {
    try {
      final data = rawData is String ? jsonDecode(rawData) : rawData;
      if (data is Map<String, dynamic>) {
        final err = data['error'];
        if (err is Map<String, dynamic> && err['message'] != null) {
          return err['message'].toString();
        }
        if (data['message'] != null) {
          return data['message'].toString();
        }
      }
    } catch (_) {}
    return null;
  }

  static bool _isRetryableStatus(int code) =>
      code == 429 || code == 500 || code == 502 || code == 503 || code == 504;

  static bool _isRetryableDioError(DioException e) =>
      e.type == DioExceptionType.connectionTimeout ||
      e.type == DioExceptionType.sendTimeout ||
      e.type == DioExceptionType.receiveTimeout ||
      e.type == DioExceptionType.connectionError;

  Future<String> _chat(
    AiConfig config, {
    required String systemPrompt,
    required String userPrompt,
    double temperature = 0.3,
    void Function(String status)? onStatus,
  }) async {
    if (!config.isReady) {
      throw Exception('请先在「设置 → 灵枢 AI」中开启并填写 API Key');
    }

    Exception? lastError;

    for (var attempt = 0; attempt <= maxRetries; attempt++) {
      try {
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

        final statusCode = resp.statusCode ?? 0;
        if (statusCode == 200) {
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

        final serverMsg = _extractServerErrorMessage(resp.data);
        lastError = Exception(formatHttpError(statusCode, serverMsg));

        if (_isRetryableStatus(statusCode) && attempt < maxRetries) {
          final retryAfter =
              parseRetryAfterSeconds(resp.headers.value('retry-after'));
          final waitSecs = retryAfter ?? (3 * (1 << attempt)); // 3s, 6s, 12s
          final reason = statusCode == 429 ? '触发每分钟限流' : '服务端繁忙($statusCode)';
          onStatus?.call(
            '$reason，等待 ${waitSecs}s 后自动重试（第 ${attempt + 1}/$maxRetries 次）...',
          );
          await Future<void>.delayed(Duration(seconds: waitSecs));
          continue;
        }
        throw lastError;
      } on DioException catch (e) {
        final isTimeout = e.type == DioExceptionType.connectionTimeout ||
            e.type == DioExceptionType.receiveTimeout ||
            e.type == DioExceptionType.sendTimeout;
        lastError = Exception(
          isTimeout ? 'AI 响应超时，请稍后重试或切换更快的模型' : '网络请求异常：${e.message ?? e.type}',
        );
        if (_isRetryableDioError(e) && attempt < maxRetries) {
          final waitSecs = 3 * (1 << attempt);
          onStatus?.call(
            '${isTimeout ? "响应超时" : "网络波动"}，等待 ${waitSecs}s 后自动重试（第 ${attempt + 1}/$maxRetries 次）...',
          );
          await Future<void>.delayed(Duration(seconds: waitSecs));
          continue;
        }
        throw lastError;
      }
    }

    throw lastError ?? Exception('AI 调用失败，请稍后重试');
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

  /// Skill 5: 灵枢智能分卷建单 Skill（宁缺毋滥精选版）
  /// 不强求归类全部几千首歌，每个分类最多精选 [maxTracksPerPlaylist]（默认 100）首最经典/最贴切的曲目，
  /// 宁可漏选，绝不把不相关的歌曲硬塞进分类。
  Future<List<SmartPlaylist>> generateSmartPlaylistsSkill(
    AiConfig config,
    List<Track> tracks, {
    String customCategoriesHint = '',
    int maxTracksPerPlaylist = 100,
    int maxScanTracks = 400,
    void Function(String progress)? onProgress,
  }) async {
    if (tracks.isEmpty) {
      throw Exception('曲库为空，请先同步扫描 WebDAV 音乐后再建单');
    }
    if (!config.isReady) {
      throw Exception('请先在「设置 → 灵枢 AI」中启用并填写 API Key');
    }

    final workingTracks = _sampleCandidates(tracks, limit: maxScanTracks);
    const batchSize = 40;
    final totalBatches = (workingTracks.length / batchSize).ceil();
    final mergedByName = <String, _PlaylistAccumulator>{};
    Object? lastBatchError;
    var failedBatches = 0;

    final hintLine = customCategoriesHint.trim().isNotEmpty
        ? '用户特别希望包含以下分类方向：${customCategoriesHint.trim()}。'
        : '请优先按曲风与语种划分为常见雅致分类（如：古风雅韵、华语流行、国语经典、粤语金曲、民谣轻音、欧美日韩、纯音器乐等，仅保留曲库中真正有高匹配度代表作的分类，4到8个为宜）。';

    for (var batchIdx = 0; batchIdx < totalBatches; batchIdx++) {
      // Early stop if we already have curated playlists and all reached the cap
      if (mergedByName.length >= 3 &&
          mergedByName.values
              .every((acc) => acc.trackIds.length >= maxTracksPerPlaylist)) {
        onProgress?.call('各分类已收齐精选上限（每类最多 $maxTracksPerPlaylist 首），提前完成！');
        break;
      }

      if (batchIdx > 0) {
        // Gentle pacing between batches to avoid hitting RPM/TPM rate limits
        await Future<void>.delayed(const Duration(milliseconds: 1500));
      }

      final start = batchIdx * batchSize;
      final end = (start + batchSize).clamp(0, workingTracks.length);
      final slice = workingTracks.sublist(start, end);

      final batchLabel =
          '第 ${batchIdx + 1}/$totalBatches 批（精选抽样 ${workingTracks.length}/${tracks.length} 曲）';
      onProgress?.call('灵枢 AI 正在精选分卷：$batchLabel...');

      final existingNames = mergedByName.keys.toList();
      final existingHint = existingNames.isEmpty
          ? ''
          : '前面批次已创建的歌单名有：${existingNames.join("、")}，同类精品请优先复用这些歌单名以合并（已满 $maxTracksPerPlaylist 首的分类可不再追加）。';

      final catalogBuffer = StringBuffer();
      for (var i = 0; i < slice.length; i++) {
        final t = slice[i];
        catalogBuffer.writeln('$i|${t.title}|${t.artist}|${t.album}');
      }

      try {
        final raw = await _chat(
          config,
          systemPrompt:
              '你是一位极其严谨的音乐策展人。请从候选歌曲列表（每行格式：序号|歌名|歌手|专辑）中，按【宁缺毋滥、精准优先】原则挑选真正经典且高度贴合的歌曲归入对应歌单。\n'
              '$hintLine\n'
              '$existingHint\n'
              '严格规则：\n'
              '1. 宁可漏选，绝不要把风格不符、冷门杂音或拿不准的歌曲硬塞进不相关的分类！不符合任何分类的歌曲请直接跳过；\n'
              '2. 例如「经典」只选真正公认的经典代表作，「古风」只选纯正古风/国风曲目，每个分类最终最多保留 $maxTracksPerPlaylist 首精选；\n'
              '3. 歌单名称简洁有质感（2~6个字，如「古风雅韵」「国语经典」「华语流行」）；\n'
              '4. 为每个歌单配一个 2~4 字的意境标签（moodTag）和一句简短寄语（description，25字以内）；\n'
              '5. 只输出严格合法的 JSON 数组，不要任何 Markdown 围栏或多余说明：\n'
              '[{"name":"国语经典","moodTag":"岁月留声","description":"百听不厌的华语时代金曲","indices":[0,3,5]}]',
          userPrompt: catalogBuffer.toString(),
          temperature: 0.2,
          onStatus: (status) => onProgress?.call('$batchLabel：$status'),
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
            if (acc.trackIds.length >= maxTracksPerPlaylist) break;
            final idx =
                idxVal is int ? idxVal : int.tryParse(idxVal.toString());
            if (idx != null && idx >= 0 && idx < slice.length) {
              acc.trackIds.add(slice[idx].id);
            }
          }
        }
      } catch (e) {
        failedBatches++;
        lastBatchError = e;
        onProgress?.call('$batchLabel 失败，已保留已完成精选并继续下一批...');
      }
    }

    final now = DateTime.now().millisecondsSinceEpoch;
    final result = mergedByName.values
        .where((e) => e.trackIds.isNotEmpty)
        .map((e) {
          final cappedIds = e.trackIds.take(maxTracksPerPlaylist).toList();
          final id = md5.convert(utf8.encode('ai_pl_${e.name}')).toString();
          return SmartPlaylist(
            id: id,
            name: e.name,
            description: e.description.isEmpty
                ? '灵枢 AI 严选收录 ${cappedIds.length} 首代表作'
                : e.description,
            moodTag: e.moodTag,
            trackIds: cappedIds,
            isAiGenerated: true,
            updatedAt: now,
          );
        })
        .toList()
      ..sort((a, b) => b.trackIds.length.compareTo(a.trackIds.length));

    if (result.isEmpty) {
      if (lastBatchError != null) {
        throw lastBatchError;
      }
      throw Exception('AI 未能解析出有效歌单，请稍后重试或检查模型响应');
    }
    if (failedBatches > 0) {
      onProgress?.call(
        '已完成精选建单（其中 $failedBatches/$totalBatches 批因限流/异常跳过，其余已保留）',
      );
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

  /// Parse JSON object {"title": ..., "intro": ..., "indices": [...]} from AI response.
  static Map<String, dynamic> parseCuratedJson(String raw) {
    var cleaned = raw
        .replaceAll(RegExp(r'^```json\s*', multiLine: true), '')
        .replaceAll(RegExp(r'^```\s*', multiLine: true), '')
        .replaceAll(RegExp(r'\s*```$', multiLine: true), '')
        .trim();
    final startIdx = cleaned.indexOf('{');
    final endIdx = cleaned.lastIndexOf('}');
    if (startIdx >= 0 && endIdx > startIdx) {
      cleaned = cleaned.substring(startIdx, endIdx + 1);
    }
    final decoded = jsonDecode(cleaned);
    if (decoded is Map<String, dynamic>) {
      return decoded;
    }
    return const {};
  }

  List<Track> _sampleCandidates(List<Track> all, {int limit = 160}) {
    if (all.length <= limit) return all;
    final picked = <Track>[];
    final seen = <String>{};

    // 1. Prioritize frequently played & favorite tracks first (up to 1/3 of limit)
    final priorityCap = (limit / 3).floor();
    final engaged = all.where((t) => t.playCount > 0 || t.isFavorite).toList()
      ..sort((a, b) {
        final scoreA = a.playCount * 3 + (a.isFavorite ? 5 : 0);
        final scoreB = b.playCount * 3 + (b.isFavorite ? 5 : 0);
        return scoreB.compareTo(scoreA);
      });
    for (final t in engaged) {
      if (picked.length >= priorityCap) break;
      if (seen.add(t.id)) picked.add(t);
    }

    // 2. Evenly sample across the rest of the library
    final remaining = all.where((t) => !seen.contains(t.id)).toList();
    final slots = limit - picked.length;
    if (slots > 0 && remaining.isNotEmpty) {
      final step = remaining.length / slots;
      for (var i = 0; i < slots; i++) {
        final idx = (i * step).floor().clamp(0, remaining.length - 1);
        final t = remaining[idx];
        if (seen.add(t.id)) {
          picked.add(t);
        }
      }
    }
    return picked;
  }

  /// Skill 8: 个人常听习惯同类歌单
  /// 基于用户的播放次数与收藏记录，精准提炼听歌偏好，从曲库中精选最多 [maxTracks] 首最合胃口的同类歌曲。
  Future<SmartPlaylist> generateHabitTastePlaylistSkill(
    AiConfig config,
    List<Track> allTracks, {
    int maxTracks = 80,
    void Function(String progress)? onProgress,
  }) async {
    if (allTracks.isEmpty) {
      throw Exception('曲库为空，请先同步扫描 WebDAV 音乐');
    }
    if (!config.isReady) {
      throw Exception('请先在「设置 → 灵枢 AI」中启用并填写 API Key');
    }

    final habitSeeds = allTracks
        .where((t) => t.playCount > 0 || t.isFavorite)
        .toList()
      ..sort((a, b) {
        final scoreA = a.playCount * 3 + (a.isFavorite ? 5 : 0);
        final scoreB = b.playCount * 3 + (b.isFavorite ? 5 : 0);
        if (scoreB != scoreA) return scoreB.compareTo(scoreA);
        return b.lastPlayedAt.compareTo(a.lastPlayedAt);
      });

    if (habitSeeds.isEmpty) {
      throw Exception('暂未记录到你的常听或收藏习惯，先听几首或收藏几首喜欢的歌再来试试吧');
    }

    final topSeeds = habitSeeds.take(20).toList();
    final seedSummary = StringBuffer();
    for (final t in topSeeds) {
      final tag = [
        if (t.playCount > 0) '听过${t.playCount}次',
        if (t.isFavorite) '已收藏',
      ].join('·');
      seedSummary.writeln('- ${t.title} | ${t.artist} | ${t.album} ($tag)');
    }

    // Sample up to 240 candidate tracks across library (in 3 batches of 80 or 4 of 60)
    final candidates = _sampleCandidates(allTracks, limit: 240);
    const batchSize = 60;
    final totalBatches = (candidates.length / batchSize).ceil();
    final selectedIds = <String>{
      // Always include top 10 most-played/favorited seeds first
      ...topSeeds.take(10).map((t) => t.id),
    };
    var playlistTitle = '私藏知音 · 常听同韵';
    var playlistIntro = '根据你的常听与收藏偏好精准严选';
    var moodTag = '知音';

    for (var b = 0; b < totalBatches; b++) {
      if (selectedIds.length >= maxTracks) break;
      if (b > 0) {
        await Future<void>.delayed(const Duration(milliseconds: 1200));
      }
      final start = b * batchSize;
      final end = (start + batchSize).clamp(0, candidates.length);
      final slice = candidates.sublist(start, end);

      onProgress?.call('正在按你的常听口味精准挑歌（第 ${b + 1}/$totalBatches 批）...');

      final catalog = StringBuffer();
      for (var i = 0; i < slice.length; i++) {
        final t = slice[i];
        catalog.writeln('$i|${t.title}|${t.artist}|${t.album}');
      }

      try {
        final raw = await _chat(
          config,
          systemPrompt:
              '你是懂用户品味的私人音乐策展人。请根据用户「最常听/收藏的歌曲画像」，从候选曲库（格式：序号|歌名|歌手|专辑）中【严格挑选】与用户口味高度一致的同类歌曲。\n'
              '规则：\n'
              '1. 宁缺毋滥：只选在曲风、年代、歌手气质或情绪上与用户常听偏好高度吻合的歌曲，不相关的直接跳过；\n'
              '2. 给这份私人偏好歌单起一个雅致贴切的名字（title，4~8字）、2~4字标签（moodTag）和一句品味总结（intro，30字以内）；\n'
              '3. 只输出严格合法 JSON 对象：\n'
              '{"title":"私藏知音","moodTag":"知音","intro":"偏爱深情华语与温润国风","indices":[1,4,8]}',
          userPrompt:
              '【我的常听与收藏画像】\n${seedSummary.toString()}\n【候选曲库】\n${catalog.toString()}',
          temperature: 0.25,
          onStatus: (s) => onProgress?.call('第 ${b + 1}/$totalBatches 批：$s'),
        );

        final map = parseCuratedJson(raw);
        if (b == 0) {
          final t = (map['title'] ?? '').toString().trim();
          final intro = (map['intro'] ?? '').toString().trim();
          final tag = (map['moodTag'] ?? '').toString().trim();
          if (t.isNotEmpty) playlistTitle = t;
          if (intro.isNotEmpty) playlistIntro = intro;
          if (tag.isNotEmpty) moodTag = tag;
        }
        final rawIndices = map['indices'] as List<dynamic>? ?? const [];
        for (final v in rawIndices) {
          if (selectedIds.length >= maxTracks) break;
          final idx = v is int ? v : int.tryParse(v.toString());
          if (idx != null && idx >= 0 && idx < slice.length) {
            selectedIds.add(slice[idx].id);
          }
        }
      } catch (_) {
        // Continue to next batch so already-matched tracks are preserved
      }
    }

    return SmartPlaylist(
      id: 'ai_habit_taste_playlist',
      name: playlistTitle,
      description: playlistIntro,
      moodTag: moodTag,
      trackIds: selectedIds.take(maxTracks).toList(),
      isAiGenerated: true,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
  }

  /// Skill 6: 一句话场景点歌 / 灵枢 DJ
  /// 根据用户输入的心情或场景，从本地 NAS 曲库中挑选最贴合的曲目队列。
  Future<AiCuratedQueue> curateMoodQueueSkill(
    AiConfig config,
    List<Track> library,
    String moodPrompt, {
    int maxTracks = 20,
    void Function(String status)? onStatus,
  }) async {
    if (library.isEmpty) {
      throw Exception('曲库为空，请先同步扫描 WebDAV 音乐');
    }
    if (moodPrompt.trim().isEmpty) {
      throw Exception('请先输入你想听的心情或场景');
    }

    final candidates = _sampleCandidates(library, limit: 160);
    final catalogBuffer = StringBuffer();
    for (var i = 0; i < candidates.length; i++) {
      final t = candidates[i];
      catalogBuffer.writeln('$i|${t.title}|${t.artist}|${t.album}');
    }

    final raw = await _chat(
      config,
      systemPrompt:
          '你是温润雅致的私人音乐 DJ。请根据用户描述的场景或心情，从候选曲库（格式：序号|歌名|歌手|专辑）中挑选最契合的 8~$maxTracks 首歌曲，并按适合聆听的起承转合顺序排列。\n'
          '只输出严格合法的 JSON 对象，不要任何 Markdown 围栏或多余说明：\n'
          '{"title":"雨夜清听","intro":"一句话温润寄语（35字以内）","indices":[3,12,0]}',
      userPrompt: '用户点歌需求：${moodPrompt.trim()}\n\n候选曲库：\n${catalogBuffer.toString()}',
      temperature: 0.45,
      onStatus: onStatus,
    );

    final map = parseCuratedJson(raw);
    final rawIndices = map['indices'] as List<dynamic>? ?? const [];
    final picked = <Track>[];
    final seen = <String>{};
    for (final v in rawIndices) {
      final idx = v is int ? v : int.tryParse(v.toString());
      if (idx != null && idx >= 0 && idx < candidates.length) {
        final t = candidates[idx];
        if (seen.add(t.id)) picked.add(t);
      }
    }

    if (picked.isEmpty) {
      throw Exception('未能在曲库中匹配到合适曲目，请换个描述试试');
    }

    return AiCuratedQueue(
      title: (map['title'] ?? '灵枢点歌').toString().trim(),
      intro: (map['intro'] ?? '已为你从曲库中择选 ${picked.length} 首契合曲目').toString().trim(),
      tracks: picked,
    );
  }

  /// Skill 7: 同韵续播 / 相似曲推荐
  /// 根据当前播放曲目的曲风、年代、语种与情绪，从曲库中挑选最搭的接续曲目。
  Future<AiCuratedQueue> recommendSimilarTracksSkill(
    AiConfig config,
    Track seed,
    List<Track> library, {
    int count = 10,
    void Function(String status)? onStatus,
  }) async {
    final pool = library.where((t) => t.id != seed.id).toList();
    if (pool.isEmpty) {
      throw Exception('曲库中暂无其他曲目可供同韵推荐');
    }

    final candidates = _sampleCandidates(pool, limit: 160);
    final catalogBuffer = StringBuffer();
    for (var i = 0; i < candidates.length; i++) {
      final t = candidates[i];
      catalogBuffer.writeln('$i|${t.title}|${t.artist}|${t.album}');
    }

    final raw = await _chat(
      config,
      systemPrompt:
          '你是精通乐律与听感衔接的音乐策展人。请根据当前正在播放的基准歌曲，从候选曲库（格式：序号|歌名|歌手|专辑）中挑选 $count 首在曲风、年代、情绪或语种上最顺滑衔接的歌曲。\n'
          '只输出严格合法的 JSON 对象，不要任何 Markdown 围栏或多余说明：\n'
          '{"title":"同韵续播","intro":"一句话说明推荐逻辑与气韵（35字以内）","indices":[5,1,9]}',
      userPrompt:
          '当前播放：《${seed.title}》 - ${seed.artist}（专辑：${seed.album}）\n\n候选曲库：\n${catalogBuffer.toString()}',
      temperature: 0.35,
      onStatus: onStatus,
    );

    final map = parseCuratedJson(raw);
    final rawIndices = map['indices'] as List<dynamic>? ?? const [];
    final picked = <Track>[];
    final seen = <String>{};
    for (final v in rawIndices) {
      final idx = v is int ? v : int.tryParse(v.toString());
      if (idx != null && idx >= 0 && idx < candidates.length) {
        final t = candidates[idx];
        if (seen.add(t.id)) picked.add(t);
      }
    }

    if (picked.isEmpty) {
      throw Exception('未能从曲库中匹配到相似曲目，请稍后重试');
    }

    return AiCuratedQueue(
      title: (map['title'] ?? '同韵续播 · ${seed.title}').toString().trim(),
      intro: (map['intro'] ?? '已为你择选 ${picked.length} 首气韵相投的曲目').toString().trim(),
      tracks: picked,
    );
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
