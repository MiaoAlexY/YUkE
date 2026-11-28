// 与 api/src/domain.ts 的消消乐分局、连连看时限保持一致。

const matchPairsPerBoard = 6;

/// 每局最多 6 对。超过的组拆成多局，最后一局可以更少。对数不随对错变化。
List<int> matchBoards(int wordCount) {
  if (wordCount <= 0) return const [];
  final boards = <int>[];
  var left = wordCount;
  while (left > 0) {
    boards.add(left < matchPairsPerBoard ? left : matchPairsPerBoard);
    left -= matchPairsPerBoard;
  }
  return boards;
}

/// PRD 要求连连看限时，没有规定秒数：每对 8 秒，最少 30 秒。
int linkTimeLimitSeconds(int pairs) => pairs <= 0 ? 30 : (pairs * 8 < 30 ? 30 : pairs * 8);
