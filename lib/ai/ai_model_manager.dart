import 'dart:async';
import 'dart:io';

import 'package:aves/ai/ai_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

enum AiModelStatus { missing, invalid, ready, downloading, paused }

/// Manages the Gemma 4 E2B weight file. Files are always used in place:
/// downloading writes straight to the user-selected directory, importing only
/// points at an existing file. Nothing is copied.
class AiModelManager extends ChangeNotifier {
  static const filename = 'gemma-4-E2B-it.litertlm';
  static const expectedSize = 2588147712;
  static const downloadUrl =
      'https://hf-mirror.com/litert-community/gemma-4-E2B-it-litert-lm/resolve/b3ca0d2f076785a8f4b2219ddbd2bdb99954eae1/gemma-4-E2B-it.litertlm';

  static const _pathKey = 'ai_model_path';
  static const _dirKey = 'ai_model_dir';

  AiModelManager._();

  static final instance = AiModelManager._();

  String? _path;
  String? _directory;
  AiModelStatus _status = AiModelStatus.missing;
  bool _paused = false;
  bool _canceled = false;
  bool _downloading = false;
  int _received = 0;
  int _total = expectedSize;
  String? _error;

  String? get path => _path;
  String? get directory => _directory;
  AiModelStatus get status => _status;
  bool get isDownloading => _downloading;
  bool get isPaused => _paused;
  double get progress => _total <= 0 ? 0 : (_received / _total).clamp(0.0, 1.0);
  int get receivedBytes => _received;
  int get totalBytes => _total;
  String? get error => _error;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _path = prefs.getString(_pathKey);
    _directory = prefs.getString(_dirKey);
    if (_path != null) {
      await _refreshStatus();
    }
  }

  Future<String> defaultDirectory() async {
    final root = await AiStorage.externalStorageDirectory();
    return p.join(root ?? '/storage/emulated/0', 'Download', 'DSH-Go', 'models');
  }

  Future<bool> ensureDirectory(String path) async {
    try {
      final dir = Directory(path);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      return true;
    } catch (error) {
      _error = '无法创建目录: $error';
      notifyListeners();
      return false;
    }
  }

  Future<void> setDirectory(String path) async {
    _directory = path;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_dirKey, path);
    notifyListeners();
  }

  Future<bool> setModelPath(String path) async {
    final file = File(path);
    if (!await file.exists()) {
      _error = '文件不存在: $path';
      notifyListeners();
      return false;
    }
    final length = await file.length();
    if (length != expectedSize) {
      _error = '文件大小不符：期望 $expectedSize，实际 $length';
      notifyListeners();
      return false;
    }
    _path = path;
    _status = AiModelStatus.ready;
    _error = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pathKey, path);
    notifyListeners();
    return true;
  }

  Future<void> clearRecord() async {
    _path = null;
    _status = AiModelStatus.missing;
    _error = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_pathKey);
    notifyListeners();
  }

  Future<void> _refreshStatus() async {
    final path = _path;
    if (path == null) {
      _status = AiModelStatus.missing;
      return;
    }
    final file = File(path);
    if (!await file.exists()) {
      _status = AiModelStatus.missing;
      _error = '文件不存在: $path';
      return;
    }
    final length = await file.length();
    if (length != expectedSize) {
      _status = AiModelStatus.invalid;
      _error = '文件大小不符：期望 $expectedSize，实际 $length';
      return;
    }
    _status = AiModelStatus.ready;
    _error = null;
  }

  Future<void> pauseDownload() async {
    if (!_downloading) return;
    _paused = true;
    notifyListeners();
  }

  Future<void> cancelDownload() async {
    if (!_downloading) return;
    _canceled = true;
    notifyListeners();
  }

  Future<void> resumeDownload() async {
    final dir = _directory;
    if (dir == null || _downloading) return;
    await download(dir);
  }

  Future<void> download(String dir) async {
    if (_downloading) return;
    if (!await AiStorage.isExternalStorageManager()) {
      _error = '需要先授予“所有文件访问”权限';
      notifyListeners();
      return;
    }
    if (!await ensureDirectory(dir)) return;
    final target = p.join(dir, filename);
    final part = File('$target.part');
    _directory = dir;
    _error = null;
    _downloading = true;
    _paused = false;
    _canceled = false;
    _status = AiModelStatus.downloading;
    notifyListeners();

    HttpClient? client;
    RandomAccessFile? raf;
    try {
      var start = await part.exists() ? await part.length() : 0;
      if (start > expectedSize) {
        await part.delete();
        start = 0;
      }
      _received = start;
      _total = expectedSize;
      client = HttpClient();
      final request = await client.getUrl(Uri.parse(downloadUrl));
      if (start > 0) {
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=$start-');
      }
      final response = await request.close();
      if (response.statusCode == HttpStatus.ok && start > 0) {
        // server ignored the Range request: restart from scratch
        try { await raf?.close(); } catch (_) {}
        raf = null;
        await part.delete();
        start = 0;
        _received = 0;
      } else if (response.statusCode != HttpStatus.ok && response.statusCode != HttpStatus.partialContent) {
        throw HttpException('HTTP ${response.statusCode}');
      }
      raf = await part.open(mode: FileMode.append);
      await for (final chunk in response) {
        if (_paused || _canceled) break;
        await raf.writeFrom(chunk);
        _received += chunk.length;
        notifyListeners();
      }
      await raf.flush();
      await raf.close();
      raf = null;

      if (_canceled) {
        _status = _path != null ? AiModelStatus.ready : AiModelStatus.missing;
        _downloading = false;
        notifyListeners();
        return;
      }
      if (_paused) {
        _status = AiModelStatus.paused;
        _downloading = false;
        notifyListeners();
        return;
      }
      if (_received != expectedSize) {
        throw FileSystemException('下载不完整');
      }
      if (await File(target).exists()) {
        await File(target).delete();
      }
      await part.rename(target);
      _path = target;
      _status = AiModelStatus.ready;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_pathKey, target);
      await prefs.setString(_dirKey, dir);
      _error = null;
    } catch (error) {
      _error = '下载失败: $error';
      _status = _path != null ? AiModelStatus.ready : AiModelStatus.missing;
    } finally {
      try {
        await raf?.close();
      } catch (_) {}
      client?.close(force: true);
      _downloading = false;
      notifyListeners();
    }
  }

  Future<void> deletePartFile() async {
    final dir = _directory;
    if (dir == null) return;
    final part = File(p.join(dir, '$filename.part'));
    if (await part.exists()) {
      await part.delete();
    }
    _received = 0;
    notifyListeners();
  }

  Future<void> refresh() async {
    await _refreshStatus();
    notifyListeners();
  }
}
