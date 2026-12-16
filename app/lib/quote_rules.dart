// 金句闯关的纯展示规则：挖空、关卡顺序、从已记下的进度接着走。
// 能不能过关由服务端 judgeQuote 决定。厂商未选定，这里不发学币，也不解锁模块四。

import 'models.dart';

enum QuoteStage { shadow, cloze, recite }

const quoteStageOrder = [QuoteStage.shadow, QuoteStage.cloze, QuoteStage.recite];

String quoteStageTitle(QuoteStage stage) => switch (stage) {
      QuoteStage.shadow => '第一关 · 跟读',
      QuoteStage.cloze => '第二关 · 填空背诵',
      QuoteStage.recite => '第三关 · 无提示背诵',
    };

class QuotePiece {
  const QuotePiece.text(this.text) : index = null;
  const QuotePiece.blank(this.index) : text = null;
  final String? text;
  final int? index;
}

class ParsedQuote {
  const ParsedQuote(this.forms, this.pieces, this.plain);
  final List<String> forms;
  final List<QuotePiece> pieces;
  final String plain;
}

/// 解析 [[实际词形]]。可有多处挖空。与后端 parseQuoteText 同一写法。
ParsedQuote parseQuoteText(String text) {
  final re = RegExp(r'\[\[(.+?)\]\]');
  final forms = <String>[];
  final pieces = <QuotePiece>[];
  var last = 0;
  for (final m in re.allMatches(text)) {
    final form = m.group(1)!.trim();
    if (form.isEmpty) throw FormatException('挖空不能为空');
    if (m.start > last) pieces.add(QuotePiece.text(text.substring(last, m.start)));
    pieces.add(QuotePiece.blank(forms.length));
    forms.add(form);
    last = m.end;
  }
  if (forms.isEmpty) throw FormatException('金句缺少 [[目标词]]');
  if (last < text.length) pieces.add(QuotePiece.text(text.substring(last)));
  final plain = pieces.map((p) => p.text ?? forms[p.index!]).join();
  return ParsedQuote(forms, pieces, plain);
}

class QuoteResume {
  const QuoteResume(this.sentence, this.stage, this.finished);
  final int sentence;
  final QuoteStage stage;
  final bool finished;
}

/// done 里是 `key/shadow` 这种已经前进过的关。没做完的从第一处接着。
QuoteResume resumeQuotes(List<String> keys, Set<String> done) {
  for (var i = 0; i < keys.length; i++) {
    for (final stage in quoteStageOrder) {
      if (!done.contains('${keys[i]}/${stage.name}')) return QuoteResume(i, stage, false);
    }
  }
  return QuoteResume(keys.length, QuoteStage.shadow, true);
}

Set<String> quoteDone(List<QuoteProgress> progress) => {for (final p in progress) '${p.key}/${p.stage}'};
