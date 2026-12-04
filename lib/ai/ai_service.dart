import 'dart:io';
import 'dart:typed_data';

import 'package:aves/ai/ai_label.dart';
import 'package:aves/ai/ai_model_manager.dart';
import 'package:aves/ai/ai_settings.dart';
import 'package:aves/ai/ai_taxonomy.dart';
import 'package:flutter_edge_ai/flutter_edge_ai.dart';
import 'package:flutter_edge_ai_litertlm/flutter_edge_ai_litertlm.dart';

/// Owns the on-device Gemma 4 E2B engine. The weight file is always a real
/// path on disk (the user-selected file); nothing is copied or bundled.
class AiService {
  AiService._();

  static final instance = AiService._();

  static const modelId = 'gemma-4-E2B-it';

  bool _engineReady = false;
  InferenceModel? _model;

  bool get isLoaded => _model != null;

  Future<void> _ensureEngine() async {
    if (_engineReady) return;
    await FlutterEdgeAi.initialize(
      inferenceEngines: const [LiteRtLmEngine()],
    );
    _engineReady = true;
  }

  String? _path;

  PreferredBackend _backend() => switch (AiSettings.instance.backend) {
        'cpu' => PreferredBackend.cpu,
        'npu' => PreferredBackend.npu,
        _ => PreferredBackend.gpu,
      };

  Future<void> loadFromPath(String path) async {
    _path = path;
    await _ensureEngine();
    await closeModel();
    final file = File(path);
    if (!await file.exists()) {
      throw FileSystemException('权重文件不存在', path);
    }
    final length = await file.length();
    if (length != AiModelManager.expectedSize) {
      throw FileSystemException('权重文件大小不符（$length）', path);
    }
    try {
      await FlutterEdgeAi.uninstallModel(modelId);
    } catch (_) {
      // no previous install, or it owns no file we can remove
    }
    await FlutterEdgeAi.installModel(
      modelType: ModelType.gemma4,
      fileType: ModelFileType.litertlm,
    ).fromFile(path).install();
    _model = await _openModel();
  }

  /// Rebuilds the engine after backend/context/speculative settings change.
  Future<void> reloadRuntime() async {
    final path = _path;
    if (path == null) return;
    await closeModel();
    await _openModel();
  }

  Future<InferenceModel> _openModel() {
    final settings = AiSettings.instance;
    return FlutterEdgeAi.getActiveModel(
      maxTokens: settings.maxTokens,
      preferredBackend: _backend(),
      enableSpeculativeDecoding: settings.speculative,
      supportImage: true,
    );
  }

  Future<AiLabel> classify({
    required int entryId,
    required Uint8List imageBytes,
    required String signature,
  }) async {
    final model = _model;
    if (model == null) {
      throw StateError('模型未加载');
    }
    final settings = AiSettings.instance;
    final chat = await model.openChat(
      systemInstruction: settings.systemPrompt,
      supportImage: true,
      maxOutputTokens: settings.maxOutputTokens,
      temperature: settings.temperature,
      topK: settings.topK,
      enableThinking: settings.thinking,
    );
    try {
      await chat.addQueryChunk(
        Message.withImage(
          text: settings.userPrompt,
          imageBytes: imageBytes,
          isUser: true,
        ),
      );
      final buffer = StringBuffer();
      await for (final response in chat.generateChatResponseAsync()) {
        if (response is TextResponse) buffer.write(response.token);
      }
      return AiTaxonomy.parse(
        entryId: entryId,
        raw: buffer.toString(),
        signature: signature,
      );
    } finally {
      await chat.close();
    }
  }

  Future<void> closeModel() async {
    await _model?.close();
    _model = null;
  }
}
