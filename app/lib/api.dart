// 后端接口封装。网页版与后端同源部署；本地调试可用 --dart-define=API_BASE=http://<电脑IP>:3000 指定。

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

class ApiException implements Exception {
  ApiException(this.statusCode, this.message);
  final int statusCode;
  final String message;
  @override
  String toString() => message;
}

class Api {
  Api({http.Client? client, String? baseUrl})
      : _client = client ?? http.Client(),
        _base = baseUrl ?? _defaultBase();

  static const _tokenKey = 'keyu.token';
  final http.Client _client;
  final String _base;
  String? _token;

  static String _defaultBase() {
    const fromEnv = String.fromEnvironment('API_BASE');
    if (fromEnv.isNotEmpty) return fromEnv;
    // 网页版：与页面同源；原生 App 必须通过 API_BASE 指定
    return Uri.base.hasScheme && Uri.base.scheme.startsWith('http') ? Uri.base.origin : 'http://localhost:3000';
  }

  bool get loggedIn => _token != null;

  Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString(_tokenKey);
  }

  Future<void> _saveToken(String? token) async {
    _token = token;
    final prefs = await SharedPreferences.getInstance();
    if (token == null) {
      await prefs.remove(_tokenKey);
    } else {
      await prefs.setString(_tokenKey, token);
    }
  }

  Future<dynamic> _send(String method, String path, [Object? body]) async {
    final req = http.Request(method, Uri.parse('$_base$path'));
    if (_token != null) req.headers['Authorization'] = 'Bearer $_token';
    if (body != null) {
      req.headers['Content-Type'] = 'application/json';
      req.body = jsonEncode(body);
    }
    final http.Response res;
    try {
      res = await http.Response.fromStream(await _client.send(req).timeout(const Duration(seconds: 15)));
    } catch (_) {
      throw ApiException(0, '网络连接失败，请检查网络后重试');
    }
    if (res.statusCode == 204) return null;
    final data = res.body.isEmpty ? null : jsonDecode(utf8.decode(res.bodyBytes));
    if (res.statusCode == 401) await _saveToken(null);
    if (res.statusCode >= 400) {
      final msg = data is Map && data['error'] is String ? data['error'] as String : '请求失败（${res.statusCode}）';
      throw ApiException(res.statusCode, msg);
    }
    return data;
  }

  Future<void> register(String nickname) async {
    final data = await _send('POST', '/api/users', {'nickname': nickname}) as Map<String, dynamic>;
    await _saveToken(data['token'] as String);
  }

  Future<void> logout() => _saveToken(null);

  Future<void> deleteAccount() async {
    await _send('DELETE', '/api/me');
    await _saveToken(null);
  }

  Future<Me> me() async => Me.fromJson(await _send('GET', '/api/me') as Map<String, dynamic>);

  Future<void> setAccent(Accent accent) => _send('PATCH', '/api/me', {'accent': accent.name});

  Future<List<Textbook>> textbooks() async =>
      (await _send('GET', '/api/textbooks') as List).map((e) => Textbook.fromJson(e as Map<String, dynamic>)).toList();

  Future<UnitGroups> groups(int unitId) async =>
      UnitGroups.fromJson(await _send('GET', '/api/units/$unitId/groups') as Map<String, dynamic>);

  Future<GroupContent> group(int unitId, int index) async =>
      GroupContent.fromJson(await _send('GET', '/api/units/$unitId/groups/$index') as Map<String, dynamic>);

  Future<UnitLexicon> lexicon(int unitId) async =>
      UnitLexicon.fromJson(await _send('GET', '/api/units/$unitId/words') as Map<String, dynamic>);

  /// 专项练习或消消乐结束时上报。失败由调用方提示
  Future<void> submitPractice({required int unitId, int? groupIndex, required String mode, required int correct,
      required int total, required int wrong, required int durationMs, bool cleared = false}) =>
      _send('POST', '/api/units/$unitId/practice', {
        'mode': mode, 'groupIndex': groupIndex, 'correct': correct, 'total': total, 'wrong': wrong,
        'durationMs': durationMs, 'cleared': cleared,
      });

  Future<StudyPlan> plan() async => StudyPlan.fromJson(await _send('GET', '/api/plan') as Map<String, dynamic>);

  Future<StudyPlan> setPlan(String tier) async =>
      StudyPlan.fromJson(await _send('PATCH', '/api/plan', {'tier': tier}) as Map<String, dynamic>);

  Future<PassageSet> passages(int unitId) async =>
      PassageSet.fromJson(await _send('GET', '/api/units/$unitId/passages') as Map<String, dynamic>);

  Future<HighlightSet> highlights(int unitId, int index) async =>
      HighlightSet.fromJson(await _send('GET', '/api/units/$unitId/groups/$index/highlights') as Map<String, dynamic>);

  Future<void> markFollow(int unitId, String key, int seq) =>
      _send('POST', '/api/units/$unitId/follow', {'key': key, 'seq': seq});

  Future<QuoteSet> quotes(int unitId) async =>
      QuoteSet.fromJson(await _send('GET', '/api/units/$unitId/quotes') as Map<String, dynamic>);

  /// 上报一关的文本或本机暂代分。不要把录音放进 body。
  Future<QuoteDecision> submitQuote(int unitId, String key, Map<String, Object?> body) async =>
      QuoteDecision.fromJson(await _send('POST', '/api/units/$unitId/quotes/${Uri.encodeComponent(key)}', body)
          as Map<String, dynamic>);

  Future<ShortSentenceSet> shortSentences(int unitId) async =>
      ShortSentenceSet.fromJson(await _send('GET', '/api/units/$unitId/short-sentences') as Map<String, dynamic>);

  Future<ShortSentenceCheck> checkShortSentence(int unitId, String key, Map<String, Object?> body) async =>
      ShortSentenceCheck.fromJson(
          await _send('POST', '/api/units/$unitId/short-sentences/${Uri.encodeComponent(key)}', body) as Map<String, dynamic>);

  /// 保存学到一半的进度。失败只返回 false，不打断学习
  Future<bool> saveProgress(int unitId, int index,
      {required int step, required int stepCount, required int correct, required int answered}) async {
    try {
      await _send('PUT', '/api/units/$unitId/groups/$index/progress',
          {'step': step, 'stepCount': stepCount, 'correct': correct, 'answered': answered});
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> clearProgress(int unitId, int index) => _send('DELETE', '/api/units/$unitId/groups/$index/progress');

  /// 试用埋点：完成一步上报一次。失败忽略，不影响学习
  Future<void> logEvent({required int unitId, required int groupIndex, required int step, required String kind,
      int? wordId, bool? correct, required int durationMs}) async {
    try {
      await _send('POST', '/api/events', {
        'unitId': unitId, 'groupIndex': groupIndex, 'step': step, 'kind': kind,
        'wordId': wordId, 'correct': correct, 'durationMs': durationMs,
      });
    } catch (_) {}
  }

  /// 逐词练习答错一次（不阻塞界面，失败忽略）
  Future<void> reportMistake(int wordId) async {
    try {
      await _send('POST', '/api/words/$wordId/mistake');
    } catch (_) {}
  }

  Future<AnswerResult> answer(int questionId, String answer) async =>
      AnswerResult.fromJson(await _send('POST', '/api/questions/$questionId/answer', {'answer': answer}) as Map<String, dynamic>);

  Future<CompleteResult> completeGroup(int unitId, int index) async =>
      CompleteResult.fromJson(await _send('POST', '/api/units/$unitId/groups/$index/complete') as Map<String, dynamic>);

  Future<List<Word>> reviewToday() async =>
      ((await _send('GET', '/api/review/today') as Map)['words'] as List)
          .map((e) => Word.fromJson(e as Map<String, dynamic>))
          .toList();

  Future<void> submitReview(int wordId, bool correct) => _send('POST', '/api/review/$wordId', {'correct': correct});

  Future<List<WrongQuestion>> wrongQuestions() async =>
      ((await _send('GET', '/api/wrong-questions') as Map)['questions'] as List)
          .map((e) => WrongQuestion.fromJson(e as Map<String, dynamic>))
          .toList();
}
