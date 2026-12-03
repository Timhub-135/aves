import 'dart:convert';

import 'package:aves/ai/ai_label.dart';

/// Fixed vocabulary and prompt/parse rules for the personal AI tagging MVP.
class AiTaxonomy {
  static const promptVersion = 1;

  static const categories = <String>[
    '人物',
    '宠物',
    '美食',
    '风景',
    '建筑',
    '交通',
    '文档',
    '截图',
    '票据',
    '夜景',
    '运动',
    '植物',
    '动物',
    '室内',
    '活动',
    '艺术',
    '服饰',
    '数码',
    '玩具',
    '其他',
  ];

  /// Keep the prompt short: a small on-device model, not a chat assistant.
  static const systemPrompt = '''
你是照片分类器。只输出一个 JSON 对象，不要解释、不要 Markdown 代码块。
JSON 格式：
{"primary":"一级类目","tags":["标签1","标签2"],"confidence":0.0}
规则：
- primary 必须是以下之一：${'人物、宠物、美食、风景、建筑、交通、文档、截图、票据、夜景、运动、植物、动物、室内、活动、艺术、服饰、数码、玩具、其他'}。
- tags 给 3 到 6 个具体中文标签，例如：猫、沙发、室内、橘色。
- 不要写人名，不要推断种族、宗教、健康、政治。
- confidence 是 0 到 1 的小数。
''';

  static const userPrompt = '分析这张照片，按系统要求输出 JSON。';

  static const _synonyms = <String, String>{
    '猫咪': '猫',
    '小猫': '猫',
    '狗狗': '狗',
    '小狗': '狗',
    '相片': '照片',
    '截屏': '截图',
  };

  static AiLabel parse({
    required int entryId,
    required String raw,
    required String signature,
  }) {
    final map = _extractJson(raw);
    final primary = _normalizeCategory(map['primary']);
    final rawTags = map['tags'];
    final tags = <String>[];
    if (rawTags is List) {
      for (final item in rawTags) {
        if (item is String) {
          final tag = _normalizeTag(item);
          if (tag.isNotEmpty && !tags.contains(tag)) tags.add(tag);
        }
      }
    }
    final confidence = (map['confidence'] is num) ? ((map['confidence'] as num).toDouble().clamp(0.0, 1.0)).toDouble() : null;

    return AiLabel(
      entryId: entryId,
      primary: primary,
      tags: tags.take(8).toSet(),
      confidence: confidence,
      model: 'gemma-4-E2B-it',
      modelVersion: '1',
      promptVersion: promptVersion,
      signature: signature,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
  }

  static Map<String, Object?> _extractJson(String raw) {
    var text = raw.trim();
    final start = text.indexOf('{');
    final end = text.lastIndexOf('}');
    if (start >= 0 && end > start) {
      text = text.substring(start, end + 1);
    }
    final decoded = jsonDecode(text);
    if (decoded is Map<String, Object?>) return decoded;
    if (decoded is Map) return decoded.map((k, v) => MapEntry(k.toString(), v));
    throw const FormatException('AI reply is not a JSON object');
  }

  static String _normalizeCategory(Object? value) {
    final text = value?.toString().trim() ?? '';
    return categories.contains(text) ? text : '其他';
  }

  static String _normalizeTag(String value) {
    var tag = value.trim().replaceAll(RegExp(r'^[#\s]+'), '');
    tag = _synonyms[tag] ?? tag;
    return tag.length > 12 ? tag.substring(0, 12) : tag;
  }
}
