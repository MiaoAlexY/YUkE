// 跟读：先听标准发音，再录音，可回放「我的发音」，并用本地音量给出估算分。
// 没有麦克风、或没采到音量时不打分，仍可继续。

import 'package:material_ui/material_ui.dart';

import '../follow_score.dart';
import '../theme.dart';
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
    final text = Theme.of(context).textTheme;
    final scoreColor = _score == null
        ? AppColors.brand
        : _score!.overall >= 85
            ? AppColors.success
            : _score!.overall >= 60
                ? AppColors.amber
                : AppColors.danger;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SurfaceCard(
        padding: const EdgeInsets.all(22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(
            widget.title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.ink),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            '先听标准发音，再试着说一遍。录音只留在这台设备上。',
            style: text.bodySmall?.copyWith(color: AppColors.inkSecondary),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 18),
          if (widget.headline != null) ...[
            Text(
              widget.headline!,
              style: TextStyle(
                fontSize: isTablet(context) ? 48 : 36,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
          ],
          Center(child: SpeakButton(text: widget.speakText, size: 34)),
          const SizedBox(height: 20),
          if (_blocked)
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.amberSoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.mic_off_rounded, color: AppColors.amberInk, size: 20),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '麦克风不可用（没有授权，或这台设备没有麦克风）。可以先听标准发音，再继续。',
                    style: TextStyle(color: AppColors.amberInk, fontSize: 13.5, height: 1.45),
                  ),
                ),
              ]),
            ),
          FilledButton.tonalIcon(
            style: FilledButton.styleFrom(
              backgroundColor: _recording ? AppColors.danger : AppColors.brandSoft,
              foregroundColor: _recording ? Colors.white : AppColors.brandDark,
              minimumSize: const Size.fromHeight(56),
            ),
            onPressed: (_starting || _continuing) ? null : _toggle,
            icon: Icon(_recording ? Icons.stop_rounded : Icons.mic_rounded, size: 24),
            label: Text(_recording ? '停止录音' : '开始录音'),
          ),
          if (_score != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.canvas,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(children: [
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(color: scoreColor, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 8),
                  Text('本地估算 ${_score!.overall} 分', style: text.titleLarge?.copyWith(color: scoreColor)),
                ]),
                const SizedBox(height: 6),
                Text('完整度 ${_score!.completeness} · 流畅度 ${_score!.fluency}', style: text.titleSmall),
                const SizedBox(height: 4),
                StatusPill(label: _score!.hint, background: scoreColor.withValues(alpha: 0.14), foreground: scoreColor),
                const SizedBox(height: 8),
                Text('准确度暂不评估', style: text.bodySmall, textAlign: TextAlign.center),
                Text('这是本机音量估算，不是发音准确度，也不上传录音。', style: text.bodySmall, textAlign: TextAlign.center),
              ]),
            ),
          ] else if (_unscoredClip)
            Container(
              margin: const EdgeInsets.only(top: 14),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.canvas,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: const Text(
                '这次没采到音量，暂时不打分。可以听自己的发音，或再试一次。',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13.5, color: AppColors.inkSecondary),
              ),
            ),
          if (_clip != null) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _playingMine ? null : _playMine,
              icon: Icon(_playingMine ? Icons.graphic_eq_rounded : Icons.play_circle_outline_rounded),
              label: const Text('听我的发音'),
            ),
          ],
        ]),
      ),
      const SizedBox(height: 18),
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
