import 'package:flutter/material.dart';

import 'package:tourism_mobile/core/design/app_colors.dart';

abstract final class AppIconography {
  static const String _root = 'assets/icons/raster';

  static const String arrow = '$_root/arrow.png';
  static const String bell = '$_root/bell.png';
  static const String download = '$_root/download.png';

  /// Solar «cup-star», the route finished screen.
  static const String finishCup = '$_root/finish_cup.png';
  static const String filter = '$_root/filter.png';
  static const String heart = '$_root/heart.png';
  static const String home = '$_root/home.png';
  static const String map = '$_root/map.png';
  static const String menu = '$_root/menu.png';
  static const String phone = '$_root/phone.png';
  static const String play = '$_root/play.png';
  static const String build = '$_root/plus.png';
  static const String profile = '$_root/profile_outline.png';
  static const String profileSelected = '$_root/profile_filled.png';
  static const String routes = '$_root/routes.png';
  static const String search = '$_root/search.png';
  static const String sendToEnd = '$_root/send_to_end.png';
  static const String variant17 = '$_root/variant_17.png';
  static const String click = '$_root/click.png';

  // Profile «Статистика» (solar icons from the design, 2026-09-21)
  static const String statRoutesCompleted = '$_root/stat_routes_completed.png';
  static const String statDistance = '$_root/stat_distance.png';

  /// Solar «alarm», the «Всего в пути» row of the route run screen.
  static const String execAlarm = '$_root/exec_alarm.png';

  /// Filled blue alarm on the «too fast» mark sheet (DESIGN-4, own colours).
  static const String execAlarmBold = '$_root/exec_alarm_bold.png';

  /// Blue Solar «siren» of the «clear notifications» dialog (DESIGN-8, own
  /// colours).
  static const String inboxClearSiren = '$_root/inbox_clear_siren.png';

  /// White Solar «home-angle-2» in the blue overnight circle of a route's
  /// stop list (FRONTEND-68, own colours).
  static const String routeOvernightHome = '$_root/route_overnight_home.png';

  /// Red circled cross on a stop whose mark was not delivered (DESIGN-4,
  /// own colours).
  static const String execUndelivered = '$_root/exec_undelivered.png';

  /// Blue map point on the «not there yet» mark sheet (DESIGN-4 set, own
  /// colours).
  static const String execNotThere = '$_root/exec_not_there.png';

  // Home card of a run in progress (DESIGN-12 №1, FRONTEND-34).
  static const String runPlay = '$_root/run_play.png';
  static const String runPause = '$_root/run_pause.png';
  static const String runClock = '$_root/run_clock.png';
  static const String runOffline = '$_root/run_offline.png';

  /// Solar «map-point-bold», the next stop on the home run card.
  static const String runPin = '$_root/run_pin.png';

  /// Solar «cup-star», the «Маршрут пройден» pill of the review ask.
  static const String runCup = '$_root/run_cup.png';
  static const String statRoutesCreated = '$_root/stat_routes_created.png';
  static const String statArticles = '$_root/stat_articles.png';
  static const String statLikes = '$_root/stat_likes.png';
  static const String statReviews = '$_root/stat_reviews.png';

  static const List<String> profileStatAssets = [
    statRoutesCompleted,
    statDistance,
    statRoutesCreated,
    statArticles,
    statLikes,
    statReviews,
  ];

  // Profile carousel end cards (Solar bold, drawn as-is in their own blue)
  static const String stubNewArticle = '$_root/stub_new_article.png';
  static const String stubNewRoute = '$_root/stub_new_route.png';
  static const String stubAllArticles = '$_root/stub_all_articles.png';
  static const String stubAllRoutes = '$_root/stub_all_routes.png';

  // Home «preferences» pop-up (Solar, drawn as-is in their own blue)
  static const String promptStar = '$_root/prompt_star.png';
  static const String promptInterests = '$_root/prompt_interests.png';
  static const String promptDifficulty = '$_root/prompt_difficulty.png';
  static const String promptFamily = '$_root/prompt_family.png';
  static const String promptCheck = '$_root/prompt_check.png';

  // Route parameter rows in AI chat cards (Solar bold, FRONTEND-12)
  static const String paramBudget = '$_root/param_budget.png';
  static const String paramDifficulty = '$_root/param_difficulty.png';
  static const String paramLocality = '$_root/param_locality.png';
  static const String paramDistance = '$_root/param_distance.png';

  /// Outline place and distance marks on the chat route card photo (FRONTEND-41).
  static const String chatCardLocality = '$_root/chat_card_locality.png';
  static const String chatCardDistance = '$_root/chat_card_distance.png';

  // Settings — section roots
  static const String settingsProfile = '$_root/settings_profile.png';
  static const String settingsNotifications =
      '$_root/settings_notifications.png';
  static const String settingsOffline = '$_root/settings_offline.png';
  static const String settingsSupport = '$_root/settings_support.png';
  static const String settingsAbout = '$_root/settings_about.png';

  /// Already red (the design colours it apart from the other rows), drawn
  /// as-is rather than through the tinted variants.
  static const String settingsLogout = '$_root/settings_logout.png';

  /// Filled blue «?» of the help assistant, also drawn as-is.
  static const String settingsHelpAssistant =
      '$_root/settings_help_assistant.png';

  // Settings — «О приложении» (solar icons from the design, 2026-09-21)
  static const String settingsLegalTerms = '$_root/settings_legal_terms.png';
  static const String settingsLegalPrivacy =
      '$_root/settings_legal_privacy.png';
  static const String settingsLegalPersonalData =
      '$_root/settings_legal_personal_data.png';
  static const String settingsLegalModeration =
      '$_root/settings_legal_moderation.png';
  static const String settingsLegalRefunds =
      '$_root/settings_legal_refunds.png';
  static const String settingsCompanyDetails =
      '$_root/settings_company_details.png';
  static const String settingsContacts = '$_root/settings_contacts.png';

  // Settings — «Настройки приложения» (solar icons, 2026-09-21)
  static const String settingsAppPrefs = '$_root/settings_app_prefs.png';
  static const String settingsAppIcon = '$_root/settings_app_icon.png';
  static const String settingsReduceMotion =
      '$_root/settings_reduce_motion.png';
  static const String settingsAppHaptics = '$_root/settings_app_haptics.png';

  // Settings — «Настройка предпочтений» (solar icons, FRONTEND-21)
  static const String settingsPrefInterests =
      '$_root/settings_pref_interests.png';
  static const String settingsPrefDifficulty =
      '$_root/settings_pref_difficulty.png';
  static const String settingsPrefDuration =
      '$_root/settings_pref_duration.png';
  static const String settingsPrefKids = '$_root/settings_pref_kids.png';
  static const String settingsPrefPets = '$_root/settings_pref_pets.png';

  // Settings — profile
  static const String settingsChangeName = '$_root/settings_change_name.png';
  static const String settingsCharacter = '$_root/settings_character.png';
  static const String settingsInvites = '$_root/settings_invites.png';
  static const String settingsChangePhoto = '$_root/settings_change_photo.png';
  static const String settingsChangePhone = '$_root/settings_change_phone.png';
  static const String settingsChangePreferences =
      '$_root/settings_change_preferences.png';
  static const String settingsChat = '$_root/settings_chat.png';

  /// История чатов с ИИ — иконка от дизайнера (chat_story.svg, 2026-09-04).
  static const String settingsChatHistory = '$_root/settings_chat_history.png';

  /// One past AI chat in «Истории чатов с ИИ» (solar chat-line, 2026-09-21).
  static const String settingsChatLine = '$_root/settings_chat_line.png';

  // Settings — notifications
  static const String settingsPush = '$_root/settings_push.png';
  static const String settingsSms = '$_root/settings_sms.png';
  static const String settingsVibro = '$_root/settings_vibro.png';

  /// Solar «streets-map-point», the location switch in app settings
  /// (DESIGN-4).
  static const String settingsGeolocation = '$_root/settings_geolocation.png';

  // Settings — offline
  static const String settingsAutoDownload =
      '$_root/settings_auto_download.png';
  static const String settingsAskDownload = '$_root/settings_ask_download.png';

  // Settings — support / FAQ
  static const String settingsFaqRoutes = '$_root/settings_faq_routes.png';
  static const String settingsFaqApp = '$_root/settings_faq_app.png';
  static const String settingsTravelPoints =
      '$_root/settings_travel_points.png';
  static const String settingsTravelPlus = '$_root/settings_travel_plus.png';
  static const String settingsReport = '$_root/settings_report.png';
  static const String settingsRate = '$_root/settings_rate.png';

  /// Solar icons of the article editor's «add block» bar and block delete.
  static const String editorBlockText = '$_root/editor_block_text.png';
  static const String editorBlockPhoto = '$_root/editor_block_photo.png';
  static const String editorBlockQuote = '$_root/editor_block_quote.png';
  static const String editorBlockList = '$_root/editor_block_list.png';
  static const String editorBlockDivider = '$_root/editor_block_divider.png';
  static const String editorBlockDelete = '$_root/editor_block_delete.png';

  static const List<String> settingsAssets = [
    settingsProfile,
    settingsNotifications,
    settingsOffline,
    settingsSupport,
    settingsAbout,
    settingsLegalTerms,
    settingsLegalPrivacy,
    settingsLegalPersonalData,
    settingsLegalModeration,
    settingsLegalRefunds,
    settingsCompanyDetails,
    settingsContacts,
    settingsAppPrefs,
    settingsAppIcon,
    settingsReduceMotion,
    settingsAppHaptics,
    settingsPrefInterests,
    settingsPrefDifficulty,
    settingsPrefDuration,
    settingsPrefKids,
    settingsPrefPets,
    settingsChangeName,
    settingsChangePhoto,
    settingsChangePhone,
    settingsChangePreferences,
    settingsChat,
    settingsChatLine,
    settingsPush,
    settingsSms,
    settingsVibro,
    settingsGeolocation,
    settingsAutoDownload,
    settingsAskDownload,
    settingsFaqRoutes,
    settingsFaqApp,
    settingsTravelPoints,
    settingsTravelPlus,
    settingsReport,
    settingsRate,
  ];

  static const List<String> runtimeAssets = [
    arrow,
    bell,
    download,
    filter,
    heart,
    home,
    map,
    menu,
    phone,
    play,
    build,
    profileSelected,
    profile,
    routes,
    search,
    sendToEnd,
    variant17,
    click,
    ...settingsAssets,
    ...profileStatAssets,
    paramBudget,
    paramDifficulty,
    paramLocality,
    paramDistance,
  ];

  static String inkAsset(String asset) {
    return asset.replaceFirst('/raster/', '/raster/ink/');
  }

  static String mutedAsset(String asset) {
    return asset.replaceFirst('/raster/', '/raster/muted/');
  }

  static String accentAsset(String asset) {
    return asset.replaceFirst('/raster/', '/raster/accent/');
  }

  static String profileAsset(String asset) {
    return asset.replaceFirst('/raster/', '/raster/profile/');
  }

  static List<String> get bundledAssets => [
    ...runtimeAssets,
    ...runtimeAssets.map(inkAsset),
    ...runtimeAssets.map(mutedAsset),
    ...runtimeAssets.map(profileAsset),
    ...settingsAssets.map(accentAsset),
  ];

  static const double navigation = 28;
  static const double action = 24;
  static const double metadata = 18;
  static const double settings = 28;

  /// True when [color] is the settings accent blue (not gray/black/white).
  static bool isAccentBlue(Color color) {
    const target = AppColors.accentBlueIcon;
    final dr = (color.r - target.r).abs();
    final dg = (color.g - target.g).abs();
    final db = (color.b - target.b).abs();
    return dr + dg + db < 0.35;
  }

  static bool isProfileStatColor(Color color) {
    const target = AppColors.profileStatIcon;
    final dr = (color.r - target.r).abs();
    final dg = (color.g - target.g).abs();
    final db = (color.b - target.b).abs();
    return dr + dg + db < 0.08;
  }
}

class AppAssetIcon extends StatelessWidget {
  const AppAssetIcon(
    this.asset, {
    this.size = AppIconography.action,
    this.color,
    this.semanticLabel,
    super.key,
  });

  final String asset;
  final double size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final iconColor = color ?? Colors.white;
    final channelAverage = (iconColor.r + iconColor.g + iconColor.b) / 3;
    final String effectiveAsset;
    if (AppIconography.isProfileStatColor(iconColor)) {
      effectiveAsset = AppIconography.profileAsset(asset);
    } else if (channelAverage < 0.3) {
      effectiveAsset = AppIconography.inkAsset(asset);
    } else if (AppIconography.isAccentBlue(iconColor)) {
      effectiveAsset = AppIconography.accentAsset(asset);
    } else if (channelAverage < 0.8) {
      effectiveAsset = AppIconography.mutedAsset(asset);
    } else {
      effectiveAsset = asset;
    }
    final image = Image.asset(
      effectiveAsset,
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
      gaplessPlayback: true,
      semanticLabel: semanticLabel,
      excludeFromSemantics: semanticLabel == null,
      errorBuilder: (_, _, _) {
        // Older icons may lack an accent export — fall back to muted.
        return Image.asset(
          AppIconography.mutedAsset(asset),
          width: size,
          height: size,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
          gaplessPlayback: true,
        );
      },
    );

    return iconColor.a < 1
        ? Opacity(opacity: iconColor.a, child: image)
        : image;
  }
}
