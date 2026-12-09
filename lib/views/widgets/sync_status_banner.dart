import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../theme.dart';
import '../../viewmodels/items_viewmodel.dart';

/// Strip under the app bar: "You're offline", then "Syncing N changes…",
/// hidden once everything is sent. Also shows a red message when the server
/// refuses a change that was made offline (for example a claim that lost to
/// someone else's).
class SyncStatusBanner extends StatefulWidget {
  const SyncStatusBanner({super.key});

  @override
  State<SyncStatusBanner> createState() => _SyncStatusBannerState();
}

class _SyncStatusBannerState extends State<SyncStatusBanner> {
  StreamSubscription<String>? _errors;

  @override
  void initState() {
    super.initState();
    _errors = context.read<ItemsViewModel>().syncErrors.listen((message) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.lost,
          duration: const Duration(seconds: 6),
          content: Text(
            message,
            style: const TextStyle(color: Colors.white),
          ),
        ),
      );
    });
  }

  @override
  void dispose() {
    _errors?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ItemsViewModel>();
    final pending = vm.pendingChanges;
    final changes = '$pending change${pending == 1 ? '' : 's'}';

    final String? text;
    final IconData icon;
    if (vm.isOffline) {
      icon = Icons.cloud_off_outlined;
      text = pending > 0
          ? "You're offline. $changes will sync when you reconnect."
          : "You're offline. You can still post and claim items.";
    } else if (pending > 0) {
      icon = Icons.sync;
      text = 'Syncing $changes…';
    } else {
      icon = Icons.cloud_done_outlined;
      text = null;
    }

    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      child: text == null
          ? const SizedBox(width: double.infinity)
          : Container(
              key: const Key('sync-status-banner'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: vm.isOffline ? AppColors.surfaceAlt : AppColors.surface,
              child: Row(
                children: [
                  Icon(icon, size: 16, color: AppColors.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      text,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// Small tag for items whose latest change has not reached the server yet.
class NotSyncedTag extends StatelessWidget {
  const NotSyncedTag({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.muted),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.cloud_upload_outlined, size: 12, color: AppColors.muted),
          SizedBox(width: 4),
          Text(
            'NOT SYNCED',
            style: TextStyle(
              color: AppColors.muted,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
