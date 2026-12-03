import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:aves/ai/ai_service.dart';
import 'package:aves/model/entry/entry.dart';
import 'package:aves/model/entry/extensions/images.dart';
import 'package:aves/model/entry/extensions/props.dart';
import 'package:aves/model/source/collection_source.dart';
import 'package:aves/services/common/services.dart';
import 'package:flutter/widgets.dart' show ImageConfiguration, ImageStreamListener;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// Minimal vertical slice: install the model, label 10 visible photos, store
/// the result in the local DB, then let the normal tag page show the tags.
class AiDebugPage extends StatefulWidget {
  const AiDebugPage({super.key});

  @override
  State<AiDebugPage> createState() => _AiDebugPageState();
}

class _AiDebugPageState extends State<AiDebugPage> {
  final _lines = <String>[];
  String _status = 'idle';
  double? _progress;
  bool _busy = false;

  Future<void> _installModel() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _status = '安装模型（首次约 2.59GB）…';
      _progress = 0;
    });
    try {
      await AiService.instance.ensureModel(onProgress: (p) {
        if (mounted) setState(() => _progress = p / 100.0);
      });
      if (mounted) setState(() => _status = '模型就绪');
    } catch (error) {
      if (mounted) setState(() => _status = '模型安装失败: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _run() async {
    if (_busy) return;
    final source = context.read<CollectionSource>();
    final entries = source.visibleEntries.where((entry) => !entry.isVideo).take(10).toList();
    setState(() {
      _busy = true;
      _lines.clear();
      _status = '准备模型…';
      _progress = null;
    });
    var done = 0;
    try {
      await AiService.instance.ensureModel(onProgress: (p) {
        if (mounted) setState(() => _progress = p / 100.0);
      });
      for (final entry in entries) {
        final stopwatch = Stopwatch()..start();
        final bytes = await _thumbnailBytes(entry);
        if (bytes == null) {
          _lines.add('#${entry.id} 缩略图解码失败');
          continue;
        }
        final signature = '${entry.dateModifiedMillis}-${entry.sizeBytes}-${entry.mimeType}';
        try {
          final label = await AiService.instance.classify(
            entryId: entry.id,
            imageBytes: bytes,
            signature: signature,
          );
          await localMediaDb.saveAiLabel(label);
          entry.setAiTags(label.tags);
          done++;
          _lines.add('#${entry.id} ${label.primary} ${label.tags.join('、')} (${stopwatch.elapsedMilliseconds}ms)');
        } catch (error) {
          _lines.add('#${entry.id} 失败: $error');
        }
        if (mounted) setState(() => _status = '$done/${entries.length}');
      }
      source.invalidateTags();
      if (mounted) setState(() => _status = '完成 $done/${entries.length}，去标签页看结果');
    } catch (error, stack) {
      debugPrint('AI debug run failed: $error\n$stack');
      if (mounted) setState(() => _status = '失败: $error');
    } finally {
      await AiService.instance.closeModel();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<Uint8List?> _thumbnailBytes(AvesEntry entry) async {
    final provider = entry.getThumbnail(extent: 768);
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('AI 标签（实验）')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(_status),
            if (_progress != null) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(value: _progress),
            ],
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: _busy ? null : _installModel,
              child: const Text('安装 / 检查模型'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _busy ? null : _run,
              child: const Text('识别 10 张照片'),
            ),
            const Divider(height: 32),
            ..._lines.map((line) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text(line),
                )),
          ],
        ),
      ),
    );
  }
}
