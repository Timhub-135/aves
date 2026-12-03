import 'dart:typed_data';

import 'package:aves/ai/ai_label.dart';
import 'package:aves/ai/ai_taxonomy.dart';
import 'package:flutter_edge_ai/flutter_edge_ai.dart';
import 'package:flutter_edge_ai_litertlm/flutter_edge_ai_litertlm.dart';

/// Owns the on-device Gemma 4 E2B model for the personal tagging MVP.
class AiService {
  AiService._();

  static final instance = AiService._();

  bool _engineReady = false;
  InferenceModel? _model;

  Future<void> _ensureEngine() async {
    if (_engineReady) return;
    await FlutterEdgeAi.initialize(
      inferenceEngines: const [LiteRtLmEngine()],
    );
    _engineReady = true;
  }

  static const _modelUrl =
      'https://hf-mirror.com/litert-community/gemma-4-E2B-it-litert-lm/resolve/'
      'b3ca0d2f076785a8f4b2219ddbd2bdb99954eae1/gemma-4-E2B-it.litertlm';
  static const _modelFilename = 'gemma-4-E2B-it.litertlm';
  static const _modelSize = 2588147712;

  /// Installs Gemma 4 E2B (2.59 GB) from hf-mirror if no model is active yet.
  Future<void> ensureModel({void Function(int progress)? onProgress}) async {
    await _ensureEngine();
    if (_model != null) return;
    try {
      _model = await _openModel();
      return;
    } catch (_) {
      // No active model yet (or it was closed): install it.
    }
    await FlutterEdgeAi.installModel(
      modelType: ModelType.gemma4,
      fileType: ModelFileType.litertlm,
    )
        .fromNetwork(
          _modelUrl,
          filename: _modelFilename,
          expectedSize: _modelSize,
        )
        .withProgress((progress) => onProgress?.call(progress))
        .install();
    _model = await _openModel();
  }

  Future<InferenceModel> _openModel() {
    return FlutterEdgeAi.getActiveModel(
      maxTokens: 4096,
      preferredBackend: PreferredBackend.gpu,
      supportImage: true,
    );
  }

  Future<AiLabel> classify({
    required int entryId,
    required Uint8List imageBytes,
    required String signature,
  }) async {
    final model = _model ??= await _openModel();
    final chat = await model.openChat(
      systemInstruction: AiTaxonomy.systemPrompt,
      supportImage: true,
      maxOutputTokens: 160,
      temperature: 0,
      topK: 1,
    );
    try {
      await chat.addQueryChunk(
        Message.withImage(
          text: AiTaxonomy.userPrompt,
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
