import 'dart:async';
import 'dart:io';

import 'package:aves/ai/ai_job.dart';
import 'package:aves/ai/ai_job_service.dart';
import 'package:aves/ai/ai_model_manager.dart';
import 'package:aves/ai/ai_service.dart';
import 'package:aves/ai/ai_settings.dart';
import 'package:aves/ai/ai_storage.dart';
import 'package:aves/model/entry/extensions/props.dart';
import 'package:aves/model/source/collection_source.dart';
import 'package:aves/services/common/services.dart';
import 'package:aves/theme/icons.dart';
import 'package:aves/widgets/common/basic/scaffold.dart';
import 'package:flutter/foundation.dart' show Listenable;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

/// Independent AI feature: model management + analysis job control.
class AiTagsPage extends StatefulWidget {
  const AiTagsPage({super.key});

  @override
  State<AiTagsPage> createState() => _AiTagsPageState();
}

class _AiTagsPageState extends State<AiTagsPage> {
  final _manager = AiModelManager.instance;
  final _job = AiJobService.instance;
  final _settings = AiSettings.instance;
  bool _permission = false;
  bool _busy = false;
  int _scope = 0;
  String? _message;
  bool _bound = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_bound) {
      _bound = true;
      _job.setSource(context.read<CollectionSource>());
      _init();
    }
  }

  Future<void> _init() async {
    await _settings.init();
    await _manager.init();
    final recovered = await _job.init();
    await _checkPermission();
    if (recovered && _manager.status == AiModelStatus.ready && _manager.path != null) {
      try {
        if (!AiService.instance.isLoaded) {
          await AiService.instance.loadFromPath(_manager.path!);
        }
        await _job.resume();
        if (mounted) setState(() => _message = '检测到未完成任务，已从断点继续');
      } catch (error) {
        if (mounted) setState(() => _message = '恢复任务失败: $error');
      }
    }
  }

  Future<void> _checkPermission() async {
    final granted = await AiStorage.isExternalStorageManager();
    if (mounted) setState(() => _permission = granted);
  }

  Future<void> _requestPermission() async {
    await AiStorage.requestExternalStorageManager();
    if (mounted) setState(() => _message = '已打开系统设置，授权后回来点“重新检查”');
  }

  Future<String?> _pickDirectory() async {
    try {
      return await storagePermissionService.requestSafAnyDirectoryAccess();
    } catch (error) {
      _message = '选择目录失败: $error';
      return null;
    }
  }

  Future<void> _chooseDirectory() async {
    final dir = await _pickDirectory();
    if (dir == null) {
      if (mounted) setState(() => _message = '未选择目录');
      return;
    }
    await _manager.setDirectory(dir);
    if (mounted) setState(() => _message = '保存目录: $dir');
  }

  Future<void> _download() async {
    if (_busy) return;
    var dir = _manager.directory;
    if (dir == null) {
      dir = await _pickDirectory();
      if (dir == null) return;
      await _manager.setDirectory(dir);
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await _manager.download(dir);
      _message = _manager.error ?? (_manager.status == AiModelStatus.ready ? '下载完成' : '下载中断');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    final dir = await _pickDirectory();
    if (dir == null) return;
    try {
      final files = await Directory(dir)
          .list()
          .where((entity) => entity is File && entity.path.toLowerCase().endsWith('.litertlm'))
          .cast<File>()
          .toList();
      if (files.isEmpty) {
        setState(() => _message = '该目录没有 .litertlm 文件');
        return;
      }
      final selected = await showDialog<File>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('选择权重文件'),
          children: [
            for (final file in files)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, file),
                child: Text(p.basename(file.path)),
              ),
          ],
        ),
      );
      if (selected == null) return;
      final ok = await _manager.setModelPath(selected.path);
      setState(() => _message = ok ? '已选择: ${selected.path}' : _manager.error);
    } catch (error) {
      setState(() => _message = '导入失败: $error');
    }
  }

  Future<void> _loadModel() async {
    final path = _manager.path;
    if (path == null) {
      setState(() => _message = '请先下载或选择权重文件');
      return;
    }
    setState(() {
      _busy = true;
      _message = '加载模型中…';
    });
    try {
      await AiService.instance.loadFromPath(path);
      setState(() => _message = '模型已加载');
    } catch (error) {
      setState(() => _message = '加载失败: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _start() async {
    if (_job.isRunning) return;
    if (!AiService.instance.isLoaded) {
      setState(() => _message = '请先加载模型');
      return;
    }
    final source = context.read<CollectionSource>();
    final entries = _scope == 0 ? source.allEntries : source.visibleEntries;
    final ids = entries.where((entry) => !entry.isVideo).map((entry) => entry.id).toList();
    if (ids.isEmpty) {
      setState(() => _message = '没有可处理的照片');
      return;
    }
    try {
      setState(() => _message = '已创建任务: ${ids.length} 张');
      await _job.start(entryIds: ids, force: true);
    } catch (error) {
      setState(() => _message = '启动失败: $error');
    }
  }

  String _jobStateText() {
    final job = _job.job;
    if (job == null) return '无任务';
    if (_job.isPausing) return '正在暂停（等待当前照片完成）…';
    if (_job.isCanceling) return '正在取消（等待当前照片完成）…';
    if (_job.isRunning) return '分析中';
    switch (job.state) {
      case AiJob.statePaused:
        return '已暂停';
      case AiJob.stateCompleted:
        return '已完成';
      case AiJob.stateCanceled:
        return '已取消';
      case AiJob.stateFailed:
        return '失败';
      default:
        return '就绪';
    }
  }


  Future<void> _applyRuntimeSettings() async {
    if (_job.isRunning) {
      if (mounted) setState(() => _message = '任务运行中，运行时设置将在任务结束后生效');
      return;
    }
    if (!AiService.instance.isLoaded) return;
    try {
      await AiService.instance.reloadRuntime();
      if (mounted) setState(() => _message = '运行时设置已应用');
    } catch (error) {
      if (mounted) setState(() => _message = '应用设置失败: $error');
    }
  }

  Future<void> _applyPreset(String preset) async {
    await _settings.applyPreset(preset);
    await _applyRuntimeSettings();
  }

  Future<void> _editPrompt({required bool system}) async {
    final controller = TextEditingController(text: system ? _settings.systemPrompt : _settings.userPrompt);
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(system ? '系统提示词' : '用户提示词'),
        content: TextField(controller: controller, maxLines: 12),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(context, controller.text), child: const Text('保存')),
        ],
      ),
    );
    controller.dispose();
    if (value == null || value.trim().isEmpty) return;
    if (system) {
      await _settings.setSystemPrompt(value);
    } else {
      await _settings.setUserPrompt(value);
    }
    if (mounted) setState(() => _message = '提示词已更新');
  }

  Widget _dropdownRow<T>(String label, T value, Map<T, String> options, ValueChanged<T> onChanged) {
    return Row(
      children: [
        SizedBox(width: 92, child: Text(label)),
        DropdownButton<T>(
          value: value,
          items: [for (final entry in options.entries) DropdownMenuItem(value: entry.key, child: Text(entry.value))],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ],
    );
  }

  String _statusText() {
    switch (_manager.status) {
      case AiModelStatus.missing:
        return '未选择权重文件';
      case AiModelStatus.invalid:
        return '权重文件无效';
      case AiModelStatus.ready:
        return '已就绪';
      case AiModelStatus.downloading:
        return '下载中';
      case AiModelStatus.paused:
        return '下载已暂停';
    }
  }

  String _formatEta(int seconds) {
    if (seconds <= 0) return '-';
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return m > 0 ? '${m}m${s}s' : '${s}s';
  }

  @override
  Widget build(BuildContext context) {
    return AvesScaffold(
      appBar: AppBar(title: const Text('AI 标签')),
      body: SafeArea(
        child: AnimatedBuilder(
          animation: Listenable.merge([_manager, _job, _settings]),
          builder: (context, _) => ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (!_permission) ...[
                Card(
                  color: Theme.of(context).colorScheme.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('需要“所有文件访问”权限，才能直接读写你选择的权重文件（不复制文件）。'),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            OutlinedButton(onPressed: _requestPermission, child: const Text('去授权')),
                            const SizedBox(width: 8),
                            TextButton(onPressed: _checkPermission, child: const Text('重新检查')),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Text('模型', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Text('状态: ${_statusText()}'),
              Text('路径: ${_manager.path ?? '未设置'}'),
              Text('期望大小: ${AiModelManager.expectedSize} 字节'),
              if (_manager.isDownloading || _manager.isPaused) ...[
                const SizedBox(height: 8),
                LinearProgressIndicator(value: _manager.progress),
                Text('${(_manager.progress * 100).toStringAsFixed(1)}%  ${_manager.receivedBytes}/${_manager.totalBytes}'),
                Row(
                  children: [
                    if (_manager.isDownloading)
                      TextButton(onPressed: _manager.pauseDownload, child: const Text('暂停'))
                    else
                      TextButton(onPressed: _manager.resumeDownload, child: const Text('继续')),
                    TextButton(onPressed: _manager.cancelDownload, child: const Text('取消')),
                  ],
                ),
              ],
              if (_manager.error != null) Text(_manager.error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  OutlinedButton(onPressed: _chooseDirectory, child: const Text('选择保存目录')),
                  OutlinedButton(onPressed: _busy ? null : _download, child: const Text('下载权重')),
                  OutlinedButton(onPressed: _busy ? null : _import, child: const Text('导入已有文件')),
                  OutlinedButton(onPressed: _busy ? null : _loadModel, child: const Text('加载模型')),
                  OutlinedButton(onPressed: _manager.clearRecord, child: const Text('清除记录')),
                ],
              ),
              if (_message != null) ...[
                const SizedBox(height: 8),
                Text(_message!),
              ],
              const Divider(height: 32),
              Text('推理设置', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton(onPressed: () => _applyPreset('speed'), child: const Text('速度优先')),
                  OutlinedButton(onPressed: () => _applyPreset('balanced'), child: const Text('均衡')),
                  OutlinedButton(onPressed: () => _applyPreset('quality'), child: const Text('质量优先')),
                ],
              ),
              _dropdownRow<String>('后端', _settings.backend, const {'gpu': 'GPU', 'cpu': 'CPU', 'npu': 'NPU'}, (v) async {
                await _settings.setBackend(v);
                await _applyRuntimeSettings();
              }),
              _dropdownRow<int>('图片长边', _settings.imageExtent, const {384: '384px', 512: '512px', 768: '768px', 1024: '1024px'}, (v) => _settings.setImageExtent(v)),
              _dropdownRow<int>('上下文', _settings.maxTokens, const {1024: '1024', 2048: '2048', 4096: '4096'}, (v) async {
                await _settings.setMaxTokens(v);
                await _applyRuntimeSettings();
              }),
              _dropdownRow<int>('最大输出', _settings.maxOutputTokens, const {64: '64', 96: '96', 160: '160', 256: '256'}, (v) => _settings.setMaxOutputTokens(v)),
              _dropdownRow<double>('温度', _settings.temperature, {0.0: '0.0', 0.2: '0.2', 0.7: '0.7'}, (v) => _settings.setTemperature(v)),
              _dropdownRow<int>('TopK', _settings.topK, const {1: '1', 20: '20', 40: '40'}, (v) => _settings.setTopK(v)),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('思考模式（慢，默认关）'),
                value: _settings.thinking,
                onChanged: (v) => _settings.setThinking(v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('投机解码（加速，需模型支持）'),
                value: _settings.speculative,
                onChanged: (v) async {
                  await _settings.setSpeculative(v);
                  await _applyRuntimeSettings();
                },
              ),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton(onPressed: () => _editPrompt(system: true), child: const Text('编辑系统提示词')),
                  OutlinedButton(onPressed: () => _editPrompt(system: false), child: const Text('编辑用户提示词')),
                  OutlinedButton(onPressed: _settings.resetPrompts, child: const Text('恢复默认提示词')),
                ],
              ),
              const Divider(height: 32),
              Text('分析任务', style: Theme.of(context).textTheme.titleMedium),

              const SizedBox(height: 8),
              Row(
                children: [
                  const Text('范围: '),
                  DropdownButton<int>(
                    value: _scope,
                    items: const [
                      DropdownMenuItem(value: 0, child: Text('全部照片')),
                      DropdownMenuItem(value: 1, child: Text('当前视图')),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => _scope = value);
                    },
                  ),
                ],
              ),
              Text('状态: ${_jobStateText()}'),
              if (_job.job != null) ...[
                const SizedBox(height: 8),
                LinearProgressIndicator(value: _job.progress),
                Text('${_job.done} 完成 / ${_job.failed} 失败 / ${_job.total} 总数'),
                if (_job.isRunning) ...[
                  Text('当前: ${_job.currentTitle ?? '-'}'),
                  Text('速度: ${_job.speed.toStringAsFixed(2)} 张/秒  剩余: ${_formatEta(_job.etaSeconds)}'),
                ],
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  OutlinedButton(onPressed: _job.isRunning ? null : _start, child: const Text('开始分析')),
                  OutlinedButton(onPressed: _job.isRunning ? _job.pause : null, child: const Text('暂停')),
                  OutlinedButton(
                    onPressed: (!_job.isRunning && (_job.job?.state == AiJob.statePaused)) ? _job.resume : null,
                    child: const Text('继续'),
                  ),
                  OutlinedButton(onPressed: _job.isRunning ? _job.cancel : null, child: const Text('取消')),
                  OutlinedButton(
                    onPressed: !_job.isRunning ? _job.retryFailed : null,
                    child: const Text('重试失败'),
                  ),
                ],
              ),
              if (_job.failedItems.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text('错误列表', style: Theme.of(context).textTheme.titleSmall),
                for (final item in _job.failedItems.take(20))
                  ListTile(
                    dense: true,
                    title: Text('#' + item.entryId.toString()),
                    subtitle: Text(item.lastError ?? '未知错误'),
                  ),
              ],
              const Divider(height: 32),
              Row(
                children: [
                  const Icon(AIcons.tag, size: 16),
                  const SizedBox(width: 4),
                  Expanded(child: Text('默认目录: ${p.join('/storage/emulated/0', 'Download', 'DSH-Go', 'models')}')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
