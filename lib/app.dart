import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/navigation/app_router.dart';
import 'shared/theme/app_theme.dart'; // ✅ 추가

/// KWhaleApp
///
/// - MaterialApp 테마/라우트 테이블을 정의.
/// - initialRoute: '/' → KWBootstrapPage()
///
/// 라우팅:
/// '/'     → KWBootstrapPage
/// '/home' → KWHomeRoutePage
///
/// 플로우:
/// 1) 부트스트랩 페이지가 ref.read(appLifecycleManagerProvider).initialize()
///    + ref.read(kwBootstrapProvider.future) 실행
/// 2) ingest/인덱스 빌드 끝나면 '/home'으로 pushReplacement
class KWhaleApp extends ConsumerWidget {
  const KWhaleApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: 'K-Whale',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(), // ✅ 변경
      initialRoute: '/',
      routes: {
        '/': (_) => const KWBootstrapPage(),
        '/home': (_) => const KWHomeRoutePage(),
      },
    );
  }
}