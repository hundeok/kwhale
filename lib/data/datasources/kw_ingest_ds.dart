// lib/data/datasources/kw_ingest_ds.dart
//
// KWIngestDS (2025-10 얼티메이텀 버전)
// - 번들(assets/kwhale_data.json 등)에서 K-Whale 시드 데이터 읽어와서
//   KWLocalDS(Hive 박스)에 일괄 인제스트하는 책임.
// - 이번판 변경점:
//   1) 원본 JSON이 seedVersion/datasetHash 대신 dataVersion/exportDate만 줄 때도
//      needsIngest()가 정상 동작하도록 보완
//   2) allAssets 뿐 아니라 yearlyData.{year}[].assets 도 전부 펼쳐서 인제스트
//      → 원본이 신고서 단위로 묶어놓은 자산도 빠짐없이 들어옴
//   3) json 키 이름이 살짝 바뀌어도 여기서만 방어 (_extractRowsFromRoot)
//
//   나머지 동작/주석은 최대한 그대로 유지

import 'dart:async';

import '../../shared/codec/kw_json_codec.dart';
import '../../domain/entities/meta.dart';
import 'kw_local_ds.dart';
import '../../core/utils/logger.dart';

/// 인제스트 결과 요약 리포트
class IngestReport {
  final int persons;
  final int filings;
  final int assets;
  final int holdings;
  final int geos;
  final Duration elapsed;

  IngestReport({
    required this.persons,
    required this.filings,
    required this.assets,
    required this.holdings,
    required this.geos,
    required this.elapsed,
  });

  @override
  String toString() =>
      'IngestReport(persons:$persons, filings:$filings, assets:$assets, '
      'holdings:$holdings, geos:$geos, elapsed:${elapsed.inSeconds}s)';
}

/// 진행률 콜백 타입
typedef IngestProgress = void Function({
  required int processed,
  required int total,
});

class KWIngestDS {
  final KWLocalDS local;
  KWIngestDS(this.local);

  // ─────────────────────────────────────────────────────────
  // 최신 여부 판단
  // ─────────────────────────────────────────────────────────

  /// 현재 로컬 상태와 번들(metadata.*)을 비교해서 재인제스트 필요 여부 리턴
  ///
  /// 이번 JSON은 보통 이렇게 온다고 했잖아:
  /// {
  ///   "exportDate": "...",
  ///   "totalPersons": 6995,
  ///   "dataVersion": "1.0.3",
  ///   "source": "..."
  /// }
  /// 그래서 seedVersion/datasetHash 없으면 dataVersion+exportDate 조합으로 비교한다.
  Future<bool> needsIngest() async {
    // 1) 로컬 메타
    final currentMeta = await local.getSeedMeta();

    // 2) 번들 메타
    final root = await loadKWhaleRootFromAssets();
    final bundleMetaRaw =
        (root['metadata'] as Map?)?.cast<String, dynamic>() ??
            const <String, dynamic>{};

    // 원본이 줄 수 있는 키 최대한 다 읽어둠
    final bundleSeedVersion =
        (bundleMetaRaw['seedVersion'] ?? '').toString().trim();
    final bundleDatasetHash =
        (bundleMetaRaw['datasetHash'] ?? '').toString().trim();
    final bundleDataVersion =
        (bundleMetaRaw['dataVersion'] ?? '').toString().trim();
    final bundleExportDate =
        (bundleMetaRaw['exportDate'] ?? '').toString().trim();

    // 로컬에 아무것도 없으면 무조건 인제스트
    if (!local.hasAnyData()) {
      return true;
    }

    // 로컬 메타가 없으면 인제스트
    if (currentMeta == null) {
      return true;
    }

    // 2-1) 가장 강한 비교: seedVersion + datasetHash
    if (bundleSeedVersion.isNotEmpty || bundleDatasetHash.isNotEmpty) {
      if (currentMeta.version == bundleSeedVersion &&
          currentMeta.datasetHash == bundleDatasetHash) {
        return false;
      }
      return true;
    }

    // 2-2) seedVersion이 없을 때: dataVersion + exportDate 로 비교
    //     (둘 중 하나만 달라도 다시 까는 걸로)
    final localVer = currentMeta.version?.trim() ?? '';
    final localHash = currentMeta.datasetHash?.trim() ?? '';
    final localExtra = currentMeta.extra ?? const <String, dynamic>{};

    final localDataVersion =
        (localExtra['dataVersion'] ?? '').toString().trim();
    final localExportDate =
        (localExtra['exportDate'] ?? '').toString().trim();

    final sameDataVersion =
        bundleDataVersion.isNotEmpty &&
            bundleDataVersion == localDataVersion;
    final sameExportDate =
        bundleExportDate.isNotEmpty &&
            bundleExportDate == localExportDate;

    // dataVersion / exportDate 둘 다 같으면 최신이라고 본다
    if (sameDataVersion && sameExportDate) {
      return false;
    }

    // 그래도 못 맞추겠으면 그냥 다시 인제스트
    return true;
  }

  // ─────────────────────────────────────────────────────────
  // ingestFromAssets (메인 엔트리)
  // ─────────────────────────────────────────────────────────

  Future<IngestReport> ingestFromAssets({
    int batchSize = 8000,
    IngestProgress? onProgress,
    Duration maxFlushInterval = const Duration(seconds: 2),
  }) async {
    final int effBatchSize = batchSize < 200 ? 200 : batchSize;
    final sw = Stopwatch()..start();

    // 유니크 카운트
    final Set<String> uniqPersons = <String>{};
    final Set<String> uniqFilings = <String>{};
    final Set<String> uniqAssets = <String>{};
    final Set<String> uniqGeos = <String>{};

    int processed = 0;
    int totalHoldings = 0;

    DateTime lastProgressTs = DateTime.fromMillisecondsSinceEpoch(0);
    void emitProgressThrottled(int p, int t) {
      if (onProgress == null) return;
      final now = DateTime.now();
      if (now.difference(lastProgressTs) >=
          const Duration(milliseconds: 120)) {
        lastProgressTs = now;
        onProgress!(processed: p, total: t);
      }
    }

    DateTime lastFlushTs = DateTime.now();
    Future<void> maybeFlushTimed() async {
      if (DateTime.now().difference(lastFlushTs) >= maxFlushInterval) {
        await local.flushBuffers();
        lastFlushTs = DateTime.now();
      }
    }

    final snapshot = await _snapshotBeforeIngest();

    try {
      // 1) 원본 로드
      final root = await loadKWhaleRootFromAssets();

      // 2) 통계 먼저 저장(실패해도 계속)
      await _saveStatsSnapshotSafely(root);

      // 3) 메타 준비
      final metaRaw =
          (root['metadata'] as Map?)?.cast<String, dynamic>() ??
              const <String, dynamic>{};

      final seedVersion = (metaRaw['seedVersion'] ?? '').toString();
      final datasetHash = (metaRaw['datasetHash'] ?? '').toString();

      // 새 JSON 전용
      final dataVersion = (metaRaw['dataVersion'] ?? '').toString();
      final exportDate = (metaRaw['exportDate'] ?? '').toString();

      final countsRaw =
          (metaRaw['counts'] as Map?)?.cast<String, dynamic>() ??
              const <String, dynamic>{};

      // 4) 실제 rows 뽑기 (allAssets + yearlyData.*.assets 전부 병합)
      final List<Map<String, dynamic>> rows = _extractRowsFromRoot(root);
      final total = rows.length;

      log.i(
        '[KWIngestDS] ingestFromAssets start '
        '(totalRows=$total, batch=$effBatchSize, v=${seedVersion.isNotEmpty ? seedVersion : dataVersion})',
      );

      // 5) 인제스트 루프
      for (var i = 0; i < total; i++) {
        final m = rows[i];

        // 코덱으로 1줄 파싱 (person, filing, asset, holdings, geo)
        final parsed = parseAssetRow(m, indexHint: i);

        // 버퍼에 쌓기
        local.bufferParsedRow(parsed);
        processed++;

        // 유니크 카운팅
        uniqPersons.add(parsed.person.id);
        uniqFilings.add(parsed.filing.id);
        uniqAssets.add(parsed.asset.id);
        totalHoldings += parsed.holdings.length;
        if (parsed.geo != null) {
          uniqGeos.add(parsed.geo!.id);
        }

        // 배치 flush
        if (processed % effBatchSize == 0) {
          await local.flushBuffers();
          lastFlushTs = DateTime.now();
          emitProgressThrottled(processed, total);
          await Future<void>.delayed(const Duration(milliseconds: 1));
        } else {
          await maybeFlushTimed();
        }

        if (processed % 1000 == 0) {
          emitProgressThrottled(processed, total);
        }
      }

      // 6) 마지막 flush
      await local.flushBuffers();
      emitProgressThrottled(processed, total);

      // 7) SeedMeta 저장
      final nowUtc = DateTime.now().toUtc();
      final meta = SeedMeta(
        // seedVersion이 없으면 dataVersion을 version으로 써버리자
        version: seedVersion.isNotEmpty ? seedVersion : dataVersion,
        datasetHash: datasetHash,
        bootstrapAt: nowUtc,
        counts: {
          'persons':
              (countsRaw['persons'] as num?)?.toInt() ?? uniqPersons.length,
          'filings':
              (countsRaw['filings'] as num?)?.toInt() ?? uniqFilings.length,
          'assets':
              (countsRaw['assets'] as num?)?.toInt() ?? uniqAssets.length,
          'holdings':
              (countsRaw['holdings'] as num?)?.toInt() ?? totalHoldings,
          'geos': (countsRaw['geos'] as num?)?.toInt() ?? uniqGeos.length,
        },
        // 새 JSON 필드들 그대로 남겨두자 → 다음 needsIngest에서 비교용
        extra: {
          'dataVersion': dataVersion,
          'exportDate': exportDate,
          'source': metaRaw['source']?.toString(),
        },
      );
      await local.putSeedMeta(meta);

      final report = IngestReport(
        persons: uniqPersons.length,
        filings: uniqFilings.length,
        assets: uniqAssets.length,
        holdings: totalHoldings,
        geos: uniqGeos.length,
        elapsed: sw.elapsed,
      );

      log.i('[KWIngestDS] ✅ ingest done: $report');
      return report;
    } catch (e, st) {
      log.e('[KWIngestDS] ❌ ingest failed → rollback', e, st);
      await _rollbackToSnapshot(snapshot);
      throw Exception('Ingest failed: $e');
    } finally {
      sw.stop();
    }
  }

  // ─────────────────────────────────────────────────────────
  // 내부 롤백/스냅샷 헬퍼
  // ─────────────────────────────────────────────────────────

  Future<_RollbackSnapshot> _snapshotBeforeIngest() async {
    final seedMeta = await local.getSeedMeta();
    final hadData = local.hasAnyData();
    return _RollbackSnapshot(
      hadDataBefore: hadData,
      prevSeedMeta: seedMeta,
    );
  }

  Future<void> _rollbackToSnapshot(_RollbackSnapshot snap) async {
    await _rollbackClearAll();
    await _rollbackRestoreSeedMeta(snap);
  }

  Future<void> _rollbackClearAll() async {
    await local.clearAll();
  }

  Future<void> _rollbackRestoreSeedMeta(_RollbackSnapshot snap) async {
    if (snap.hadDataBefore && snap.prevSeedMeta != null) {
      await local.putSeedMeta(snap.prevSeedMeta!);
    }
  }

  // ─────────────────────────────────────────────────────────
  // 통계 저장
  // ─────────────────────────────────────────────────────────

  Future<void> _saveStatsSnapshotSafely(Map<String, dynamic> root) async {
    try {
      final statsRaw = root['statistics'];
      final metaRawForStats =
          (root['metadata'] as Map?)?.cast<String, dynamic>();
      if (statsRaw is Map<String, dynamic>) {
        final statsSnap = parseStatsSnapshot(
          statsRaw,
          metadata: metaRawForStats,
        );
        await local.putStatsSnapshot(statsSnap);
      } else if (statsRaw is Map) {
        final statsSnap = parseStatsSnapshot(
          statsRaw.cast<String, dynamic>(),
          metadata: metaRawForStats,
        );
        await local.putStatsSnapshot(statsSnap);
      } else {
        // 통계가 없으면 빈 통계라도 넣음
        final emptySnap = parseStatsSnapshot(
          const <String, dynamic>{},
          metadata: metaRawForStats,
        );
        await local.putStatsSnapshot(emptySnap);
      }
    } catch (e, st) {
      log.w('[KWIngestDS] stats snapshot parse failed → continue', e, st);
    }
  }

  // ─────────────────────────────────────────────────────────
  // 2025-10: json 구조 변동/연도별 자산 병합용
  // ─────────────────────────────────────────────────────────

  /// 원본 루트에서 실제 "자산 한 줄"로 볼 수 있는 것들을 전부 펼쳐서 리턴.
  /// - allAssets[]
  /// - assets[]
  /// - rows[]
  /// - data[]
  /// - yearlyData.{year}[].assets[]
  ///
  /// 이렇게 한 번에 뽑아두면 parseAssetRow → bufferParsedRow 파이프는 그대로 쓸 수 있음.
  List<Map<String, dynamic>> _extractRowsFromRoot(
    Map<String, dynamic> root,
  ) {
    final out = <Map<String, dynamic>>[];

    // 1) 기본 이름들
    List<dynamic>? _tryList(String key) {
      final v = root[key];
      return (v is List) ? v : null;
    }

    final primary =
        _tryList('allAssets') ??
            _tryList('assets') ??
            _tryList('rows') ??
            _tryList('data') ??
            const <dynamic>[];

    for (final item in primary) {
      if (item is Map) {
        out.add(item.cast<String, dynamic>());
      }
    }

    // 2) yearlyData.{year}[].assets 도 flatten
    final yd = root['yearlyData'];
    if (yd is Map) {
      for (final entry in yd.entries) {
        final yearVal = entry.value;
        if (yearVal is List) {
          for (final filingLike in yearVal) {
            if (filingLike is! Map) continue;
            final filingMap = filingLike.cast<String, dynamic>();

            // 신고서 레벨 공통 필드
            final filingPersonName =
                (filingMap['personName'] ?? '').toString();
            final filingPersonOrg =
                (filingMap['personOrg'] ?? '').toString();
            final filingPersonTitle =
                (filingMap['personTitle'] ?? '').toString();
            final filingDate =
                (filingMap['disclosureDate'] ?? filingMap['registeredDate'] ?? '')
                    .toString();

            final assets = filingMap['assets'];
            if (assets is List) {
              for (final a in assets) {
                if (a is! Map) continue;
                final am = Map<String, dynamic>.from(a);

                // 연도 블록에는 person 필드가 없을 수도 있으니까 위에서 채워준다
                am.putIfAbsent('personName', () => filingPersonName);
                am.putIfAbsent('personOrg', () => filingPersonOrg);
                am.putIfAbsent('personTitle', () => filingPersonTitle);
                am.putIfAbsent('registeredDate', () => filingDate);

                out.add(am);
              }
            }
          }
        }
      }
    }

    return out;
  }
}

/// 내부 롤백 스냅샷
class _RollbackSnapshot {
  final bool hadDataBefore;
  final SeedMeta? prevSeedMeta;
  _RollbackSnapshot({
    required this.hadDataBefore,
    required this.prevSeedMeta,
  });
}
