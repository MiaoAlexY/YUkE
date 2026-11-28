// 跟读：先听标准发音，再录音，可回放「我的发音」，并用本地音量给出估算分。
// 没有麦克风、或没采到音量时不打分，仍可继续。

import 'package:material_ui/material_ui.dart';

import '../follow_score.dart';
import '../voice.dart';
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
  Voice? _voice;
  bool _recording = false;
  bool _starting = false;
  bool _continuing = false;
  int _gen = 0;
  bool _blocked = false;
  String? _clip;
  bool _playingMine = false;
  FollowScore? _score;
  bool _unscoredClip = false;

  @override
  void initState() {
    super.initState();
    if (widget.autoSpeak) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) AppScope.of(context).speech.speak(widget.speakText);
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _voice = AppScope.of(context).voice;
  }

  @override
  void dispose() {
    _gen++;
    if (_recording || _starting) {
      _voice?.stop();
    }
    super.dispose();
  }

  Future<void> _stopVoice() async {
    try {
      await _voice?.stop();
    } catch (_) {}
  }

  Future<void> _toggle() async {
    if (_continuing || _starting) return;
    final voice = _voice;
    if (voice == null) return;
    if (_recording) {
      final gen = _gen;
      final clip = await voice.stop();
      if (!mounted || gen != _gen) return;
      final score = clip == null ? null : AppScope.of(context).scorer.score(widget.speakText, voice.samples);
      setState(() {
        _recording = false;
        _clip = clip ?? _clip;
        _score = score;
        _unscoredClip = clip != null && score == null;
        if (clip == null) _blocked = true;
      });
      return;
    }
    final gen = ++_gen;
    _starting = true;
    if (mounted) setState(() {});
    try {
      // 直接 start：网页上要留在这次点击里才会弹出麦克风授权。
      await voice.start();
      if (!mounted || gen != _gen) {
        await voice.stop();
        return;
      }
      setState(() { _recording = true; _starting = false; _blocked = false; });
    } catch (_) {
      _starting = false;
      if (mounted && gen == _gen) setState(() { _recording = false; _blocked = true; });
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
    if (_continuing) return;
    _continuing = true;
    _gen++;
    if (mounted) setState(() {});
    if (_recording || _starting) await _stopVoice();
    _recording = false;
    _starting = false;
    if (!mounted) return;
    widget.onContinue();
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(widget.title, style: const TextStyle(fontSize: 18), textAlign: TextAlign.center),
      const SizedBox(height: 8),
      const Text('先听标准发音，再试着说一遍。录音只留在这台设备上。', textAlign: TextAlign.center),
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
        onPressed: (_starting || _continuing) ? null : _toggle,
        child: Text(_recording ? '停止录音' : '开始录音'),
      ),
      if (_score != null) ...[
        const SizedBox(height: 12),
        Text('本地估算 ${_score!.overall} 分', style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
        Text('完整度 ${_score!.completeness} · 流畅度 ${_score!.fluency}', textAlign: TextAlign.center),
        const Text('准确度暂不评估', textAlign: TextAlign.center),
        Text(_score!.hint, textAlign: TextAlign.center),
        const Text('这是本机音量估算，不是发音准确度，也不上传录音。', textAlign: TextAlign.center),
      ] else if (_unscoredClip)
        const Padding(
          padding: EdgeInsets.only(top: 12),
          child: Text('这次没采到音量，暂时不打分。可以听自己的发音，或再试一次。', textAlign: TextAlign.center),
        ),
      if (_clip != null) ...[
        const SizedBox(height: 8),
        OutlinedButton(onPressed: _playingMine ? null : _playMine, child: const Text('听我的发音')),
      ],
      const SizedBox(height: 16),
      FilledButton(onPressed: _continuing ? null : _continue, child: Text(widget.continueLabel)),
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
