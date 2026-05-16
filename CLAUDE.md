# DetailedMapTacks_Auto — 개발 가이드

원본 [DetailedMapTacks](https://steamcommunity.com/sharedfiles/filedetails/?id=2428969051)을 fork 하여 **특수지구·불가사의 핀만** 자동 생성·정리하도록 개조한 Civ6 모드.

## 코드 아키텍처

```
DetailedMapTacks_Auto/ui/
├── mappinmanager_dmt.lua        ← 핵심: AutoSyncMapPins, EnsurePinAt, 핀 라이프사이클
├── mappinpopup_dmt.lua          ← 자동 핀 편집 시 팝업 차단 (수동 핀은 그대로 동작)
├── dmt_pin_classifier.lua       ← DMT_IsAutoPinIcon (manager·popup 공용)
├── dmt_yieldcalculator.{lua,xml}  원본 모드 — 인접 보너스 계산 (수정 금지)
├── dmt_modifiercalculator.lua     원본 모드 (수정 금지)
├── dmt_modifierrequirementchecker.lua  원본 모드 (수정 금지)
├── dmt_mappinsubjectmanager.lua   원본 모드 (수정 금지)
├── dmt_serialize.lua              원본 모드 (수정 금지)
└── mappinmanager.xml              YieldText/CanPlaceIcon 컨테이너 추가
```

`UpdateYields`/`UpdateCanPlace` 두 함수는 원본 모드의 yield 표시 기능을 살리기 위한 `MapPinFlag.Refresh` 오버라이드이므로 건드리지 말 것.

## 핵심 동작 원리

### 자동 핀 동기화 (`AutoSyncMapPins`)
1. 로컬 플레이어의 모든 도시 District 컬렉션 순회
2. `DISTRICT_CITY_CENTER` 제외, 그 외 District 마다:
   - `DISTRICT_WONDER` → `plot:GetWonderType()` 으로 실제 `BuildingType` 조회 후 `ICON_<BuildingType>` 사용
   - 그 외 → `ICON_<DistrictType>` 직접 사용
3. `expectedPins[plotIndex] = iconName` 맵 구성
4. 각 expected plot 에 대해 `EnsurePinAt` 호출 → 없으면 생성, 있으면 아이콘 비교 후 갱신
5. 같은 위치에 *수동 핀*(IsAutoPinIcon=false)이 있으면 제거 후 자동 핀으로 교체
6. expected 에 없으면서 *자동 핀 아이콘*인 핀만 삭제 (수동 핀 보존)

### 트리거
- `LocalPlayerTurnEnd` — 안전망. AI 턴 트리거 X (8AI 게임에서 9배 호출 방지).
- `CityProductionChanged` / `DistrictAddedToMap` / `BuildingAddedToMap` — 즉시 반응.

### 자동 핀 판별 (`dmt_pin_classifier.lua`)
- 아이콘 prefix `ICON_DISTRICT_*` → 자동 핀
- `DMT_WonderIconSet[icon]` 일치 → 자동 핀
- wonder 캐시는 lazy-init (`GameInfo.Buildings()` 1회 스캔)

### 팝업 차단 (`mappinpopup_dmt.lua`)
`ContextPtr:SetShowHideHandler` 안에서 `GetEditPinConfig()` 의 핀 아이콘이 자동 핀이면 즉시 `SetHide(true)`. 신규 핀 추가·수동 핀 편집은 베이스 흐름 그대로.

## Civ6 API 핵심 패턴 (시행착오 기록)

### 핀 생성 — `GetMapPin(x, y)` 는 lazy-create
- 베이스 게임 lua 코드 어디에도 `:AddMapPin()` 명시 호출이 없음에도 핀이 만들어진다.
- `PlayerConfigurations[pid]:GetMapPin(x, y)` 가 없으면 새로 만들어 반환하는 동작으로 추정.
- `EnsurePinAt` 는 우선 GetMapPin lazy-create 시도, 실패 시 `pcall` 로 `AddMapPin(x, y)` / `AddMapPin()` 두 가지 native 시그니처를 시도.

### 불가사의 위치 조회 — `plot:GetWonderType()` (★중요)
- ❌ `pCityBuildings:GetBuildingLocation(index)` — **베이스 API에 존재하지 않음**. 호출하지 말 것.
- ❌ `pCityBuildings:HasBuilding(index)` — 완성 전에는 false. 진행 중 불가사의를 놓침.
- ✅ 불가사의는 `City:GetDistricts():Members()` 에 `DistrictType == "DISTRICT_WONDER"` 로 포함됨.
- ✅ 해당 District 의 plot 에 `:GetWonderType()` 호출 → `BuildingType` index 반환 (-1 = 미지정).
- ✅ `GameInfo.Buildings[index]` 로 `BuildingType` 문자열 얻어 `"ICON_" .. BuildingType` 으로 아이콘 결정.
- 참조 코드: `<Civ6>/Base/Assets/UI/WorldView/CityBannerManager.lua:537-545`.

### 변경 사항 전파
- 핀 추가·삭제·갱신 후 `Network.BroadcastPlayerInfo()` 1회 호출 (배치 끝에서). 호출 누락 시 멀티플레이/UI 반영 안 됨.

## 베이스 게임 파일 위치 (참고용)
사용자 환경 기준:
- `SteamLibrary\steamapps\common\Sid Meier's Civilization VI\Base\Assets\UI\`
  - `MapPinManager.lua` — MapPinFlag 클래스, OnMapPinFlagLeftClick
  - `Popups\MapPinPopup.lua` — RequestMapPin, GetEditPinConfig, OnOk/OnDelete
  - `WorldView\CityBannerManager.lua` — DISTRICT_WONDER → GetWonderType 표준 패턴
  - `WorldInput.lua` — PlaceMapPin, PLACE_MAP_PIN 모드 핸들러
  - `Panels\ProductionPanel.lua` — BuildQueue 사용 패턴

## 모드 등록 (`.modinfo`)
- `<ReplaceUIScript>` 두 개: `mappinmanager` / `mappinpopup` (LoadOrder=12345, 원본 모드의 12000보다 높음)
- `<ImportFiles>` 로 다른 모드가 우리 코드를 include 할 수 있게 노출
- 옵션 텍스트 LOC (`LOC_DMT_OPTIONS_HOTKEY_*`) 는 `text/en_us/dmt_text.xml` 안에 함께 정의됨 (별도 options text 파일 없음)

## 주의사항
- 수동 핀 보존이 핵심 정책. 자동 정리 루프에서 `DMT_IsAutoPinIcon` 필터를 절대 빼지 말 것.
- `Events.TurnBegin` 은 쓰지 말 것. 모든 플레이어의 턴마다 호출됨. 항상 `Events.LocalPlayerTurnEnd` 사용.
- `pCity:GetDistricts():Members()` 는 미완성 District 도 포함. `IsComplete()` 검사 추가하지 말 것 (진행 중 자동 핀의 근거).
- 베이스 mod의 다른 lua 파일(`dmt_yieldcalculator.lua` 등)은 원작자 코드이므로 동작 보장이 깨질 수 있는 수정은 피한다.
