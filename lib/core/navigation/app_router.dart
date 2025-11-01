// lib/core/navigation/app_router.dart
//
// 변경 사항 요약:
// 1) _runBootstrap() 재진입 가드(_bootstrapping) 추가.
//    - iOS에서 initState→didChangeDependencies 타이밍 꼬이거나
//      rebuild 중 중복 호출되는 상황 방지.
//
// 2) Navigator.pushReplacementNamed('/home') 직전에
//    현재 route가 여전히 유효한지 / mounted 체크 한 번 더.
//
// 3) 에러 UI에서 Retry 누르면 같은 페이지 상태만 reset하고 다시 초기화,
//    외부 navigator 상태에 의존 안 함.
//
// 4) BootstrapPage 자체에서도 스낵, 로깅 훅 같은 걸 넣고 싶을 수 있으므로
//    향후 확장을 대비해 scaffoldKey만 준비(지금은 안 씀).
//
// 화면 로직은 기존과 동일하게 유지.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../di/kw_providers.dart';
import '../utils/app_life_cycle_manager.dart';
import '../../presentation/pages/main_page.dart';

/// 앱 최초 진입 ("/") 스크린: 로컬 DB/Warmup 등 부트스트랩 수행
class KWBootstrapPage extends ConsumerStatefulWidget {
  const KWBootstrapPage({super.key});

  @override
  ConsumerState<KWBootstrapPage> createState() => _KWBootstrapPageState();
}

class _KWBootstrapPageState extends ConsumerState<KWBootstrapPage> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  bool _loading = true;
  Object? _error;
  StackTrace? _st;

  // 중복 부트스트랩 방지
  bool _bootstrapping = false;

  @override
  void initState() {
    super.initState();
    _runBootstrap();
  }

  Future<void> _runBootstrap() async {
    if (_bootstrapping) return;
    _bootstrapping = true;

    setState(() {
      _loading = true;
      _error = null;
      _st = null;
    });

    try {
      // 1) 라이프사이클 초기화 (TTL cleanup loop 등)
      final lifecycleMgr = ref.read(appLifecycleManagerProvider);
      await lifecycleMgr.initialize();

      // 2) 로컬 시드/인덱스 준비
      await ref.read(kwBootstrapProvider.future);

      // 3) 홈으로 진입
      if (!mounted) return;
      // replaceNamed로 /home 이동. 만약 이미 다른 라우트로 나갔다면 skip.
      final navigator = Navigator.of(context);
      if (navigator.mounted) {
        navigator.pushReplacementNamed('/home');
      }
    } catch (e, st) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e;
        _st = st;
      });
    } finally {
      _bootstrapping = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _error == null) {
      return Scaffold(
        key: _scaffoldKey,
        body: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 12),
              Text('Preparing local data...'),
            ],
          ),
        ),
      );
    }

    if (_error != null) {
      return Scaffold(
        key: _scaffoldKey,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, size: 32, color: Colors.red),
                const SizedBox(height: 12),
                Text(
                  'Initialization failed:\n$_error',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Text(
                    '$_st',
                    style: const TextStyle(fontSize: 10, color: Colors.grey),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _runBootstrap,
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // fallback
    return Scaffold(
      key: _scaffoldKey,
      body: const Center(child: CircularProgressIndicator()),
    );
  }
}

/// 홈 라우트 ("/home")
class KWHomeRoutePage extends StatelessWidget {
  const KWHomeRoutePage({super.key});

  @override
  Widget build(BuildContext context) => const MainPage();
}