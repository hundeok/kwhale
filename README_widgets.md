좋아, 뜨거울 때 메모해두는 거 아주 좋다 😎
지금 엔티티 딱 잠궜으니까, 이 위에 올릴 위젯들 풀린 목록 한번에 뽑아줄게. “당장 다 만들자”가 아니라 “이 앱이면 결국 필요해질 것들” 리스트야. 이름은 대충 Flutter스럽게 지어놨어.
1. 대시보드 / 인사이트 계열
KWStatCard (숫자+라벨+증감)
KWStatGrid (4칸짜리 KPI 묶음)
KWAssetCompositionChart (파이/도넛, 지금 kw_pie_chart.dart 고도화 버전)
KWHighestHolderTile (이름/직함/기관/금액 한 줄)
KWRealEstateAggList (시/구/동 집계 리스트)
2. 사람(Person) / 신고(Filing) 뷰
KWPersonHeader (이름, 직함, 소속, 최근 신고일)
KWPersonAssetSummaryBar (부동산/증권/기타 금액 바)
KWFilingTimeline (신고서 연도순 타임라인)
KWFilingChip (연도별/회차별 필터 칩)
KWTopHoldingsPreview (person.topHoldingsPreview 보여주는 가벼운 카드)
3. 자산(Asset) / 홀딩(Holding) 뷰
KWAssetTile (주소/종목명/평가액/소유자)
KWAssetDetailSection (address + geo + valuation 한 번에)
KWHoldingList (삼성전자 1000주 같은 리스트)
KWOwnerBadge (self / spouse / child 등 색상 배지)
KWAssetTypeBadge (building / land / stock 아이콘+라벨)
KWGeoInfoRow (sido/gu/dong + 좌표 아이콘)
4. 검색 / 리스트 / 결과
KWSearchBar (prefix icon + clear + 필터 버튼)
KWSearchResultTile.person
KWSearchResultTile.asset
KWEmptyState (“데이터 없음 / 필터 바꿔보세요”)
KWErrorState (로딩 실패 + retry callback)
KWSkeletonList (인제스트 중일 때)
5. 지도(Map) / 위치
KWMapMarker (지금 있는 거 확장: asset type별 컬러)
KWMapClusterBadge (n개 모여있을 때)
KWMapBottomSheet (지도에서 마커 탭하면 뜨는 하단 시트)
KWMapLegend (현재 있는 것 좀 더 표준화: building/land/digital 등 토글)
6. 공통 필터 / 정렬
KWFilterChipsBar (type/owner/valuation range)
KWDateRangeBar (registeredDate 필터)
KWSortBar (valuation desc / asc / 최근신고)
KWQuickScopeBar (“전체/부동산/증권/디지털자산” 4분할 토글)
7. 메타 / 상태 / 인제스트
KWBootstrapProgress (ingest % + 읽은 rows / 전체)
KWDatasetInfoBanner (SeedMeta.version, counts 보여주는 상단 배너)
KWCachedBadge (“오프라인 캐시” 작은 토글)
KWUpdatedAtLabel (updatedAt: 2025-10-29 12:00)
8. 심볼/거래소 쪽 (지금 라인과 맞물리는 것)
✅ VenueBadge (이미 있음, 지금 버전으로 굳힘)
SymbolRoutePreview (심볼 넣으면 TV/Yahoo 둘 다 보여주는 디버그 위젯)
AssetVenueRow (증권형 자산일 때만 venue + symbol 같이)
9. 바텀시트 / 모달 패턴
KWAssetDetailSheet
KWPersonQuickSheet
KWFilterSheet (모바일 전용 필터 전개)
10. 기타 UX
KWLabelValue (라벨+값 세로)
KWPill (작은 상태표시)
KWSectionHeader (제목 + “전체보기”)
KWDividerInset (리스트 안쪽 구분선)
지금 구조에서 먼저 만들면 좋은 순서만 찍어줄게:
KWStatCard, KWStatGrid → 인사이트/홈에 바로 박힘
KWPersonHeader → person detail 진입 시 항상 위에 필요
KWAssetTile + KWOwnerBadge → 리스트/검색 둘 다 재활용
KWBootstrapProgress + KWDatasetInfoBanner → ingest 확인용
KWSearchResultTile.* → 검색 페이지 기본 틀
이 5개만 만들어두면 나머지는 “이거 그거 버전으로 하나 더” 패턴이라 속도 잘 나올 거야.
가자 다음 넘버 🔧🏃‍♂️



맞아 생각보다 살짝 많은데, 딱 9개로 쫙 줄이면 이렇게 갈 수 있어 👇
PersonListPage
사람만 보는 목록/검색 페이지 (이름·기관·직함 필터)
PersonDetailPage
사람 프로필 + 자산 요약 + 신고 타임라인 풀페이지
AssetListPage
자산/증권/부동산 전체 보기 리스트 (필터+정렬)
FilingArchivePage
연도별 신고서 모아보기
KWPersonQuickSheet
사람 미니 시트 (지도/검색에서 탭했을 때)
KWAssetDetailSheet
자산 미니 시트 (리스트/지도 공통)
KWFilingDetailSheet
신고서 상세 시트 (타임라인에서 열기)
KWFilterSheet
모바일 공통 필터 시트 (타입/연도/소유자/지역)
DatasetInfoPage (or 섹션)
현재 시드 버전, 인제스트 상태 보는 개발/관리용
이 9개면 “대시보드→목록→상세→모달” 왕복 루프가 전부 생겨.
우선순위라면 2 → 5 → 6 → 8 → 1 순으로 가면 제일 체감 좋아 👍