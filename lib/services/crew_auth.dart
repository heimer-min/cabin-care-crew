import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase/supabase.dart';

/// 승무원 명단(crew_profiles)의 한 줄 — 로그인한 승무원
class CrewProfile {
  const CrewProfile({
    required this.crewId,
    required this.displayName,
    this.rank = 'crew',
    this.status = 'active',
    this.qualifiedModels = const [],
    this.employeeNo,
    this.photoPath,
    this.photoDefault = false,
  });
  final String crewId; // crew01
  final String displayName; // 김하늘
  final String rank; // purser(사무장) · crew(승무원) — 사원증 (v4.10)
  final String status; // active(근무) · leave(휴가) · sick(병가)
  final List<String> qualifiedModels; // 비었으면 모든 기종
  final String? employeeNo; // 사번 (운영 페이지가 부여, v4.11) — 없으면 아이디로 대신
  final String? photoPath; // 증명사진 (Storage crew-photos 안 경로)
  final bool photoDefault; // true면 사진이 있어도 기본 프로필(실루엣)로 보임 (2026-11-22, 승무원이 앱에서 전환)

  /// 사원증·팀원 목록에 실제로 보일 사진 경로 (기본 프로필이면 null)
  String? get shownPhotoPath => photoDefault ? null : photoPath;

  /// 사원증·QR에 쓰는 사번
  String get badgeNo => employeeNo ?? crewId.toUpperCase();

  bool get isPurser => rank == 'purser';

  /// 부사무장 (시연 브랜치, rank 'ap')
  bool get isAssistantPurser => rank == 'ap';

  Map<String, Object> toJson() =>
      {
        'crew_id': crewId,
        'display_name': displayName,
        'rank': rank,
        'status': status,
        'qualified_models': qualifiedModels,
        'employee_no': ?employeeNo,
        'photo_path': ?photoPath,
        'photo_default': photoDefault,
      };
  factory CrewProfile.fromJson(Map<String, dynamic> j) => CrewProfile(
        crewId: j['crew_id'] as String,
        displayName: j['display_name'] as String,
        rank: j['rank'] as String? ?? 'crew',
        status: j['status'] as String? ?? 'active',
        qualifiedModels: [for (final m in (j['qualified_models'] as List?) ?? const []) m.toString()],
        employeeNo: j['employee_no'] as String?,
        photoPath: j['photo_path'] as String?,
        photoDefault: j['photo_default'] == true,
      );
}

enum CrewLoginError implements Exception { empty, wrong, notCrew, network }

/// 승무원 로그인 (v3.2, 스위치 FEATURE_CREW_LOGIN) — SPEC 4.2-0
/// 아이디 crew01 → 이메일 crew01@crew.cabincare.test 로 Supabase Auth 로그인,
/// 승무원 명단에 있는 계정만 통과. 세션은 기기에 저장해 다시 열면 이어서 쓴다.
class CrewAuth {
  CrewAuth(this._db, this._prefs) {
    // 토큰이 갱신되면 저장도 갱신 (다음에 열 때 만료된 토큰으로 시작하지 않도록)
    _db.auth.onAuthStateChange.listen((s) {
      final session = s.session;
      if (session != null) _prefs.setString(_sessionKey, jsonEncode(session.toJson()));
    });
  }

  static const domain = 'crew.cabincare.test';
  static const _sessionKey = 'crewSession', _profileKey = 'crewProfile';

  final SupabaseClient _db;
  final SharedPreferences _prefs;
  CrewProfile? profile;

  bool get loggedIn => profile != null;

  /// 로그인 계정 id (배치 현황에서 명단과 접속을 맞춰 보는 값)
  String? get userId => _db.auth.currentUser?.id;

  /// 아이디만 넣으면 승무원 도메인을 붙인다 (이메일 그대로 넣어도 됨)
  static String emailOf(String id) {
    final v = id.trim().toLowerCase();
    return v.contains('@') ? v : '$v@$domain';
  }

  /// 저장된 세션으로 이어서 로그인. 네트워크가 없으면 마지막으로 받은 명단 정보로 일단 들어간다
  Future<void> restore() async {
    final saved = _prefs.getString(_sessionKey);
    if (saved == null) return;
    final cached = _prefs.getString(_profileKey);
    try {
      await _db.auth.recoverSession(saved);
      profile = await _loadProfile();
      if (profile == null) await signOut(); // 명단에서 빠졌으면 로그아웃
    } on AuthException {
      await signOut(); // 세션이 만료·취소됨 → 다시 로그인
    } catch (_) {
      if (cached != null) profile = CrewProfile.fromJson(jsonDecode(cached) as Map<String, dynamic>);
    }
  }

  Future<CrewProfile> signIn(String id, String password) async {
    if (id.trim().isEmpty || password.isEmpty) throw CrewLoginError.empty;
    try {
      await _db.auth.signInWithPassword(email: emailOf(id), password: password);
    } on AuthException catch (e) {
      final m = e.message.toLowerCase();
      throw m.contains('invalid') || m.contains('credentials') || m.contains('not found') ? CrewLoginError.wrong : CrewLoginError.network;
    } catch (_) {
      throw CrewLoginError.network;
    }
    final p = await _loadProfile().catchError((_) => null);
    if (p == null) {
      await _db.auth.signOut();
      throw CrewLoginError.notCrew;
    }
    profile = p;
    return p;
  }

  /// 명단의 이름을 다시 받아 옴 (관리자가 이름을 바꿨을 수 있음). 바뀌었으면 true
  Future<bool> refreshProfile() async {
    if (!loggedIn) return false;
    try {
      final p = await _loadProfile();
      if (p == null) {
        await signOut();
        return true;
      }
      final changed = p.displayName != profile!.displayName || p.rank != profile!.rank || p.status != profile!.status ||
          p.employeeNo != profile!.employeeNo || p.photoPath != profile!.photoPath || p.photoDefault != profile!.photoDefault || p.qualifiedModels.join() != profile!.qualifiedModels.join();
      profile = p;
      return changed;
    } catch (_) {
      return false;
    }
  }

  Future<void> signOut() async {
    profile = null;
    await _prefs.remove(_sessionKey);
    await _prefs.remove(_profileKey);
    try {
      await _db.auth.signOut();
    } catch (_) {}
  }

  Future<CrewProfile?> _loadProfile() async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return null;
    final rows = await _db.from('crew_profiles').select('crew_id, display_name, rank, status, qualified_models, employee_no, photo_path, photo_default').eq('user_id', uid).limit(1);
    if (rows.isEmpty) return null;
    final p = CrewProfile.fromJson(rows.first);
    await _prefs.setString(_profileKey, jsonEncode(p.toJson()));
    final s = _db.auth.currentSession;
    if (s != null) await _prefs.setString(_sessionKey, jsonEncode(s.toJson()));
    return p;
  }
}
