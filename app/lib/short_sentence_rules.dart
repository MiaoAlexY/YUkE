// 课本短句练习的纯展示规则。对错由服务端 checkShortSentence 判定。
// 与金句闯关、课外原句、纸笔听写分开。

import 'quote_rules.dart';

enum ShortSentenceMode { dictation, translate, cloze }

const shortSentenceModes = [ShortSentenceMode.dictation, ShortSentenceMode.translate, ShortSentenceMode.cloze];

String shortSentenceModeTitle(ShortSentenceMode mode) => switch (mode) {
      ShortSentenceMode.dictation => '听写',
      ShortSentenceMode.translate => '中译英',
      ShortSentenceMode.cloze => '挖空',
    };

String shortSentenceModeHint(ShortSentenceMode mode) => switch (mode) {
      ShortSentenceMode.dictation => '听句子，把听到的英文写下来。',
      ShortSentenceMode.translate => '看中文，写出英文句子。',
      ShortSentenceMode.cloze => '把句子里挖掉的部分补全。',
    };

ParsedQuote parseShortSentence(String text) => parseQuoteText(text);
