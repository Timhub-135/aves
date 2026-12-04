import 'dart:io';

import 'package:aves/ai/ai_model_manager.dart';
import 'package:aves/ai/ai_service.dart';
import 'package:aves/ai/ai_storage.dart';
import 'package:aves/services/common/services.dart';
import 'package:aves/theme/icons.dart';
import 'package:aves/widgets/common/basic/scaffold.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

/// Independent AI feature entry: model management now, task management in the
/// next slice.
class AiTagsPage extends StatefulWidget {
  const AiTagsPage({super.key});

  @override
  State<AiTagsPage> createState() => _AiTagsPageState();
}

class _AiTagsPageState extends State<AiTagsPage> {
  final _manager = AiModelManager.instance;
  bool _permission = false;
  bool _busy = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await _manager.init();
    await _checkPermission();
  }

  Future<void> _checkPermission() async {
    final granted = await AiStorage.isExternalStorageManager();
    if (mounted) setState(() => _permission = granted);
  }

  Future<void> _requestPermission() async {
    await AiStorage.requestExternalStorageManager();
    _message = '已打开系统设置，授权后回来点“重新检查”';
    if (mounted) setState(() {});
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

  @override
  Widget build(BuildContext context) {
    return AvesScaffold(
      appBar: AppBar(title: const Text('AI 标签')),
      body: SafeArea(
        child: AnimatedBuilder(
          animation: _manager,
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
              Text('大小期望: ${AiModelManager.expectedSize} 字节'),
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
              Text('分析任务', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              const Text('下一步：进度、当前文件、错误列表、暂停/继续/取消/重试（任务引擎）。'),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(AIcons.tag, size: 16),
                  const SizedBox(width: 4),
                  Expanded(child: Text('默认目录建议: ${p.join('/storage/emulated/0', 'Download', 'DSH-Go', 'models')}')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
