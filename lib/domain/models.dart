class Wordbook {
  final String id;
  final String langCode;
  final String category;
  final String title;
  final String subtitle;
  final String description;
  final String coverAsset;
  final String accentHex;
  final String levelTag;
  final int wordCount;
  final int masteredCount;
  final int dueCount;
  final int sortOrder;
  final bool isVirtual;

  const Wordbook({
    required this.id,
    this.langCode = 'en',
    required this.category,
    required this.title,
    required this.subtitle,
    required this.description,
    required this.coverAsset,
    required this.accentHex,
    required this.levelTag,
    required this.wordCount,
    this.masteredCount = 0,
    this.dueCount = 0,
    this.sortOrder = 0,
    this.isVirtual = false,
  });

  double get progress => wordCount <= 0 ? 0 : (masteredCount / wordCount).clamp(0.0, 1.0);
}

class ExampleSentence {
  final String sentence;
  final String translationZh;
  final String sourceTag;

  const ExampleSentence({
    required this.sentence,
    required this.translationZh,
    this.sourceTag = '',
  });
}

class RelatedWord {
  final String term;
  final String relationType; // synonym | antonym | similar_form | collocation | derived
  final String noteZh;

  const RelatedWord({
    required this.term,
    required this.relationType,
    required this.noteZh,
  });

  String get relationLabel {
    switch (relationType) {
      case 'base':
        return '原词';
      case 'synonym':
        return '近义';
      case 'antonym':
        return '反义';
      case 'similar_form':
        return '形近';
      case 'collocation':
        return '搭配';
      case 'derived':
        return '派生';
      default:
        return '相关';
    }
  }
}

class WordEntry {
  final String id;
  final String langCode;
  final String contentType; // word | slang | sentence | video (future ready)
  final String headword;
  final String phoneticUk;
  final String phoneticUs;
  final String partOfSpeech;
  final String meaningZh;
  final String definitionEn;
  final int frequencyRank;
  final List<String> tags;
  final List<ExampleSentence> examples;
  final List<RelatedWord> relatedWords;
  final FsrsCard? card;

  const WordEntry({
    required this.id,
    this.langCode = 'en',
    this.contentType = 'word',
    required this.headword,
    required this.phoneticUk,
    required this.phoneticUs,
    required this.partOfSpeech,
    required this.meaningZh,
    required this.definitionEn,
    this.frequencyRank = 0,
    this.tags = const [],
    this.examples = const [],
    this.relatedWords = const [],
    this.card,
  });

  WordEntry copyWithCard(FsrsCard? nextCard) {
    return WordEntry(
      id: id,
      langCode: langCode,
      contentType: contentType,
      headword: headword,
      phoneticUk: phoneticUk,
      phoneticUs: phoneticUs,
      partOfSpeech: partOfSpeech,
      meaningZh: meaningZh,
      definitionEn: definitionEn,
      frequencyRank: frequencyRank,
      tags: tags,
      examples: examples,
      relatedWords: relatedWords,
      card: nextCard,
    );
  }
}

enum FsrsState { newCard, learning, review, relearning }

class FsrsCard {
  final String wordId;
  final double stability;
  final double difficulty;
  final int elapsedDays;
  final int scheduledDays;
  final int reps;
  final int lapses;
  final FsrsState state;
  final DateTime dueAt;
  final DateTime? lastReviewedAt;

  const FsrsCard({
    required this.wordId,
    this.stability = 0,
    this.difficulty = 0,
    this.elapsedDays = 0,
    this.scheduledDays = 0,
    this.reps = 0,
    this.lapses = 0,
    this.state = FsrsState.newCard,
    required this.dueAt,
    this.lastReviewedAt,
  });

  factory FsrsCard.initial(String wordId) => FsrsCard(
        wordId: wordId,
        dueAt: DateTime.now().toUtc(),
      );

  bool get isMastered => state == FsrsState.review && scheduledDays >= 7;
  bool get isDue => !dueAt.isAfter(DateTime.now().toUtc());

  String get stateKey {
    switch (state) {
      case FsrsState.newCard:
        return 'new';
      case FsrsState.learning:
        return 'learning';
      case FsrsState.review:
        return 'review';
      case FsrsState.relearning:
        return 'relearning';
    }
  }

  static FsrsState stateFromKey(String key) {
    switch (key) {
      case 'learning':
        return FsrsState.learning;
      case 'review':
        return FsrsState.review;
      case 'relearning':
        return FsrsState.relearning;
      default:
        return FsrsState.newCard;
    }
  }
}

class AccentOption {
  final String id;
  final String label;
  final String nativeLabel;
  final String flag;
  final String locale;
  final double pitch;
  final double rateOffset;
  final String note;

  const AccentOption({
    required this.id,
    required this.label,
    required this.nativeLabel,
    required this.flag,
    required this.locale,
    this.pitch = 1.0,
    this.rateOffset = 0.0,
    this.note = '',
  });

  static const String defaultAccentId = 'en-GB';

  static const List<AccentOption> all = [
    // English-speaking regions only, most commonly used first
    AccentOption(
      id: 'en-GB',
      label: '英格兰',
      nativeLabel: 'United Kingdom',
      flag: '🇬🇧',
      locale: 'en-GB',
      note: '默认发音',
    ),
    AccentOption(
      id: 'en-US',
      label: '美国',
      nativeLabel: 'United States',
      flag: '🇺🇸',
      locale: 'en-US',
    ),
    AccentOption(
      id: 'en-AU',
      label: '澳大利亚',
      nativeLabel: 'Australia',
      flag: '🇦🇺',
      locale: 'en-AU',
    ),
    AccentOption(
      id: 'en-IN',
      label: '印度',
      nativeLabel: 'India',
      flag: '🇮🇳',
      locale: 'en-IN',
    ),
    AccentOption(
      id: 'en-GB-scotland',
      label: '苏格兰',
      nativeLabel: 'Scotland',
      flag: '🏴󠁧󠁢󠁳󠁣󠁴󠁿',
      locale: 'en-GB',
      pitch: 0.94,
      rateOffset: -0.04,
    ),
    AccentOption(
      id: 'en-IE',
      label: '爱尔兰',
      nativeLabel: 'Ireland',
      flag: '🇮🇪',
      locale: 'en-GB',
    ),
    AccentOption(
      id: 'en-SG',
      label: '新加坡',
      nativeLabel: 'Singapore',
      flag: '🇸🇬',
      locale: 'en-GB',
    ),
    AccentOption(
      id: 'en-ZA',
      label: '南非',
      nativeLabel: 'South Africa',
      flag: '🇿🇦',
      locale: 'en-GB',
    ),
  ];

  static AccentOption byId(String id) {
    return all.firstWhere(
      (a) => a.id == id,
      orElse: () => all.first,
    );
  }
}

class DailyStats {
  final String date; // YYYY-MM-DD
  final int newCount;
  final int reviewCount;
  final int correctCount;
  final int studySeconds;

  const DailyStats({
    required this.date,
    this.newCount = 0,
    this.reviewCount = 0,
    this.correctCount = 0,
    this.studySeconds = 0,
  });

  int get totalCount => newCount + reviewCount;
  double get accuracy => totalCount <= 0 ? 0 : (correctCount / totalCount).clamp(0.0, 1.0);
}

class StudySummary {
  final int totalWords;
  final int learnedWords;
  final int masteredWords;
  final int dueWords;
  final int streakDays;
  final DailyStats today;
  final List<DailyStats> recent7Days;

  const StudySummary({
    required this.totalWords,
    required this.learnedWords,
    required this.masteredWords,
    required this.dueWords,
    required this.streakDays,
    required this.today,
    required this.recent7Days,
  });
}

class ReleaseAssetInfo {
  final String name;
  final String downloadUrl;
  final int size;

  const ReleaseAssetInfo({
    required this.name,
    required this.downloadUrl,
    required this.size,
  });
}

class UpdateCheckResult {
  final bool hasRelease;
  final bool hasUpdate;
  final String currentVersion;
  final String latestVersion;
  final String tagName;
  final String notes;
  final String publishedAt;
  final String htmlUrl;
  final List<ReleaseAssetInfo> assets;

  const UpdateCheckResult({
    required this.hasRelease,
    required this.hasUpdate,
    required this.currentVersion,
    required this.latestVersion,
    required this.tagName,
    required this.notes,
    required this.publishedAt,
    required this.htmlUrl,
    required this.assets,
  });

  ReleaseAssetInfo? get preferredApk {
    for (final a in assets) {
      if (a.name.toLowerCase().endsWith('.apk')) return a;
    }
    return null;
  }
}
