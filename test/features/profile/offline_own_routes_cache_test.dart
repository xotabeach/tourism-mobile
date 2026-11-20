import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tourism_mobile/features/profile/data/offline_own_routes_cache.dart';
import 'package:tourism_mobile/features/routes/domain/route.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'a cached own route is only returned to the account that saved it',
    () async {
      SharedPreferences.setMockInitialValues({});
      final cache = SharedPreferencesOfflineOwnRoutesCache();
      await cache.save('first', const [
        RouteSummary(
          id: 'draft-1',
          name: 'Черновик',
          slug: 'draft',
          shortDescription: null,
          stopsCount: 0,
          publicationStatus: 'draft',
        ),
      ]);
      final reopened = SharedPreferencesOfflineOwnRoutesCache();
      expect((await reopened.read('first'))?.single.id, 'draft-1');
      expect(await reopened.read('second'), isNull);
    },
  );
}
