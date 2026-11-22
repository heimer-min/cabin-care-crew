import 'package:http/http.dart' as http;

/// 모바일: 기본 클라이언트도 응답을 조각조각 넘겨준다
http.Client streamClient() => http.Client();
