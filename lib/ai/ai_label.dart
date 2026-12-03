import 'dart:convert';

/// One row of the `aiLabel` table: the AI result for one media entry.
class AiLabel {
  static const statePending = 0;
  static const stateRunning = 1;
  static const stateDone = 2;
  static const stateFailed = 3;
  static const stateSkipped = 4;

  final int entryId;
  final int state;
  final String? primary;
  final Set<String> tags;
  final double? confidence;
  final String? model;
  final String? modelVersion;
  final int? promptVersion;
  final String? signature;
  final int attempts;
  final String? lastError;
  final int updatedAt;

  const AiLabel({
    required this.entryId,
    this.state = stateDone,
    this.primary,
    this.tags = const {},
    this.confidence,
    this.model,
    this.modelVersion,
    this.promptVersion,
    this.signature,
    this.attempts = 0,
    this.lastError,
    required this.updatedAt,
  });

  Map<String, Object?> toDbMap() => {
        'entryId': entryId,
        'state': state,
        'primaryId': primary,
        'tags': jsonEncode(tags.toList(growable: false)),
        'confidence': confidence,
        'model': model,
        'modelVersion': modelVersion,
        'promptVersion': promptVersion,
        'signature': signature,
        'attempts': attempts,
        'lastError': lastError,
        'updatedAt': updatedAt,
      };

  factory AiLabel.fromDbMap(Map<String, Object?> map) {
    Set<String> decodeTags(Object? raw) {
      if (raw is! String || raw.isEmpty) return {};
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) return decoded.whereType<String>().toSet();
      } catch (_) {}
      return {};
    }

    return AiLabel(
      entryId: map['entryId'] as int,
      state: (map['state'] as int?) ?? stateDone,
      primary: map['primaryId'] as String?,
      tags: decodeTags(map['tags']),
      confidence: (map['confidence'] as num?)?.toDouble(),
      model: map['model'] as String?,
      modelVersion: map['modelVersion'] as String?,
      promptVersion: map['promptVersion'] as int?,
      signature: map['signature'] as String?,
      attempts: (map['attempts'] as int?) ?? 0,
      lastError: map['lastError'] as String?,
      updatedAt: (map['updatedAt'] as int?) ?? 0,
    );
  }
}

/// User-created tag overrides for one entry.
class TagOverrides {
  final Set<String> add;
  final Set<String> remove;

  const TagOverrides({this.add = const {}, this.remove = const {}});

  static const empty = TagOverrides();
}
