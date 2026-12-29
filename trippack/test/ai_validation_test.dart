import 'package:flutter_test/flutter_test.dart';
import 'package:trippack/core/api/online_services.dart';
import 'package:trippack/core/config/app_config.dart';

void main() {
  test('AI suggestion validator rejects invented IDs and removes "safe"', () {
    final results = validateAiSuggestions(
      allowedIds: {'osm/1', 'osm/2'},
      rawSuggestions: [
        {
          'id': 'osm/1',
          'reason': 'Very safe indoor cafe for rain',
          'caution': '',
        },
        {
          'id': 'hallucinated/999',
          'reason': 'Invented waterfall',
          'caution': 'None',
        },
      ],
    );

    expect(results.length, 1);
    expect(results.first.id, 'osm/1');
    expect(results.first.reason.toLowerCase().contains('safe'), isFalse);
    expect(results.first.caution, AppConfig.rainCautionText);
  });
}
