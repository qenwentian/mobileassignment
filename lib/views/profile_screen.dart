import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/item_model.dart';
import '../theme.dart';
import '../viewmodels/auth_viewmodel.dart';
import '../viewmodels/items_viewmodel.dart';
import '../viewmodels/nav_viewmodel.dart';
import 'widgets/admin_badge.dart';
import 'widgets/item_card.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthViewModel>().user;
    final items = context.watch<ItemsViewModel>();
    final posts = items.activePostsOf(user);
    final claims = items.claimHistoryOf(user);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(children: [
          const Expanded(
              child: Text('Profile',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700))),
          IconButton(
            icon: const Icon(Icons.settings, color: AppColors.accent),
            onPressed: () => showModalBottomSheet(
              context: context,
              builder: (_) => const SafeArea(
                child: ListTile(
                  leading: Icon(Icons.notifications_outlined),
                  title: Text('Notifications'),
                  subtitle:
                      Text('Settings will appear here in a later release.'),
                ),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(children: [
            Text(user?.name ?? '',
                style: const TextStyle(
                    color: AppColors.accent,
                    fontSize: 20,
                    fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text('ID: ${user?.studentId ?? ''}',
                style: const TextStyle(color: AppColors.muted)),
            if (user?.isAdmin ?? false) ...[
              const SizedBox(height: 8),
              const AdminBadge(),
            ],
          ]),
        ),
        const SizedBox(height: 12),
        _section(context, 'Active Posts (${posts.length})', posts,
            'You have no active posts.'),
        _section(context, 'Claim History', claims, 'No claims yet.'),
        const SizedBox(height: 40),
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            foregroundColor: AppColors.lost,
            side: const BorderSide(color: AppColors.lost),
          ),
          onPressed: () => _logout(context),
          child: const Text('[ LOG OUT ]'),
        ),
      ],
    );
  }

  Future<void> _logout(BuildContext context) async {
    final pending = context.read<ItemsViewModel>().pendingChanges;
    if (pending > 0) {
      final changes = '$pending change${pending == 1 ? '' : 's'}';
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Log out with unsynced changes?'),
          content: Text(
            '$changes on this phone have not reached the server yet. '
            'If you log out now they will not be sent, and may be lost. '
            'Connect to the internet and wait for syncing to finish to keep them.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Stay logged in'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Log out anyway',
                  style: TextStyle(color: AppColors.lost)),
            ),
          ],
        ),
      );
      if (ok != true || !context.mounted) return;
    }
    context.read<NavViewModel>().reset();
    context.read<AuthViewModel>().logout(); // root swaps to Login
  }

  Widget _section(
      BuildContext context, String title, List<ItemModel> list, String empty) {
    // Material (not a coloured Container) so the ExpansionTile's ListTile
    // can paint its ink on it.
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: AppColors.border),
        ),
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            title: Text(title),
            childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
            children: list.isEmpty
                ? [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(empty,
                          style: const TextStyle(color: AppColors.muted)),
                    )
                  ]
                : [
                    for (final i in list)
                      ItemCard(
                        item: i,
                        onTap: () => Navigator.pushNamed(context, '/details',
                            arguments: i.id),
                      )
                  ],
          ),
        ),
      ),
    );
  }
}
