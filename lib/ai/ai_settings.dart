import 'package:aves/ai/ai_taxonomy.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Runtime knobs for LiteRT inference. Defaults favor speed: GPU, 2k context,
/// 512px input, no thinking, short greedy output.
class AiSettings extends ChangeNotifier {
  static final instance = AiSettings._();

  AiSettings._();

  static const backendKey = 'ai_backend';
  static const maxTokensKey = 'ai_max_tokens';
  static const maxOutputKey = 'ai_max_output_tokens';
  static const imageExtentKey = 'ai_image_extent';
  static const thinkingKey = 'ai_thinking';
  static const speculativeKey = 'ai_speculative';
  static const temperatureKey = 'ai_temperature';
  static const topKKey = 'ai_top_k';
  static const systemPromptKey = 'ai_system_prompt';
  static const userPromptKey = 'ai_user_prompt';

  String _backend = 'gpu';
  int _maxTokens = 2048;
  int _maxOutputTokens = 96;
  int _imageExtent = 512;
  bool _thinking = false;
  bool _speculative = false;
  double _temperature = 0;
  int _topK = 1;
  String _systemPrompt = AiTaxonomy.systemPrompt;
  String _userPrompt = AiTaxonomy.userPrompt;

  String get backend => _backend;
  int get maxTokens => _maxTokens;
  int get maxOutputTokens => _maxOutputTokens;
  int get imageExtent => _imageExtent;
  bool get thinking => _thinking;
  bool get speculative => _speculative;
  double get temperature => _temperature;
  int get topK => _topK;
  String get systemPrompt => _systemPrompt;
  String get userPrompt => _userPrompt;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _backend = prefs.getString(backendKey) ?? 'gpu';
    _maxTokens = prefs.getInt(maxTokensKey) ?? 2048;
    _maxOutputTokens = prefs.getInt(maxOutputKey) ?? 96;
    _imageExtent = prefs.getInt(imageExtentKey) ?? 512;
    _thinking = prefs.getBool(thinkingKey) ?? false;
    _speculative = prefs.getBool(speculativeKey) ?? false;
    _temperature = prefs.getDouble(temperatureKey) ?? 0;
    _topK = prefs.getInt(topKKey) ?? 1;
    _systemPrompt = prefs.getString(systemPromptKey) ?? AiTaxonomy.systemPrompt;
    _userPrompt = prefs.getString(userPromptKey) ?? AiTaxonomy.userPrompt;
    notifyListeners();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(backendKey, _backend);
    await prefs.setInt(maxTokensKey, _maxTokens);
    await prefs.setInt(maxOutputKey, _maxOutputTokens);
    await prefs.setInt(imageExtentKey, _imageExtent);
    await prefs.setBool(thinkingKey, _thinking);
    await prefs.setBool(speculativeKey, _speculative);
    await prefs.setDouble(temperatureKey, _temperature);
    await prefs.setInt(topKKey, _topK);
    await prefs.setString(systemPromptKey, _systemPrompt);
    await prefs.setString(userPromptKey, _userPrompt);
  }

  Future<void> setBackend(String value) async {
    _backend = value;
    await _save();
    notifyListeners();
  }

  Future<void> setMaxTokens(int value) async {
    _maxTokens = value;
    await _save();
    notifyListeners();
  }

  Future<void> setMaxOutputTokens(int value) async {
    _maxOutputTokens = value;
    await _save();
    notifyListeners();
  }

  Future<void> setImageExtent(int value) async {
    _imageExtent = value;
    await _save();
    notifyListeners();
  }

  Future<void> setThinking(bool value) async {
    _thinking = value;
    await _save();
    notifyListeners();
  }

  Future<void> setSpeculative(bool value) async {
    _speculative = value;
    await _save();
    notifyListeners();
  }

  Future<void> setTemperature(double value) async {
    _temperature = value;
    await _save();
    notifyListeners();
  }

  Future<void> setTopK(int value) async {
    _topK = value;
    await _save();
    notifyListeners();
  }

  Future<void> setSystemPrompt(String value) async {
    _systemPrompt = value;
    await _save();
    notifyListeners();
  }

  Future<void> setUserPrompt(String value) async {
    _userPrompt = value;
    await _save();
    notifyListeners();
  }

  Future<void> applyPreset(String preset) async {
    switch (preset) {
      case 'speed':
        _backend = 'gpu';
        _maxTokens = 2048;
        _maxOutputTokens = 64;
        _imageExtent = 384;
        _thinking = false;
        _speculative = false;
        _temperature = 0;
        _topK = 1;
        break;
      case 'balanced':
        _backend = 'gpu';
        _maxTokens = 2048;
        _maxOutputTokens = 96;
        _imageExtent = 512;
        _thinking = false;
        _speculative = false;
        _temperature = 0;
        _topK = 1;
        break;
      case 'quality':
        _backend = 'gpu';
        _maxTokens = 4096;
        _maxOutputTokens = 160;
        _imageExtent = 768;
        _thinking = false;
        _speculative = false;
        _temperature = 0;
        _topK = 1;
        break;
    }
    await _save();
    notifyListeners();
  }

  Future<void> resetPrompts() async {
    _systemPrompt = AiTaxonomy.systemPrompt;
    _userPrompt = AiTaxonomy.userPrompt;
    await _save();
    notifyListeners();
  }
}
