import 'dart:convert';

class TtsProviderOption {
  final String id;
  final String label;

  const TtsProviderOption({required this.id, required this.label});

  static const List<TtsProviderOption> all = [
    TtsProviderOption(id: 'google', label: 'Google Cloud TTS'),
  ];

  static String labelOf(String id) {
    for (final o in all) {
      if (o.id == id) return o.label;
    }
    return id.toUpperCase();
  }
}

class TtsProviderEntry {
  final String id;
  final String name;
  final String provider; // 'google' (extensible for future providers)
  final bool enabled;
  final String apiKey;
  final String model;
  final String voice;
  final String endpoint;

  const TtsProviderEntry({
    required this.id,
    required this.name,
    required this.provider,
    this.enabled = true,
    required this.apiKey,
    this.model = 'wavenet',
    this.voice = '',
    this.endpoint = '',
  });

  TtsProviderEntry copyWith({
    String? id,
    String? name,
    String? provider,
    bool? enabled,
    String? apiKey,
    String? model,
    String? voice,
    String? endpoint,
  }) {
    return TtsProviderEntry(
      id: id ?? this.id,
      name: name ?? this.name,
      provider: provider ?? this.provider,
      enabled: enabled ?? this.enabled,
      apiKey: apiKey ?? this.apiKey,
      model: model ?? this.model,
      voice: voice ?? this.voice,
      endpoint: endpoint ?? this.endpoint,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'provider': provider,
        'enabled': enabled,
        'api_key': apiKey,
        'model': model,
        'voice': voice,
        'endpoint': endpoint,
      };

  factory TtsProviderEntry.fromJson(Map<String, dynamic> json) {
    return TtsProviderEntry(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      provider: (json['provider'] ?? 'google').toString(),
      enabled: json['enabled'] != false,
      apiKey: (json['api_key'] ?? json['apiKey'] ?? '').toString(),
      model: (json['model'] ?? 'wavenet').toString(),
      voice: (json['voice'] ?? '').toString(),
      endpoint: (json['endpoint'] ?? '').toString(),
    );
  }

  static String encodeList(List<TtsProviderEntry> list) =>
      jsonEncode(list.map((e) => e.toJson()).toList());

  static List<TtsProviderEntry> decodeList(String raw) {
    if (raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((m) => TtsProviderEntry.fromJson(m.cast<String, dynamic>()))
          .where((e) => e.id.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }
}
