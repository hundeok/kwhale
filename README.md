🎯 단계별 설계 로드맵 (이번 라운드 목표)
1️⃣ AppConfig (환경 + 정책 중심)
역할: 프로젝트 전역 환경·정책·상수 관리
구성 블록:
Environment: API 엔드포인트, 버전, 빌드 채널(dev/staging/prod)
Cache 정책: Hive box 이름, TTL, preload limit
Feature flags: 지도/뉴스/필터 기능 활성화 여부
UI 정책: 디바운스, 페이지 사이즈, 섹션별 limit
Logging & Debug: 로그 레벨, network/snapshot/debug toggle
init 흐름:
main.dart → AppConfig.init() → .env or defaults → printConfigSummary()
output: global static getters (AppConfig.cacheTtl("person"), AppConfig.enableMap 등)
2️⃣ Core Bootstrap (데이터 초기화 플로우)
책임: 앱 첫 실행 시 데이터 버전 비교 → 최초 1회 seed ingest
키 프로세스:
Hive open
local.getDataVersion() ↔ asset.meta.version 비교
불일치 or empty → ingest → version 기록
이후는 Hive 캐시만 사용
결과: “매번 수동 ingest 단계” 완전 제거
Optional: warm-up (top persons, top holdings preload)
3️⃣ Local DataSource (Hive 기반 캐시)
책임: 로컬 데이터 저장/조회
Box 구조:
kw_person
kw_asset
kw_holding
kw_meta (버전, seed meta)
kw_index (인덱스: person_by_asset 등)
기본 규칙:
Key: id or idx_*:param
Value: Map<String, dynamic> (Codec 변환)
인덱싱:
hold_by_asset:<assetId>
asset_by_person:<personId>
filing_by_person:<personId>
Utility: hasAnyData(), warmupSmallIndexes(), countPersons(), etc.
4️⃣ Repository Layer (캐시 + TTL)
책임: Local ↔ Remote ↔ UI 데이터 중계 + 캐시 TTL 관리
구성:
In-memory cache (_CacheEntry with timestamp)
Hive 캐시 fallback
TTL per domain: person 24h, holdings 1h, search 15m
Interface:
Future<KWDashboardVM> getDashboard()
Future<SearchResult> search(String q)
Future<PersonDetail> getPerson(String id)
Future<List<Holding>> getHoldings(String personId)
5️⃣ Codec & Model 규약
책임: JSON → Domain 모델 직렬화/정규화
공통 규칙:
금액 단위: KRW
퍼센트: 0–100 스케일
날짜: UTC ISO8601
수량: double(소수점 이하 2자리)
Model:
Person: id, name, roles[], totalValueKRW
Asset: id, type, name, sector, region
Holding: personId, assetId, valueKRW, pct
News/StatsSnapshot: optional extensions
6️⃣ Repository Cache 정책
데이터 타입	TTL	캐시 계층	메모리 키	Hive Box
Dashboard	5분	Memory→Hive	"dashboard"	kw_meta
Search	15분	Memory→Hive	query hash	kw_search
Person	24시간	Memory→Hive	personId	kw_person
Holdings	60분	Memory→Hive	personId	kw_holding
7️⃣ UI Bootstrap Gate
부트스트랩 동안:
로고 + “데이터 준비 중...” 로딩
이후:
자동으로 main 탭 진입 (Splash 없이 자연 전환)
상태 처리: Riverpod FutureProvider<void> (kwBootstrapProvider)
8️⃣ 확장 로드맵 (나중 단계)
News / Filings 연결
Map tile clustering
Graph / 관계망 (지분 연결 시각화)
Background sync (seed auto-refresh)




1) 코어 도메인 (필수)
공통 규약
통화: KRW 고정(정수 원 단위; 표시 시만 포맷)
퍼센트: 0–100 스케일 (소수 2자리)
날짜: UTC ISO8601 (e.g., 2025-10-29T00:00:00Z)
ID: kw_도메인_해시(짧게), 외부키는 원본 ID + 네임스페이스 보존
Person
id (pk) — kw_person_xxx
name (표기명), aliases[] (검색용)
roles[] (예: 국회의원/고위공직자/재벌가)
org (소속/지역구/직책)
netWorthKRW (추정; null 가능)
updatedAt
파생: topHoldingsPreview[] (상위 N개 assetId + pct/value 요약)
Asset
id (pk) — kw_asset_xxx
type (stockKR/usKR/realEstate/etf/crypto 등)
symbol (주식·코인 등 식별자), name, sector, region
meta (상장시장/지번/종목코드 등 세부)
updatedAt
Holding
id (pk) — kw_holding_xxx
personId fk, assetId fk
valueKRW, pct (해당 포트 내 비중, 불명확 시 null)
source (공시/보도/크롤링)
asOfDate
정규화 규칙: value만 신뢰 가능 시 pct null 허용
2) 확장 도메인 (2차)
Filing (공시/신고)
id, personId, title, filingType (지분변동/재산공개 등), url, publishedAt
extractedHoldings[] (optional: Filing에서 파싱된 간이 보유 목록)
NewsItem
id, personIds[], assetIds[], headline, summary, url, publishedAt, source
우선순위 점수(score)와 감성(sentiment) 필드는 나중에
Relation (그래프)
id, fromId, toId, type (person→org, person→person 등), weight
시각화 및 추천 검색용
3) 메타 & 인덱스
Meta
seedVersion (자산 번들 버전), datasetHash, bootstrapAt
counts: persons/assets/holdings 카운트
SearchIndex (경량 키-토큰)
q → personIds[]/assetIds[]
토큰화/노멀라이즈 룰: 한글 초성, 영문 lower/trim, 기호 제거
4) 인덱싱 전략 (Hive 키 설계)
Box
kw_person, kw_asset, kw_holding, kw_filing, kw_news, kw_meta, kw_index
Keys
단건: person:<id>, asset:<id>, holding:<id>
역인덱스:
asset_by_person:<personId> → assetId[]
holding_by_person:<personId> → holdingId[]
holding_by_asset:<assetId> → holdingId[]
검색: search:<normedQuery> → personId[]|assetId[]
Warm-up
person_topN, asset_topN 미리 채움(대시보드 속도)
5) ID/정규화 규약 (실패 방지용)
Person 키 생성: name + org + birthYear(optional) 를 해시 → 충돌 방지
Asset 키 생성: type + listingVenue + symbol(or addr) 해시
Money 스케일: 항상 KRW 정수 (예: 25,400 KRW → 25400)
퍼센트: float(두 자리), 내부 계산은 double, 저장은 number
6) TTL/캐시 규칙 (후속 Repo에서 사용)
Person: 24h, Holding: 60m, Filing/News: 30m, SearchIndex: 15m, Dashboard: 5m
캐시 계층: Memory→Hive→(Optional Remote)
Bust 조건: seedVersion 변경 시 전부 무효화
7) 데이터 품질 & 검증 체크리스트
Required: id, fk 존재 확인, 타입 스케일 valid
금액 < 0 금지, pct ∈ [0,100]
날짜 파싱 실패 시 null로 두지 말고 에러 로깅 + 드랍 (품질 보장)
중복 보유(Holding) 머지 룰: 동일 (personId, assetId, asOfDate)는 최신 소스/큰 value 승
8) 대시보드/상세를 위한 뷰모델 설계(계약만)
KWDashboardVM
topPersons[] (name, totalValueKRW, preview 3 holdings)
trendingAssets[]
latestFilings[]
latestNews[]
PersonDetailVM
person, holdings(sorted), relatedNews[], filings[], similarPersons[]
9) 시드(Seed) → 인제스트 파이프라인(정책만)
asset.meta.version 비교 → 불일치 시
assets.json → Asset Box
persons.json → Person Box
holdings.jsonl → Holding Box (스트리밍 인덱싱)
역인덱스 생성 → SearchIndex 빌드 → seedVersion 기록
실패 시 롤백: Box 단위 트랜잭션처럼 “스테이징 키” 사용 후 스왑