import 'package:fetch_client/fetch_client.dart';
import 'package:http/http.dart' as http;

/// 웹: 기본 BrowserClient는 응답을 다 받은 뒤에 넘겨줘서 글자가 흐르지 않음 → fetch 기반 클라이언트
http.Client streamClient() => FetchClient(mode: RequestMode.cors);
