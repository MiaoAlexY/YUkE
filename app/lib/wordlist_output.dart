import 'wordlist_export.dart';
import 'wordlist_output_io.dart' if (dart.library.html) 'wordlist_output_web.dart' as platform;

WordListOutput createWordListOutput() => platform.createWordListOutput();
