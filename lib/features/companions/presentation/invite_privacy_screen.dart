import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:tourism_mobile/core/design/app_colors.dart';
import 'package:tourism_mobile/core/design/app_iconography.dart';
import 'package:tourism_mobile/core/design/app_typography.dart';
import 'package:tourism_mobile/core/design/components/app_list_skeleton.dart';
import 'package:tourism_mobile/core/design/components/app_notice.dart';
import 'package:tourism_mobile/features/companions/application/companions_providers.dart';
import 'package:tourism_mobile/features/companions/data/invite_privacy_repository.dart';
import 'package:tourism_mobile/features/companions/presentation/companion_sheets.dart';
import 'package:tourism_mobile/features/companions/presentation/user_avatar.dart';
import 'package:tourism_mobile/features/settings/presentation/settings_widgets.dart';

/// «Приглашения и блокировки» in the profile settings (FRONTEND-63, spec 11b
/// D15): who may invite me to a group or to co-author a route, and the
/// people I blocked.
class InvitePrivacyScreen extends ConsumerStatefulWidget {
  const InvitePrivacyScreen({super.key});

  static const routePath = 'invites';

  @override
  ConsumerState<InvitePrivacyScreen> createState() =>
      _InvitePrivacyScreenState();
}

class _InvitePrivacyScreenState extends ConsumerState<InvitePrivacyScreen> {
  InvitePolicy? _pending;
  final _unblocking = <String>{};

  Future<void> _setPolicy(InvitePolicy policy) async {
    if (_pending != null) return;
    setState(() => _pending = policy);
    try {
      await ref.read(invitePrivacyRepositoryProvider).setPolicy(policy);
      ref.invalidate(invitePolicyProvider);
      await ref.read(invitePolicyProvider.future);
    } on Object catch (error) {
      if (mounted) {
        showAppNotice(
          context,
          companionErrorText(error),
          kind: AppNoticeKind.error,
        );
      }
    } finally {
      if (mounted) setState(() => _pending = null);
    }
  }

  Future<void> _unblock(BlockedPerson person) async {
    if (_unblocking.contains(person.userId)) return;
    setState(() => _unblocking.add(person.userId));
    try {
      await ref.read(invitePrivacyRepositoryProvider).unblock(person.userId);
      ref.invalidate(blockedPeopleProvider);
      if (mounted) {
        showAppNotice(context, '${person.displayName} разблокирован');
      }
    } on Object catch (error) {
      if (mounted) {
        showAppNotice(
          context,
          companionErrorText(error),
          kind: AppNoticeKind.error,
        );
      }
    } finally {
      if (mounted) setState(() => _unblocking.remove(person.userId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final loadedPolicy = ref.watch(invitePolicyProvider);
    final policy = _pending ?? loadedPolicy.valueOrNull;
    final blocked = ref.watch(blockedPeopleProvider);
    final heading = AppTypography.settingsSectionTitle.copyWith(
      fontWeight: FontWeight.w600,
    );
    return SettingsScaffold(
      title: 'Приглашения:',
      titleStyle: heading,
      children: [
        const _PrivacyHint(
          'Кто может звать вас в совместное прохождение маршрутов и в соавторство',
        ),
        loadedPolicy.when(
          skipLoadingOnRefresh: true,
          loading: () => const AppListSkeleton(rows: 2, rowHeight: 58),
          error: (error, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                companionErrorText(error),
                style: AppTypography.settingsRowSubtitle,
              ),
              TextButton(
                onPressed: () => ref.invalidate(invitePolicyProvider),
                child: const Text('Повторить'),
              ),
            ],
          ),
          data: (_) => Column(
            children: [
              for (final (value, title, subtitle) in const [
                (
                  InvitePolicy.mutual,
                  'Взаимные подписки',
                  'Те, на кого вы подписаны и кто подписан на вас',
                ),
                (
                  InvitePolicy.nobody,
                  'Никто',
                  'Приглашения не придут, войти можно по коду',
                ),
              ]) ...[
                Semantics(
                  checked: policy == value,
                  inMutuallyExclusiveGroup: true,
                  child: SettingsNavTile(
                    key: ValueKey('invite-policy-${value.name}'),
                    title: title,
                    titleWeight: FontWeight.w500,
                    rowHeight: 60,
                    subtitle: subtitle,
                    trailing: Icon(
                      policy == value
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                      size: 26,
                      color: policy == value
                          ? SettingsColors.accentIcon
                          : AppColors.secondaryInk,
                    ),
                    onTap: policy == value || _pending != null
                        ? null
                        : () => unawaited(_setPolicy(value)),
                  ),
                ),
                if (value == InvitePolicy.mutual) const SizedBox(height: 4),
              ],
            ],
          ),
        ),
        const SizedBox(height: 4),
        Text('Черный список:', style: heading),
        const _PrivacyHint(
          'Люди в этом списке не могут позвать вас в группу или в соавторство. '
          'Человек не узнает о блокировке.',
        ),
        blocked.when(
          skipLoadingOnRefresh: true,
          loading: () => const AppListSkeleton(
            rows: 2,
            rowHeight: 56,
            roundLeading: true,
            padding: EdgeInsets.zero,
          ),
          error: (error, _) => Text(
            companionErrorText(error),
            style: AppTypography.settingsRowSubtitle,
          ),
          data: (people) => people.isEmpty
              ? const Text(
                  'Никого нет',
                  style: AppTypography.settingsRowSubtitle,
                )
              : Column(
                  children: [
                    for (final person in people)
                      _BlockedRow(
                        key: ValueKey('blocked-${person.userId}'),
                        person: person,
                        onUnblock: _unblocking.contains(person.userId)
                            ? null
                            : () => unawaited(_unblock(person)),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _PrivacyHint extends StatelessWidget {
  const _PrivacyHint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const AppAssetIcon(
        AppIconography.settingsChangeName,
        size: 32,
        color: SettingsColors.accentIcon,
      ),
      const SizedBox(width: 12),
      Expanded(child: Text(text, style: AppTypography.settingsRowSubtitle)),
    ],
  );
}

class _BlockedRow extends StatelessWidget {
  const _BlockedRow({super.key, required this.person, required this.onUnblock});

  final BlockedPerson person;
  final VoidCallback? onUnblock;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        UserAvatar(
          userId: person.userId,
          avatarUrl: person.avatarUrl,
          beanKind: person.beanKind,
          beanHat: person.beanHat,
          size: 48,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                person.displayName,
                style: AppTypography.settingsRowTitle.copyWith(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (person.rankTitle case final rank? when rank.isNotEmpty)
                Text(rank, style: AppTypography.settingsRowSubtitle),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Разблокировать ${person.displayName}',
          onPressed: onUnblock,
          icon: const Icon(Icons.close, color: AppColors.primaryInk),
        ),
      ],
    ),
  );
}
