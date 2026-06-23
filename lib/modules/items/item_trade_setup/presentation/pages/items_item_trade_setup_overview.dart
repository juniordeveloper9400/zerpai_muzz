import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:zerpai_erp/core/routing/app_routes.dart';
import 'package:zerpai_erp/core/theme/app_theme.dart';
import 'package:zerpai_erp/shared/widgets/zerpai_layout.dart';

class ItemsItemTradeSetupOverviewPage extends StatelessWidget {
  const ItemsItemTradeSetupOverviewPage({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context) {
    return ZerpaiLayout(
      pageTitle: 'Item Trade Setup',
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.packageX,
                size: 40, color: AppTheme.textMuted),
            const SizedBox(height: 12),
            const Text(
              'Trade setup details are not available.',
              style:
                  TextStyle(fontSize: 14, color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: () => context.go(AppRoutes.itemTradeSetup),
              child: const Text('Back to list'),
            ),
          ],
        ),
      ),
    );
  }
}
