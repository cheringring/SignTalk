import 'package:shared_preferences/shared_preferences.dart';

/// 앱이 접속할 서버 주소.
///
/// 실기기(아이폰 등)는 노트북 서버를 주소로 직접 찾아야 한다. 두 가지 방법이 있다.
/// 1. 앱에서: 로그인 화면 오른쪽 위 "서버 주소" 버튼 → http://<노트북 IP>:5002 입력.
///    기기에 저장되므로 노트북 IP가 바뀌어도 다시 빌드하지 않아도 된다.
/// 2. 빌드할 때: --dart-define=SERVER_URL=http://<노트북 IP>:5002 (앱에서 바꾸면 그 값이 우선)
///
/// 값이 있으면 모든 서비스가 이 주소를 가장 먼저 쓴다. 없으면 예전처럼
/// 에뮬레이터·localhost 주소들을 차례로 시도한다.
class ServerConfig {
  ServerConfig._();

  static const String buildDefault = String.fromEnvironment('SERVER_URL');
  static const String _prefsKey = 'server_url';

  static String _url = buildDefault;

  /// 지금 쓰는 서버 주소. 비어 있으면 지정하지 않은 것이다.
  static String get url => _url;

  /// 앱 시작 때 한 번 부른다(main).
  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefsKey);
      if (saved != null && saved.isNotEmpty) _url = saved;
    } catch (_) {
      // 저장소를 못 읽으면 빌드 기본값을 쓴다
    }
  }

  /// 주소를 저장한다. 빈 값이면 지우고 빌드 기본값으로 돌아간다.
  static Future<void> save(String value) async {
    final normalized = normalize(value);
    final prefs = await SharedPreferences.getInstance();
    if (normalized.isEmpty) {
      await prefs.remove(_prefsKey);
      _url = buildDefault;
    } else {
      await prefs.setString(_prefsKey, normalized);
      _url = normalized;
    }
  }

  /// "172.20.10.3" → "http://172.20.10.3:5002", 끝의 / 제거.
  static String normalize(String value) {
    var v = value.trim();
    if (v.isEmpty) return '';
    if (!v.startsWith('http://') && !v.startsWith('https://')) v = 'http://$v';
    while (v.endsWith('/')) {
      v = v.substring(0, v.length - 1);
    }
    final uri = Uri.tryParse(v);
    if (uri == null || uri.host.isEmpty) return '';
    if (!uri.hasPort) v = '$v:5002';
    return v;
  }
}
