import 'package:flutter_test/flutter_test.dart';
import 'package:sst_cam_app/core/models/team.dart';

void main() {
  test('only scored past matches contribute to played and record', () {
    final stats = TeamStats.fromMatches([
      const TeamMatch(
        id: 'unscored',
        opponent: 'A',
        date: '2026-12-13',
        result: 'W',
        clips: 0,
        sizeMb: 0,
      ),
      const TeamMatch(
        id: 'scored',
        opponent: 'B',
        date: '2026-12-12',
        result: 'W 3–1',
        clips: 0,
        sizeMb: 0,
      ),
      const TeamMatch(
        id: 'upcoming',
        opponent: 'C',
        date: '2026-12-14',
        result: 'L 0–2',
        clips: 0,
        sizeMb: 0,
        kind: MatchKind.upcoming,
      ),
    ]);
    expect(stats.played, 1);
    expect(stats.wins, 1);
    expect(stats.draws, 0);
    expect(stats.losses, 0);
    expect(stats.goalsFor, 3);
    expect(stats.goalsAgainst, 1);
    expect(stats.lastMatchDate, '2026-12-12');
  });
}
