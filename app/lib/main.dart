import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'device_voice.dart';
import 'screens/home.dart';
import 'screens/login.dart';
import 'speech.dart';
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
    final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF2E9E8F));
    return AppScope(
      api: widget.api,
      speech: widget.speech,
      voice: widget.voice,
      child: MaterialApp(
        title: '课屿',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: scheme,
          useMaterial3: true,
          // 内置字体：英文与音标用 NotoSans，中文回退到 NotoSansSC
          fontFamily: 'NotoSans',
          fontFamilyFallback: const ['NotoSansSC'],
          // 平板与儿童使用：放大触控热区
          materialTapTargetSize: MaterialTapTargetSize.padded,
          filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(minimumSize: const Size(120, 52), textStyle: const TextStyle(fontSize: 18)),
          ),
          outlinedButtonTheme: OutlinedButtonThemeData(
            style: OutlinedButton.styleFrom(minimumSize: const Size(64, 52), textStyle: const TextStyle(fontSize: 18)),
          ),
        ),
        home: FutureBuilder<void>(
          future: _restore,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Scaffold(body: Center(child: CircularProgressIndicator()));
            }
            return widget.api.loggedIn ? const HomeScreen() : const LoginScreen();
          },
        ),
      ),
    );
  }
}
