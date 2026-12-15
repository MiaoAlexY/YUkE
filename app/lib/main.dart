import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'device_voice.dart';
import 'screens/home.dart';
import 'screens/login.dart';
import 'speech.dart';
import 'theme.dart';
import 'voice.dart';
import 'widgets.dart';

void main() {
  // 网页上录音和朗读插件会在构造时注册到平台通道。绑定还没初始化时，
  // 通道是空的，整页停在白屏。必须先于 DeviceVoice / Speech 调用。
  WidgetsFlutterBinding.ensureInitialized();
  runApp(KeyuApp(api: Api(), speech: Speech(), voice: DeviceVoice()));
}

class KeyuApp extends StatefulWidget {
  const KeyuApp({super.key, required this.api, required this.speech, required this.voice});
  final Api api;
  final Speech speech;
  final Voice voice;

  @override
  State<KeyuApp> createState() => _KeyuAppState();
}

class _KeyuAppState extends State<KeyuApp> {
  late final Future<void> _restore = widget.api.restore();

  @override
  Widget build(BuildContext context) {
    return AppScope(
      api: widget.api,
      speech: widget.speech,
      voice: widget.voice,
      child: MaterialApp(
        title: '课屿',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        home: FutureBuilder<void>(
          future: _restore,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Scaffold(
                body: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      BrandLogo(size: 64),
                      SizedBox(height: 16),
                      SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5)),
                    ],
                  ),
                ),
              );
            }
            return widget.api.loggedIn ? const HomeScreen() : const LoginScreen();
          },
        ),
      ),
    );
  }
}
