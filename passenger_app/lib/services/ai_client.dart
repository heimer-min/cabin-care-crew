import 'dart:async';
import 'dart:convert';

import 'package:cabin_core/cabin_core.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'stream_client.dart';

/// AI 답 한 개 (젯슨 AI 서버 /v1/assist)
class AiAnswer {
  const AiAnswer({required this.reply, required this.lines, required this.needsCrew, this.seconds, this.unavailable = const [], this.sources = const []});

  /// 출처 (날씨·뉴스·검색 링크, 서버 v4.14) — 말풍선 아래 작은 회색 줄
  final List<AiSource> sources;
  final String reply;

  /// 품절·제공 중단이라 서버가 요청 후보에서 뺀 것 (한국어 항목 이름 또는 기내식 값, v4.4)
  final List<String> unavailable;
  final List<RequestLine> lines; // 서버가 서비스 목록과 대조한 요청 후보 (없으면 질문에 대한 답)
  final bool needsCrew; // 의료·응급 → 호출 버튼 안내
  final double? seconds;

  factory AiAnswer.fromJson(Map<String, dynamic> j) => AiAnswer(
        reply: j['reply'] as String? ?? '',
        lines: [
          for (final e in (j['items'] as List? ?? const []))
            RequestLine.fromJson(Map<String, dynamic>.from(e as Map)),
        ],
        needsCrew: j['needs_crew'] == true,
        seconds: ((j['timing'] as Map?)?['seconds'] as num?)?.toDouble(),
        unavailable: [for (final e in (j['unavailable'] as List? ?? const [])) e.toString()],
        sources: [
          for (final e in (j['sources'] as List? ?? const []))
            if (e is Map) AiSource.fromJson(Map<String, dynamic>.from(e)),
        ],
      );
}

/// notFlying: 좌석 QR 승객인데 그 기체가 운항 중이 아님(서버 403 NOT_FLYING, 시연 브랜치)
/// 답의 출처 한 줄 {title, source, link}
class AiSource {
  const AiSource({required this.title, this.source, this.link});
  final String title;
  final String? source;
  final String? link; // https만 열림
  factory AiSource.fromJson(Map<String, dynamic> j) =>
      AiSource(title: (j['title'] ?? j['source'] ?? '').toString(), source: j['source']?.toString(), link: j['link']?.toString());
  Uri? get safeUri {
    final u = Uri.tryParse(link ?? '');
    return u != null && u.scheme == 'https' && u.host.isNotEmpty ? u : null;
  }
}

/// 스트리밍 중 화면에 알려 줄 것: 트랙(service|general) · 쓰는 도구 이름 · 지금까지 흘러온 글
class AiProgress {
  const AiProgress({this.track, this.tool, this.text = ''});
  final String? track, tool;
  final String text;
}

enum AiError implements Exception { unavailable, tooMany, login, notFlying, other }

/// 앞 대화를 서버 `history` 모양으로 (v4.12, UI_SPEC 4.6.5 '대화 이어 가기')
/// turns: 화면의 말풍선 순서대로 (승객 말이면 answer 없음). 오류 말풍선은 넣지 않는다. 최근 [max]개만.
List<Map<String, dynamic>> aiHistory(List<({String text, AiAnswer? answer})> turns, {int max = 8}) {
  final out = <Map<String, dynamic>>[
    for (final t in turns)
      if (t.answer == null)
        {'role': 'user', 'text': t.text}
      else
        {
          'role': 'assistant',
          'text': t.answer!.reply,
          'needs_crew': t.answer!.needsCrew,
          'items': [
            for (final l in t.answer!.lines) {'category': l.category, 'item': l.item, 'quantity': l.quantity, 'meal': l.meal},
          ],
        },
  ];
  return out.length > max ? out.sublist(out.length - max) : out;
}

/// 젯슨 로컬 AI 서버 호출 (v3.3, 스위치 FEATURE_AI_CHAT) — docs/DESIGN_V33.md
/// 서버 주소는 앱에 넣지 않고 Supabase app_config.ai_url에서 읽는다(터널 주소가 바뀌어도 다시 빌드 불필요).
class AiClient {
  AiClient(this._db);
  final SupabaseClient _db;
  String? _url;

  /// 쓸 수 있는지: 주소가 있고 /health가 모델 준비됨을 알려야 true
  Future<bool> available() async {
    try {
      final rows = await _db.from('app_config').select('value').eq('key', 'ai_url').limit(1);
      final url = rows.isEmpty ? '' : (rows.first['value'] as String? ?? '').trim();
      if (url.isEmpty) return false;
      final res = await http.get(Uri.parse('$url/health')).timeout(const Duration(seconds: 10)); // 첫 연결이 느릴 때 '이용 불가'로 잘못 뜨지 않게 (6→10초)
      final ok = res.statusCode == 200 && (jsonDecode(res.body) as Map)['ok'] == true;
      _url = ok ? url : null;
      return ok;
    } catch (_) {
      _url = null;
      return false;
    }
  }

  /// 질문·요청 보내기. 항공편 정보는 서버가 내 예약으로 직접 조회(booking id만 보냄)
  /// history: 앞 대화([aiHistory]) — 서버가 모델에 앞 대화로 넘긴다(v4.12). 서버는 저장하지 않음
  /// (시연 브랜치) 좌석 QR 승객은 로그인 없이 tailNo·seat를 보냄 → 서버가 그 기체의 운항 중 편을 찾는다 (UI_SPEC 7.5)
  Future<AiAnswer> ask(String message,
      {required String lang, String? bookingId, String? tailNo, String? seat, List<Map<String, dynamic>> history = const []}) async {
    final url = _url;
    final qr = tailNo != null && seat != null;
    final token = _db.auth.currentSession?.accessToken;
    if (url == null) throw AiError.unavailable;
    if (!qr && token == null) throw AiError.login;
    try {
      final res = await http
          .post(
            Uri.parse('$url/v1/assist'),
            headers: {'Content-Type': 'application/json', if (!qr) 'Authorization': 'Bearer $token'},
            body: jsonEncode(qr
                ? {'message': message, 'lang': lang, 'tail_no': tailNo, 'seat': seat, 'history': history}
                : {'message': message, 'lang': lang, 'booking_id': bookingId, 'history': history}),
          )
          .timeout(const Duration(seconds: 60));
      switch (res.statusCode) {
        case 200:
          return AiAnswer.fromJson(jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>);
        case 401:
          throw AiError.login;
        case 403 when qr:
          throw AiError.notFlying; // NOT_FLYING — 비행 시작 전·종료 뒤
        case 429:
          throw AiError.tooMany;
        default:
          throw AiError.unavailable;
      }
    } on AiError {
      rethrow;
    } on TimeoutException {
      throw AiError.unavailable;
    } catch (_) {
      throw AiError.unavailable;
    }
  }

  /// 스트리밍으로 묻기 (POST /v1/assist/stream, 줄마다 JSON) — 일반 대화는 글자가 흐르고, 서비스 요청은 done 한 번.
  /// 끝나면 서버가 확정한 답(done.result)을 돌려준다. 흐르기 전 오류는 HTTP 상태(403·429), 흐르는 중 오류는 type:error.
  Future<AiAnswer> askStream(String message,
      {required String lang, String? bookingId, String? tailNo, String? seat, List<Map<String, dynamic>> history = const [], void Function(AiProgress p)? onProgress}) async {
    final url = _url;
    final qr = tailNo != null && seat != null;
    final token = _db.auth.currentSession?.accessToken;
    if (url == null) throw AiError.unavailable;
    if (!qr && token == null) throw AiError.login;
    final client = streamClient();
    try {
      final req = http.Request('POST', Uri.parse('$url/v1/assist/stream'))
        ..headers.addAll({'Content-Type': 'application/json', if (!qr) 'Authorization': 'Bearer $token'})
        ..body = jsonEncode(qr
            ? {'message': message, 'lang': lang, 'tail_no': tailNo, 'seat': seat, 'history': history}
            : {'message': message, 'lang': lang, 'booking_id': bookingId, 'history': history});
      final res = await client.send(req).timeout(const Duration(seconds: 60));
      switch (res.statusCode) {
        case 200:
          break;
        case 401:
          throw AiError.login;
        case 403 when qr:
          throw AiError.notFlying;
        case 429:
          throw AiError.tooMany;
        default:
          throw AiError.unavailable;
      }
      String? track, tool;
      final buf = StringBuffer();
      AiAnswer? done;
      await for (final line in res.stream.transform(utf8.decoder).transform(const LineSplitter()).timeout(const Duration(seconds: 60))) {
        if (line.trim().isEmpty) continue;
        final Map<String, dynamic> e;
        try {
          e = jsonDecode(line) as Map<String, dynamic>;
        } catch (_) {
          continue;
        }
        switch (e['type']) {
          case 'start':
            track = e['track'] as String?;
          case 'tool':
            tool = e['name'] as String?;
          case 'delta':
            buf.write(e['text'] ?? '');
            tool = null;
          case 'done':
            done = AiAnswer.fromJson(Map<String, dynamic>.from(e['result'] as Map));
          case 'error':
            throw AiError.unavailable;
        }
        onProgress?.call(AiProgress(track: track, tool: tool, text: buf.toString()));
      }
      if (done == null) throw AiError.unavailable;
      return done;
    } on AiError {
      rethrow;
    } catch (_) {
      throw AiError.unavailable;
    } finally {
      client.close();
    }
  }
}
