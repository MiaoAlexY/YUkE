// 跟读：先听标准发音，再录音，可回放「我的发音」。不评分。
// 麦克风不可用时仍可继续，避免卡住学习。

import 'package:material_ui/material_ui.dart';

import '../widgets.dart';
import 'exercises.dart';

class FollowBox extends StatefulWidget {
  const FollowBox({super.key, required this.speakText, required this.onContinue, this.title = '跟读', this.headline,
      this.continueLabel = '继续', this.autoSpeak = true});
  final String speakText;
  final VoidCallback onContinue;
  final String title;
  final String? headline;
  final String continueLabel;
  final bool autoSpeak;

  @override
  State<FollowBox> createState() => _FollowBoxState();
}

class _FollowBoxState extends State<FollowBox> {
  bool _recording = false;
  bool _blocked = false;
  String? _clip;
  bool _playingMine = false;

  @override
  void initState() {
    super.initState();
    if (widget.autoSpeak) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) AppScope.of(context).speech.speak(widget.speakText);
      });
    }
  }

  Future<void> _toggle() async {
    final voice = AppScope.of(context).voice;
    if (_recording) {
      final clip = await voice.stop();
      if (!mounted) return;
      setState(() {
        _recording = false;
        _clip = clip ?? _clip;
        if (clip == null) _blocked = true;
      });
      return;
    }
    try {
      // 直接 start：网页上要留在这次点击里才会弹出麦克风授权。
      await voice.start();
      if (mounted) setState(() { _recording = true; _blocked = false; });
    } catch (_) {
      if (mounted) setState(() { _recording = false; _blocked = true; });
    }
  }

  Future<void> _playMine() async {
    final clip = _clip;
    if (clip == null) return;
    setState(() => _playingMine = true);
    try {
      await AppScope.of(context).voice.play(clip);
    } catch (_) {
      if (mounted) setState(() => _blocked = true);
    } finally {
      if (mounted) setState(() => _playingMine = false);
    }
  }

  Future<void> _continue() async {
    if (_recording) {
      final clip = await AppScope.of(context).voice.stop();
      _clip = clip ?? _clip;
      _recording = false;
    }
    widget.onContinue();
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(widget.title, style: const TextStyle(fontSize: 18), textAlign: TextAlign.center),
      const SizedBox(height: 8),
      const Text('先听标准发音，再试着说一遍。录音只留在这台设备上，不评分。', textAlign: TextAlign.center),
      const SizedBox(height: 16),
      if (widget.headline != null)
        Text(widget.headline!, style: Theme.of(context).textTheme.headlineMedium, textAlign: TextAlign.center),
      Align(child: SpeakButton(text: widget.speakText, size: 40)),
      const SizedBox(height: 12),
      if (_blocked)
        const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: Text('麦克风不可用（没有授权，或这台设备没有麦克风）。可以先听标准发音，再继续。', textAlign: TextAlign.center),
        ),
      FilledButton.tonal(
        onPressed: _toggle,
        child: Text(_recording ? '停止录音' : '开始录音'),
      ),
      if (_clip != null) ...[
        const SizedBox(height: 8),
        OutlinedButton(onPressed: _playingMine ? null : _playMine, child: const Text('听我的发音')),
      ],
      const SizedBox(height: 16),
      FilledButton(onPressed: _continue, child: Text(widget.continueLabel)),
    ]);
  }
}

/// 逐词「读」：插在「学」之后。
class ReadStep extends StatelessWidget {
  const ReadStep({super.key, required this.word, required this.onDone});
  final String word;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) => FollowBox(
        speakText: word,
        headline: word,
        title: '跟读这个单词',
        onContinue: onDone,
      );
}
