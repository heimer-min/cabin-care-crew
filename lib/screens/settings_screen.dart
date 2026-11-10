import 'package:flutter/material.dart';

import '../config.dart';
import '../state/request_store.dart';
import '../widgets/connection_badge.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.store});
  final RequestStore store;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final _flight = TextEditingController(text: widget.store.flight);
  late final _name = TextEditingController(text: widget.store.crewName);

  @override
  void dispose() {
    _flight.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _done() async {
    final store = widget.store;
    await store.setCrewName(_name.text);
    await store.changeFlight(_flight.text);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return Scaffold(
      appBar: AppBar(
        title: const Text('설정'),
        actions: [TextButton(onPressed: _done, child: const Text('완료', style: TextStyle(fontWeight: FontWeight.w800)))],
      ),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) => ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
          const _Header('담당 항공편'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _flight,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              decoration: const InputDecoration(hintText: '예: KE123', border: OutlineInputBorder()),
            ),
          ),
          const _Footer('승객 QR 주소의 flight 값과 같아야 합니다. 예: ?flight=KE123&seat=24A'),
          const _Header('승무원'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _name,
              decoration: const InputDecoration(hintText: '이름 (요청 담당자로 표시)', border: OutlineInputBorder()),
            ),
          ),
          const _Header('알림'),
          SwitchListTile(title: const Text('새 요청 알림음'), value: store.soundOn, onChanged: store.setSoundOn),
          SwitchListTile(title: const Text('화면 꺼짐 방지'), value: store.keepAwake, onChanged: store.setKeepAwake),
          const _Footer('앱이 화면에 켜져 있는 동안 새 요청을 실시간으로 받습니다. 시연 중에는 화면 꺼짐 방지를 켜 두세요.'),
          const _Header('연결 정보'),
          ListTile(title: const Text('서버'), trailing: Text(Uri.parse(AppConfig.supabaseUrl).host.split('.').first)),
          ListTile(
            title: const Text('상태'),
            trailing: ConnectionBadge(connection: store.connection, onDark: false),
          ),
          ListTile(title: const Text('다시 연결'), leading: const Icon(Icons.refresh), onTap: store.connect),
        ]),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
        child: Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.black54)),
      );
}

class _Footer extends StatelessWidget {
  const _Footer(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
        child: Text(text, style: const TextStyle(fontSize: 12, color: Colors.black45)),
      );
}
