import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tourism_mobile/core/design/app_colors.dart';
import 'package:tourism_mobile/core/design/app_typography.dart';
import 'package:tourism_mobile/core/theme/app_images.dart';
import 'package:tourism_mobile/features/profile/application/profile_providers.dart';
import 'package:tourism_mobile/features/profile/data/public_profile_repository.dart';
import 'package:tourism_mobile/features/profile/domain/profile.dart';
import 'package:tourism_mobile/features/profile/presentation/profile_screen.dart';
import 'package:tourism_mobile/features/search/presentation/universal_search_panel.dart';

import '../../support/test_overrides.dart';

const _userId = '90891b09-960a-4574-976f-928d209763f5';

Widget _card(String? cover) => ProviderScope(
  overrides: testSessionOverrides(onboardingCompleted: true),
  child: MaterialApp(
    home: Scaffold(
      body: DiscoveryProfileCard(
        profile: PublicUserProfile(
          id: _userId,
          displayName: 'Дюша',
          coverUrl: cover,
        ),
        onTap: () {},
      ),
    ),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final loader = FontLoader(AppFonts.rubik);
    for (final weight in ['Light', 'Regular', 'Medium', 'SemiBold', 'Bold']) {
      loader.addFont(rootBundle.load('assets/fonts/Rubik-$weight.ttf'));
    }
    await loader.load();
    var sdk = File(Platform.resolvedExecutable).parent;
    while (!File('${sdk.path}/bin/flutter').existsSync() &&
        sdk.parent.path != sdk.path) {
      sdk = sdk.parent;
    }
    final icons = FontLoader('MaterialIcons')
      ..addFont(
        File(
          '${sdk.path}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
        ).readAsBytes().then(ByteData.sublistView),
      );
    await icons.load();
  });
  for (final cover in <String?>[null, '', 'javascript:alert(1)']) {
    testWidgets(
      'person without a usable cover uses the profile artwork: $cover',
      (tester) async {
        await tester.pumpWidget(_card(cover));
        await tester.pumpAndSettle();
        final images = tester.widgetList<Image>(find.byType(Image));
        expect(
          images.any(
            (image) =>
                image.image == const AssetImage(AppImages.defaultProfileCover),
          ),
          isTrue,
        );
        expect(
          images
              .where((image) => image.image is AssetImage)
              .map((image) => (image.image as AssetImage).assetName),
          isNot(contains(AppImages.routeFallbackAsset(_userId))),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('a custom bundled profile cover stays selected', (tester) async {
    await tester.pumpWidget(_card(AppImages.coastalBayHills));
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<Image>(find.byType(Image))
          .any(
            (image) =>
                image.image == const AssetImage(AppImages.coastalBayHills),
          ),
      isTrue,
    );
  });

  testWidgets('a broken custom cover falls back to the profile artwork', (
    tester,
  ) async {
    await tester.pumpWidget(
      _card('assets/images/nonexistent-profile-cover.webp'),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      tester
          .widgetList<Image>(find.byType(Image))
          .any(
            (image) =>
                image.image == const AssetImage(AppImages.defaultProfileCover),
          ),
      isTrue,
    );
  });

  testWidgets('profile cover visual fixtures', (tester) async {
    final captureDir = Platform.environment['FRONTEND113_CAPTURE_DIR'];
    if (captureDir == null) return;
    final phase = Platform.environment['FRONTEND113_CAPTURE_PHASE'] ?? 'after';
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(393, 852);
    addTearDown(() {
      tester.view
        ..resetDevicePixelRatio()
        ..resetPhysicalSize();
    });
    final boundary = GlobalKey();
    Widget shell(Widget child) => ProviderScope(
      overrides: [
        ...testSessionOverrides(onboardingCompleted: true),
        publicProfileProvider.overrideWith(
          (ref, id) async => const ProfileSnapshot(
            displayName: 'Дюша',
            rank: ProfileRank(
              title: 'Новичок',
              progressPoints: 0,
              nextRankPoints: 1000,
              leaderboardPlace: 0,
            ),
            coverImageAsset: AppImages.defaultProfileCover,
            achievementPages: [],
            publishedRoutes: [],
          ),
        ),
      ],
      child: MaterialApp(
        theme: ThemeData(
          fontFamily: AppFonts.rubik,
          scaffoldBackgroundColor: AppColors.pageSurface,
        ),
        home: RepaintBoundary(
          key: boundary,
          child: Scaffold(body: child),
        ),
      ),
    );
    Future<void> capture(String name) async {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 150));
        await tester.runAsync(
          () async => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
      }
      final renderer =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final frame = await renderer.toImage(pixelRatio: 2);
        final bytes = await frame.toByteData(format: ui.ImageByteFormat.png);
        final directory = Directory(captureDir);
        await directory.create(recursive: true);
        await File(
          '${directory.path}/$name-$phase.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
        frame.dispose();
      });
    }

    await tester.pumpWidget(
      shell(
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 32),
              const Text('Люди:', style: AppTypography.sectionTitle),
              const SizedBox(height: 16),
              DiscoveryProfileCard(
                profile: const PublicUserProfile(
                  id: _userId,
                  displayName: 'Дюша',
                ),
                onTap: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await capture('search-no-cover');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(shell(const ProfileScreen(userId: _userId)));
    await tester.pumpAndSettle();
    await capture('profile-no-cover');
    expect(tester.takeException(), isNull);
  });
}
