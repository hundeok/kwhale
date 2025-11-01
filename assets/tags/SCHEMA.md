version: 1
pack_id: base_ko_v1
locale: ko
category_order: [situation, thesis, horizon, action, psychology, custom]
tags:
  <category>:
    - id: "<category>:<group>:<slug>"
      text: "칩에 보이는 문구"
      weight: 1..100           # 기본 정렬 가중치(높을수록 위)
      quickpick: true|false     # Top 추천 우선 후보(선택)
      aliases: ["동의어1","동의어2"] # 검색/추천 보조(선택)
      notes: "편집자용 주석"       # 주석/가이드(선택)
      deprecated: false         # 교체/숨김 관리(선택)
      replaces: "<id>"          # 교체 관계(선택)
      requires: ["<id>"]        # 함께 선택 권장(선택)
      conflicts: ["<id>"]       # 함께 선택 비권장(선택)
