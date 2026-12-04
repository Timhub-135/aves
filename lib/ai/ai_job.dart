/// Persistent AI analysis job and its per-entry items.
class AiJob {
  static const stateRunning = 1;
  static const statePaused = 2;
  static const stateCompleted = 3;
  static const stateCanceled = 4;
  static const stateFailed = 5;

  final int? id;
  final int state;
  final int createdAt;
  final int updatedAt;
  final int total;
  final int done;
  final int failed;
  final int skipped;
  final int? currentEntryId;
  final String? error;

  const AiJob({
    this.id,
    required this.state,
    required this.createdAt,
    required this.updatedAt,
    required this.total,
    this.done = 0,
    this.failed = 0,
    this.skipped = 0,
    this.currentEntryId,
    this.error,
  });

  AiJob copyWith({
    int? id,
    int? state,
    int? updatedAt,
    int? done,
    int? failed,
    int? skipped,
    int? currentEntryId,
    String? error,
    bool clearCurrent = false,
    bool clearError = false,
  }) {
    return AiJob(
      id: id ?? this.id,
      state: state ?? this.state,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      total: total,
      done: done ?? this.done,
      failed: failed ?? this.failed,
      skipped: skipped ?? this.skipped,
      currentEntryId: clearCurrent ? null : (currentEntryId ?? this.currentEntryId),
      error: clearError ? null : (error ?? this.error),
    );
  }

  Map<String, Object?> toDbMap() => {
        'id': id,
        'state': state,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
        'total': total,
        'done': done,
        'failed': failed,
        'skipped': skipped,
        'currentEntryId': currentEntryId,
        'error': error,
      };

  factory AiJob.fromDbMap(Map<String, Object?> map) => AiJob(
        id: map['id'] as int?,
        state: (map['state'] as int?) ?? statePaused,
        createdAt: (map['createdAt'] as int?) ?? 0,
        updatedAt: (map['updatedAt'] as int?) ?? 0,
        total: (map['total'] as int?) ?? 0,
        done: (map['done'] as int?) ?? 0,
        failed: (map['failed'] as int?) ?? 0,
        skipped: (map['skipped'] as int?) ?? 0,
        currentEntryId: map['currentEntryId'] as int?,
        error: map['error'] as String?,
      );
}

class AiJobItem {
  static const statePending = 0;
  static const stateRunning = 1;
  static const stateDone = 2;
  static const stateFailed = 3;
  static const stateSkipped = 4;

  final int jobId;
  final int entryId;
  final int orderIndex;
  final int state;
  final int attempts;
  final String? lastError;

  const AiJobItem({
    required this.jobId,
    required this.entryId,
    required this.orderIndex,
    required this.state,
    this.attempts = 0,
    this.lastError,
  });

  AiJobItem copyWith({int? state, int? attempts, String? lastError, bool clearError = false}) => AiJobItem(
        jobId: jobId,
        entryId: entryId,
        orderIndex: orderIndex,
        state: state ?? this.state,
        attempts: attempts ?? this.attempts,
        lastError: clearError ? null : (lastError ?? this.lastError),
      );

  Map<String, Object?> toDbMap() => {
        'jobId': jobId,
        'entryId': entryId,
        'orderIndex': orderIndex,
        'state': state,
        'attempts': attempts,
        'lastError': lastError,
      };

  factory AiJobItem.fromDbMap(Map<String, Object?> map) => AiJobItem(
        jobId: map['jobId'] as int,
        entryId: map['entryId'] as int,
        orderIndex: (map['orderIndex'] as int?) ?? 0,
        state: (map['state'] as int?) ?? statePending,
        attempts: (map['attempts'] as int?) ?? 0,
        lastError: map['lastError'] as String?,
      );
}
