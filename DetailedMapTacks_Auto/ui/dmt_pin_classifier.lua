-- =================================================================================
-- 공용 자동 핀 판별 모듈
-- manager 와 popup 컨텍스트 모두에서 include 하여 사용한다.
-- =================================================================================

DMT_WonderInfos = nil
DMT_WonderIconSet = nil

function DMT_EnsureWonderCache()
    if DMT_WonderInfos ~= nil then return end
    DMT_WonderInfos = {}
    DMT_WonderIconSet = {}
    for buildingInfo in GameInfo.Buildings() do
        if buildingInfo.IsWonder then
            DMT_WonderInfos[#DMT_WonderInfos + 1] = buildingInfo
            DMT_WonderIconSet["ICON_" .. buildingInfo.BuildingType] = true
        end
    end
end

-- 자동 핀 여부: 아이콘이 ICON_DISTRICT_* 이거나 불가사의 BuildingType 의 ICON_* 인 경우
function DMT_IsAutoPinIcon(iconName)
    if not iconName or iconName == "" then return false end
    if string.sub(iconName, 1, 14) == "ICON_DISTRICT_" then return true end
    DMT_EnsureWonderCache()
    return DMT_WonderIconSet[iconName] == true
end
