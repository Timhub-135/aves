import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:aves/ai/ai_foreground_service.dart';
import 'package:aves/ai/ai_job.dart';
import 'package:aves/ai/ai_service.dart';
import 'package:aves/ai/ai_settings.dart';
import 'package:aves/model/entry/entry.dart';
import 'package:aves/model/entry/extensions/images.dart';
import 'package:aves/model/source/collection_source.dart';
import 'package:aves/services/common/services.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show ImageConfiguration, ImageStreamListener;

/// Runs and persists AI analysis jobs. Pause finishes the current photo, then
/// stops; cancel keeps already-done results. Everything is checkpointed per
/// photo, so a killed app resumes from the first pending item.
class AiJobService extends ChangeNotifier {
  AiJobService._();

  static final instance = AiJobService._();

  CollectionSource? _source;

  AiJob? _job;
  List<AiJobItem> _items = const [];
  bool _running = false;
  bool _pauseRequested = false;
  bool _cancelRequested = false;
  int _runStartedAt = 0;
  int _runDoneAtStart = 0;
  String? _currentTitle;

  AiJob? get job => _job;
  bool get isRunning => _running;
  bool get isPausing => _running && _pauseRequested;
  bool get isCanceling => _running && _cancelRequested;
  List<AiJobItem> get items => _items;
  String? get currentTitle => _currentTitle;

  int get total => _job?.total ?? 0;
  int get done => _job?.done ?? 0;
  int get failed => _job?.failed ?? 0;
  int get skipped => _job?.skipped ?? 0;
  int get pending => _items.where((item) => item.state == AiJobItem.statePending).length;
  double get progress => total == 0 ? 0 : ((done + failed) / total).clamp(0.0, 1.0);

  double get speed {
    if (!_running || _runStartedAt == 0) return 0;
    final elapsed = DateTime.now().millisecondsSinceEpoch - _runStartedAt;
    if (elapsed <= 0) return 0;
    return (done - _runDoneAtStart) / (elapsed / 1000);
  }

  int get etaSeconds {
    final s = speed;
    if (s <= 0) return 0;
    return ((total - done - failed) / s).round();
  }

  List<AiJobItem> get failedItems => _items.where((item) => item.state == AiJobItem.stateFailed).toList();

  void setSource(CollectionSource source) {
    _source = source;
  }

  Future<bool> init() async {
    if (_running) return false;
    final before = await localMediaDb.loadActiveAiJob();
    final wasRunning = before?.state == AiJob.stateRunning;
    await localMediaDb.resetRunningAiJobs();
    final job = await localMediaDb.loadActiveAiJob();
    if (job == null) return false;
    _job = job;
    _items = await localMediaDb.loadAiJobItems(job.id!);
    notifyListeners();
    return wasRunning;
  }

  Future<void> start({required List<int> entryIds, required bool force}) async {
    if (_running) throw StateError('已有任务在运行');
    if (!AiService.instance.isLoaded) throw StateError('模型未加载');
    if (entryIds.isEmpty) throw StateError('没有可处理的照片');
    final now = DateTime.now().millisecondsSinceEpoch;
    final job = AiJob(
      state: AiJob.stateRunning,
      createdAt: now,
      updatedAt: now,
      total: entryIds.length,
    );
    final items = <AiJobItem>[
      for (var i = 0; i < entryIds.length; i++)
        AiJobItem(jobId: 0, entryId: entryIds[i], orderIndex: i, state: AiJobItem.statePending),
    ];
    final id = await localMediaDb.createAiJob(job, items);
    _job = job.copyWith(id: id);
    _items = await localMediaDb.loadAiJobItems(id);
    _pauseRequested = false;
    _cancelRequested = false;
    unawaited(_run());
  }

  Future<void> resume() async {
    final job = _job;
    if (job == null || _running) return;
    final pending = _items.where((item) => item.state == AiJobItem.statePending).toList();
    if (pending.isEmpty) return;
    _job = job.copyWith(state: AiJob.stateRunning, clearError: true);
    await localMediaDb.updateAiJob(_job!);
    _pauseRequested = false;
    _cancelRequested = false;
    unawaited(_run());
  }

  Future<void> pause() async {
    if (!_running) return;
    _pauseRequested = true;
    notifyListeners();
  }

  Future<void> cancel() async {
    if (!_running) return;
    _cancelRequested = true;
    notifyListeners();
  }

  Future<void> retryFailed() async {
    if (_running) return;
    final job = _job;
    if (job == null) return;
    final updated = <AiJobItem>[];
    for (final item in _items) {
      if (item.state == AiJobItem.stateFailed) {
        updated.add(item.copyWith(state: AiJobItem.statePending, clearError: true));
      }
    }
    if (updated.isEmpty) return;
    for (final item in updated) {
      await localMediaDb.updateAiJobItem(item);
    }
    _items = [
      for (final item in _items)
        if (item.state == AiJobItem.stateFailed) item.copyWith(state: AiJobItem.statePending, clearError: true) else item,
    ];
    _job = job.copyWith(state: AiJob.statePaused, failed: 0, clearError: true);
    await localMediaDb.updateAiJob(_job!);
    notifyListeners();
    await resume();
  }

  Future<void> _run() async {
    final job = _job;
    if (job == null) return;
    _running = true;
    _runStartedAt = DateTime.now().millisecondsSinceEpoch;
    await AiForegroundService.start(text: '分析中 0/${_job!.total}', progress: 0);
    _runDoneAtStart = job.done;
    notifyListeners();
    try {
      while (true) {
        if (_cancelRequested) {
          _job = _job!.copyWith(state: AiJob.stateCanceled, currentEntryId: null, clearCurrent: true);
          await localMediaDb.updateAiJob(_job!);
          break;
        }
        if (_pauseRequested) {
          _job = _job!.copyWith(state: AiJob.statePaused, currentEntryId: null, clearCurrent: true);
          await localMediaDb.updateAiJob(_job!);
          break;
        }
        final item = _items.firstWhereOrNull((item) => item.state == AiJobItem.statePending);
        if (item == null) {
          _job = _job!.copyWith(state: AiJob.stateCompleted, currentEntryId: null, clearCurrent: true);
          await localMediaDb.updateAiJob(_job!);
          break;
        }
        await _processItem(item);
      }
    } catch (error) {
      _job = _job?.copyWith(state: AiJob.stateFailed, error: error.toString(), currentEntryId: null, clearCurrent: true);
      if (_job != null) await localMediaDb.updateAiJob(_job!);
    } finally {
      _running = false;
      _currentTitle = null;
      _pauseRequested = false;
      _cancelRequested = false;
      await AiForegroundService.stop();
      notifyListeners();
    }
  }

  Future<void> _processItem(AiJobItem item) async {
    final job = _job!;
    final entry = _source?.getEntryById(item.entryId);
    _currentTitle = entry?.bestTitle ?? '#${item.entryId}';
    var runningItem = item.copyWith(state: AiJobItem.stateRunning);
    await localMediaDb.updateAiJobItem(runningItem);
    _replaceItem(runningItem);
    _job = job.copyWith(currentEntryId: item.entryId, updatedAt: DateTime.now().millisecondsSinceEpoch);
    await localMediaDb.updateAiJob(_job!);
    notifyListeners();

    try {
      if (entry == null) {
        throw StateError('照片已不存在');
      }
      final bytes = await _thumbnailBytes(entry);
      if (bytes == null) {
        throw StateError('缩略图解码失败');
      }
      final signature = '${entry.dateModifiedMillis}-${entry.sizeBytes}-${entry.mimeType}';
      final label = await AiService.instance.classify(
        entryId: entry.id,
        imageBytes: bytes,
        signature: signature,
      );
      await localMediaDb.saveAiLabel(label);
      entry.setAiTags(label.tags);
      runningItem = runningItem.copyWith(state: AiJobItem.stateDone, clearError: true);
      _job = _job!.copyWith(done: _job!.done + 1, updatedAt: DateTime.now().millisecondsSinceEpoch);
    } catch (error) {
      runningItem = runningItem.copyWith(
        state: AiJobItem.stateFailed,
        attempts: item.attempts + 1,
        lastError: error.toString(),
      );
      _job = _job!.copyWith(failed: _job!.failed + 1, updatedAt: DateTime.now().millisecondsSinceEpoch);
    }
    await localMediaDb.updateAiJobItem(runningItem);
    _replaceItem(runningItem);
    await localMediaDb.updateAiJob(_job!);
    _source?.invalidateTags();
    final finished = _job!.done + _job!.failed;
    final pct = _job!.total == 0 ? 0 : ((finished / _job!.total) * 100).round();
    await AiForegroundService.update(
      text: '${_job!.done}/${_job!.total} 完成，${_job!.failed} 失败',
      progress: pct,
    );
    notifyListeners();
  }

  void _replaceItem(AiJobItem item) {
    _items = [for (final i in _items) if (i.entryId == item.entryId) item else i];
  }

  Future<Uint8List?> _thumbnailBytes(AvesEntry entry) async {
    final provider = entry.getThumbnail(extent: AiSettings.instance.imageExtent.toDouble());
    final stream = provider.resolve(const ImageConfiguration());
    final completer = Completer<ui.Image>();
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        if (!completer.isCompleted) completer.complete(info.image);
        stream.removeListener(listener);
      },
      onError: (error, stack) {
        if (!completer.isCompleted) completer.completeError(error);
        stream.removeListener(listener);
      },
    );
    stream.addListener(listener);
    final image = await completer.future;
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data?.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }
}

extension _FirstWhereOrNull<E> on Iterable<E> {
  E? firstWhereOrNull(bool Function(E element) test) {
    for (final element in this) {
      if (test(element)) return element;
    }
    return null;
  }
}
