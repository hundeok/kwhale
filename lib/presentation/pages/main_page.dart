// lib/presentation/pages/main_page.dart

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/kw_providers.dart';
import '../../core/utils/logger.dart';
import '../../shared/theme/app_theme.dart';

// 탭별 실제 화면들
import 'overview_page.dart';
import 'map_page.dart';
import 'insights_page.dart';
import 'search_page.dart';

class MainPage extends ConsumerStatefulWidget {
  const MainPage({super.key});

  @override
  ConsumerState<MainPage> createState() => _MainPageState();
}

class _MainPageState extends ConsumerState<MainPage> {
  final _pageController = PageController();
  int _tabIndex = 0;

  void _onNavTap(int i) {
    if (_tabIndex == i) return;
    setState(() => _tabIndex = i);
    _pageController.animateToPage(
      i,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  void _goSearch() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const SearchPage(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final bootAsync = ref.watch(kwBootstrapProvider);
    final isBootLoading = bootAsync.isLoading;
    final bootErr = bootAsync is AsyncError ? bootAsync.error : null;

    if (bootAsync.hasError) {
      log.e(
        '[Bootstrap] error caught in MainPage',
        bootAsync.error,
        bootAsync.stackTrace,
      );
    }

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: Stack(
        children: [
          Column(
            children: [
              _TopHeaderBar(
                tabIndex: _tabIndex,
                isBusy: isBootLoading,
                error: bootErr?.toString(),
                onSearchTap: _goSearch,
              ),
              Expanded(
                child: PageView(
                  physics: const NeverScrollableScrollPhysics(),
                  controller: _pageController,
                  children: const [
                    OverviewPage(),   // 0
                    MapPage(),        // 1
                    InsightsPage(),   // 2
                  ],
                ),
              ),
            ],
          ),
          if (isBootLoading)
            Positioned.fill(
              child: IgnorePointer(
                ignoring: false,
                child: Container(
                  color: Colors.black.withOpacity(0.4),
                  alignment: Alignment.center,
                  child: const _BusyBootstrapOverlay(),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: _BottomNavBar(
        index: _tabIndex,
        onTap: _onNavTap,
      ),
    );
  }
}

class _TopHeaderBar extends StatelessWidget {
  const _TopHeaderBar({
    required this.tabIndex,
    required this.isBusy,
    required this.error,
    required this.onSearchTap,
  });

  final int tabIndex;
  final bool isBusy;
  final String? error;
  final VoidCallback onSearchTap;

  String _title() {
    switch (tabIndex) {
      case 0:
        return 'Home';
      case 1:
        return 'Map';
      case 2:
        return 'Insights';
      default:
        return 'K-Whale';
    }
  }

  IconData _icon() {
    switch (tabIndex) {
      case 0:
        return Icons.home_outlined;
      case 1:
        return Icons.map_outlined;
      case 2:
        return Icons.show_chart_outlined;
      default:
        return Icons.data_exploration_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);

    return Container(
      decoration: const BoxDecoration(
        color: AppTheme.navy900,
        borderRadius: BorderRadius.vertical(
          bottom: Radius.circular(20),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: SafeArea(
        bottom: false,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppTheme.navy800,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppTheme.navy700,
                  width: 1,
                ),
              ),
              child: Icon(
                _icon(),
                color: AppTheme.cyan400,
                size: 18,
              ),
            ),
            const SizedBox(width: 12),
            Text(
              _title(),
              style: t.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: AppTheme.textOnDark,
                height: 1.1,
              ),
            ),
            const Spacer(),
            if (isBusy)
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppTheme.cyan400,
                ),
              )
            else if (error != null)
              const Padding(
                padding: EdgeInsets.only(right: 4),
                child: Icon(
                  Icons.warning_amber_rounded,
                  size: 20,
                  color: AppTheme.red,
                ),
              ),
            GestureDetector(
              onTap: onSearchTap,
              behavior: HitTestBehavior.opaque,
              child: Container(
                margin: const EdgeInsets.only(left: 8),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.navy800,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppTheme.navy700,
                    width: 1,
                  ),
                ),
                child: const Icon(
                  Icons.search,
                  size: 18,
                  color: AppTheme.textOnDark,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BottomNavBar extends StatelessWidget {
  const _BottomNavBar({
    required this.index,
    required this.onTap,
  });

  final int index;
  final void Function(int) onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppTheme.navy900,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(20),
        ),
        border: Border(
          top: BorderSide(
            color: AppTheme.navy700,
            width: 1,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black54,
            blurRadius: 20,
            spreadRadius: -10,
            offset: Offset(0, -12),
          ),
        ],
      ),
      padding: const EdgeInsets.only(
        bottom: 12,
        top: 8,
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            _BottomNavBtn(
              icon: Icons.home_outlined,
              label: 'Home',
              active: index == 0,
              onTap: () => onTap(0),
            ),
            _BottomNavBtn(
              icon: Icons.map_outlined,
              label: 'Map',
              active: index == 1,
              onTap: () => onTap(1),
            ),
            _BottomNavBtn(
              icon: Icons.show_chart_outlined,
              label: 'Insights',
              active: index == 2,
              onTap: () => onTap(2),
            ),
          ],
        ),
      ),
    );
  }
}

class _BottomNavBtn extends StatelessWidget {
  const _BottomNavBtn({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = active ? AppTheme.cyan400 : AppTheme.textMuted;
    final bg = active ? AppTheme.navy800 : Colors.transparent;
    final borderColor = active ? AppTheme.navy700 : Colors.transparent;

    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 6),
          padding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 8,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: borderColor,
              width: 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: fg),
              const SizedBox(height: 4),
              Text(
                label,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: fg,
                      fontWeight:
                          active ? FontWeight.w600 : FontWeight.w500,
                      height: 1.1,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BusyBootstrapOverlay extends StatelessWidget {
  const _BusyBootstrapOverlay();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.navy800,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppTheme.navy700,
          width: 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Colors.black87,
            blurRadius: 30,
            spreadRadius: -10,
            offset: Offset(0, 24),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(
            strokeWidth: 2,
            color: AppTheme.cyan400,
          ),
          const SizedBox(height: 16),
          Text(
            'Preparing local dataset…',
            style: t.textTheme.bodyMedium?.copyWith(
              color: AppTheme.textOnDark,
              fontWeight: FontWeight.w600,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Ingesting seed / warming indexes',
            style: t.textTheme.bodySmall?.copyWith(
              color: AppTheme.textMuted,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}