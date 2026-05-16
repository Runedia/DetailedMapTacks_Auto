-- =================================================================================
-- Import base file
-- =================================================================================
local files = {
    "mappinpopup.lua",
}
for _, file in ipairs(files) do
    include(file)
    if Initialize then
        print("DMT_MapPinPopup Loading " .. file .. " as base file");
        break
    end
end

include("dmt_pin_classifier");

local previousTime = 0;
local previousControl = nil;

-- =================================================================================
-- Cache base functions
-- =================================================================================
BASE_OnDelete = OnDelete;
BASE_OnOk = OnOk;
BASE_UpdateIconOptionColors = UpdateIconOptionColors;

function OnDelete()
    LuaEvents.DMT_MapPinRemoved(GetEditPinConfig());
    BASE_OnDelete();
end

function OnOk()
    BASE_OnOk();
    LuaEvents.DMT_MapPinAdded(GetEditPinConfig());
end

function UpdateIconOptionColors()
    BASE_UpdateIconOptionColors();

    -- 더블클릭으로 확정 처리 (베이스의 IconOptionButton eLDblClick 우회용 트릭)
    if not ContextPtr:IsHidden() then
        local currentTime = Automation.GetTime();
        local currentControl = UIManager:GetControlUnderMouse(ContextPtr);
        if currentTime - previousTime < 0.5 and previousControl == currentControl then
            OnOk();
        end
        previousTime = currentTime;
        previousControl = currentControl;
    end
end

-- 자동 핀(특수지구·불가사의) 편집 시 팝업을 즉시 닫는다.
-- 신규 핀 추가 모드와 일반 수동 핀 편집은 베이스 흐름 그대로 진행.
ContextPtr:SetShowHideHandler(function(bIsHide)
    if bIsHide then return end
    if GetEditPinConfig == nil then return end
    local pin = GetEditPinConfig();
    if pin and DMT_IsAutoPinIcon(pin:GetIconName()) then
        ContextPtr:SetHide(true);
    end
end);

-- ===========================================================================
function DMT_Initialize()
    Controls.DeleteButton:RegisterCallback(Mouse.eLClick, OnDelete);
    Controls.OkButton:RegisterCallback(Mouse.eLClick, OnOk);
end
DMT_Initialize()
