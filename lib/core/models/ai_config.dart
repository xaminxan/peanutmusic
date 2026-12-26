class AiConfig {
  final bool enabled;
  final String baseUrl;
  final String apiKey;
  final String model;
  final bool useAiForScraping;
  final bool autoTranslateForeignLyrics;

  const AiConfig({
    this.enabled = false,
    this.baseUrl = 'https://api.deepseek.com/v1',
    this.apiKey = '',
    this.model = 'deepseek-chat',
    this.useAiForScraping = true,
    this.autoTranslateForeignLyrics = false,
  });

  bool get isReady =>
      enabled && baseUrl.trim().isNotEmpty && apiKey.trim().isNotEmpty;

  String get normalizedBaseUrl {
    var url = baseUrl.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  AiConfig copyWith({
    bool? enabled,
    String? baseUrl,
    String? apiKey,
    String? model,
    bool? useAiForScraping,
    bool? autoTranslateForeignLyrics,
  }) {
    return AiConfig(
      enabled: enabled ?? this.enabled,
      baseUrl: baseUrl ?? this.baseUrl,
      apiKey: apiKey ?? this.apiKey,
      model: model ?? this.model,
      useAiForScraping: useAiForScraping ?? this.useAiForScraping,
      autoTranslateForeignLyrics:
          autoTranslateForeignLyrics ?? this.autoTranslateForeignLyrics,
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'baseUrl': baseUrl,
        'apiKey': apiKey,
        'model': model,
        'useAiForScraping': useAiForScraping,
        'autoTranslateForeignLyrics': autoTranslateForeignLyrics,
      };

  factory AiConfig.fromJson(Map<String, dynamic> json) => AiConfig(
        enabled: json['enabled'] as bool? ?? false,
        baseUrl: json['baseUrl'] as String? ?? 'https://api.deepseek.com/v1',
        apiKey: json['apiKey'] as String? ?? '',
        model: json['model'] as String? ?? 'deepseek-chat',
        useAiForScraping: json['useAiForScraping'] as bool? ?? true,
        autoTranslateForeignLyrics:
            json['autoTranslateForeignLyrics'] as bool? ?? false,
      );
}
