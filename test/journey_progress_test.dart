import 'package:flutter_test/flutter_test.dart';
import 'package:idireksyon_frontend/features/roadmap/id_journey.dart';
import 'package:idireksyon_frontend/services/journey_progress.dart';
import 'package:idireksyon_frontend/services/offline_preparation.dart';

import 'fixtures/roadmap_auth.dart';

Map<String, dynamic> weightedJourney({int prepared = 3}) => {
  'id': 1,
  'total_steps': 11,
  'completed_steps': prepared,
  'progress_percentage': prepared == 3 ? 50 : 0,
  'completed_step_identities': <String>[],
  'plan': {
    ...planData(
      [1],
      [
        {
          ...planStep(1, 'Target'),
          'application_steps': [
            for (var i = 1; i <= 7; i++) {'id': i, 'title': 'Guide $i'},
          ],
          'confirmed_preparation': [
            {
              ...planStep(1, 'Required evidence'),
              'type': 'unresolved_requirement',
              'kind': 'requirement',
              'resolution_key': 'government_id:1:set:1:group:1',
              'owner_key': 'government_id:1',
              'message': 'Prepare evidence.',
              'required_count': 3,
              'prepared_count': prepared,
              'preparation_status': prepared == 3 ? 'satisfied' : 'pending',
              'selected_way_id': 1,
              'accepted_ways': [
                {
                  'way_id': 1,
                  'selected': true,
                  'items': [
                    for (var i = 1; i <= 3; i++)
                      {
                        'item_id': i,
                        'type': 'custom',
                        'can_confirm': true,
                        'confirmed': i <= prepared,
                      },
                  ],
                },
              ],
            },
          ],
        },
      ],
    ),
    'journey_version': 3,
  },
};

void main() {
  test('saved journey uses the backend section percentage instead of its flat task count', () {
    final journey = IdJourney.fromJson(weightedJourney());
    expect(journey.completedSteps, 3);
    expect(journey.totalSteps, 11);
    expect(journey.completionLabel, '50%');
    expect(journey.completionProgress, .5);
    expect(journey.isCompleted, isFalse);
    final changed = weightedJourney(prepared: 0);
    journey.applyCompletion(IdJourney.fromJson(changed));
    expect(journey.completionLabel, '0%');
  });

  test('offline preparation and undo use the same section weights', () {
    var row = weightedJourney(prepared: 0);
    for (var i = 1; i <= 3; i++) {
      row = projectPreparation(row, {
        'journey_id': 1,
        'resolution': {
          'key': 'government_id:1:set:1:group:1',
          'way_id': 1,
          'item_id': i,
        },
      });
      expect(row['progress_percentage'], [17, 33, 50][i - 1]);
    }
    row = projectPreparation(row, {
      'journey_id': 1,
      'resolution': {
        'key': 'government_id:1:set:1:group:1',
        'way_id': 1,
        'item_id': 3,
        'unconfirm': true,
      },
    });
    expect(row['progress_percentage'], 33);
    expect(IdJourney.fromJson(row).completionLabel, '33%');
    expect(row['completed_step_identities'], isEmpty);
  });

  test('supporting applications, conditions, and final receipt retain their own weights', () {
    final plan = weightedJourney()['plan'] as Map;
    expect(journeySectionPercentage(plan, []), 50);
    expect(journeySectionPercentage(plan, ['government_id:1:guide:1']), 56);
    final target = (plan['steps'] as List).single as Map;
    (target['confirmed_preparation'] as List).add({
      'required_count': 2,
      'prepared_count': 0,
      'preparation_status': 'not_applicable',
    });
    final guides = [for (var i = 1; i <= 7; i++) 'government_id:1:guide:$i'];
    expect(journeySectionPercentage(plan, guides), 94);
    expect(journeySectionPercentage(plan, [...guides, 'government_id:1']), 100);
    (plan['steps'] as List).add(
      planStep(2, 'Approved supporting ID', selected: false),
    );
    expect(journeySectionPercentage(plan, []), 33);
    expect(journeySectionPercentage(plan, ['government_id:2']), 67);
  });
}
