-- =================================================================================
-- Import base file
-- =================================================================================
local files = {
    "mappinmanager_cqui.lua",
    "mappinmanager.lua",
};
for _, file in ipairs(files) do
    include(file)
    if Initialize then
        print("DMT_MapPinManager Loading " .. file .. " as base file");
        break;
    end
end

include("dmt_mappinsubjectmanager");
include("dmt_pin_classifier");

-- [유저 설정] 영토 상실·취소 시 자동 핀(특수지구·불가사의) 정리 여부
-- 수동으로 찍은 핀은 항상 보존된다.
local ENABLE_AUTO_PIN_CLEANUP = true;

local m_AddMapTackId:number = Input.GetActionId("AddMapTack");
local m_ToggleMapTackVisibilityId:number = Input.GetActionId("ToggleMapTackVisibility");

local m_MapPinListBtn = nil;
local m_MapPinFlags = nil;

-- =================================================================================
-- Cache base functions
-- =================================================================================
BASE_MapPinFlag_Refresh = MapPinFlag.Refresh;

-- =================================================================================
-- Overrides
-- =================================================================================
function MapPinFlag.Refresh(self)
    BASE_MapPinFlag_Refresh(self);
    UpdateYields(self);
    UpdateCanPlace(self);
end

function UpdateYields(pMapPinFlag)
    local pMapPin = pMapPinFlag:GetMapPin();

    if pMapPin ~= nil then
        local mapPinSubject = GetMapPinSubject(pMapPin:GetPlayerID(), pMapPin:GetHexX(), pMapPin:GetHexY());
        if mapPinSubject then
            local yieldString = mapPinSubject.YieldString;
            local yieldToolTip = mapPinSubject.YieldToolTip;
            if yieldString ~= nil and yieldString ~= "" then
                pMapPinFlag.m_Instance.YieldText:SetText(yieldString);
                if yieldToolTip ~= nil and yieldToolTip ~= "" then
                    pMapPinFlag.m_Instance.YieldText:SetToolTipString(yieldToolTip);
                else
                    pMapPinFlag.m_Instance.YieldText:SetToolTipString("");
                end
                pMapPinFlag.m_Instance.YieldContainer:SetHide(false);
                return;
            end
        end
    end

    pMapPinFlag.m_Instance.YieldText:SetText("");
    pMapPinFlag.m_Instance.YieldContainer:SetHide(true);
end

function UpdateCanPlace(pMapPinFlag)
    local pMapPin = pMapPinFlag:GetMapPin();

    if pMapPin ~= nil then
        local mapPinSubject = GetMapPinSubject(pMapPin:GetPlayerID(), pMapPin:GetHexX(), pMapPin:GetHexY());
        if mapPinSubject then
            local canPlace = mapPinSubject.CanPlace;
            local canPlaceToolTip = mapPinSubject.CanPlaceToolTip;
            pMapPinFlag.m_Instance.CanPlaceIcon:SetHide(canPlace);
            pMapPinFlag.m_Instance.CanPlaceIcon:SetToolTipString(canPlaceToolTip);
            return;
        end
    end

    pMapPinFlag.m_Instance.CanPlaceIcon:SetHide(true);
    pMapPinFlag.m_Instance.CanPlaceIcon:SetToolTipString("");
end

function ShowMapPins()
    if m_MapPinFlags == nil then
        m_MapPinFlags = ContextPtr:LookUpControl("/InGame/MapPinManager/MapPinFlags");
    end
    m_MapPinFlags:SetHide(false);
end

function ToggleMapPinVisibility()
    if m_MapPinListBtn == nil then
        m_MapPinListBtn = ContextPtr:LookUpControl("/InGame/MinimapPanel/MapPinListButton");
    end
    if not m_MapPinListBtn:IsSelected() then
        if m_MapPinFlags == nil then
            m_MapPinFlags = ContextPtr:LookUpControl("/InGame/MapPinManager/MapPinFlags");
        end
        m_MapPinFlags:SetHide(not m_MapPinFlags:IsHidden());
    end
end

-- 커서 위치에 수동 핀 추가 팝업을 띄운다.
-- 자동 핀 위치라면 mappinpopup_dmt 의 ShowHideHandler 가 즉시 팝업을 닫는다.
function AddMapPin()
    ShowMapPins();
    local plotX, plotY = UI.GetCursorPlotCoord();
    LuaEvents.MapPinPopup_RequestMapPin(plotX, plotY);
end

function OnInputActionTriggered(actionId:number)
    if actionId == m_AddMapTackId then
        AddMapPin();
    elseif actionId == m_ToggleMapTackVisibilityId then
        ToggleMapPinVisibility();
    end
end

-- ===========================================================================
-- 자동 핀 동기화 (특수지구·불가사의 전용)
-- ===========================================================================

-- (x, y) 위치에 핀이 존재하도록 보장한다.
-- 1) GetMapPin(x, y) lazy-create
-- 2) 실패 시 native AddMapPin(x, y) / AddMapPin() + 좌표 설정 순서로 시도
function EnsurePinAt(pPlayerCfg, x, y)
    local pin = pPlayerCfg:GetMapPin(x, y);
    if pin then return pin end

    local ok, newPin = pcall(function() return pPlayerCfg:AddMapPin(x, y) end);
    if ok and newPin then return newPin end

    local ok2, newPin2 = pcall(function() return pPlayerCfg:AddMapPin() end);
    if ok2 and newPin2 then
        pcall(function() newPin2:SetHexX(x) end);
        pcall(function() newPin2:SetHexY(y) end);
        return newPin2;
    end

    return nil;
end

function AutoSyncMapPins()
    local localPlayerID = Game.GetLocalPlayer();
    if localPlayerID == -1 then return end

    local pPlayer = Players[localPlayerID];
    local pPlayerCfg = PlayerConfigurations[localPlayerID];
    if not pPlayer or not pPlayerCfg then return end

    -- plot index → iconName
    -- 특수지구·불가사의 모두 District 컬렉션을 통해 일관되게 처리한다.
    -- DISTRICT_WONDER 의 경우 plot:GetWonderType() 으로 실제 BuildingType 을 조회한다.
    local expectedPins = {};
    local pCities = pPlayer:GetCities();
    if pCities then
        for _, pCity in pCities:Members() do
            local pCityDistricts = pCity:GetDistricts();
            if pCityDistricts then
                for _, pDistrict in pCityDistricts:Members() do
                    local districtInfo = GameInfo.Districts[pDistrict:GetType()];
                    if districtInfo and districtInfo.DistrictType ~= "DISTRICT_CITY_CENTER" then
                        local plot = Map.GetPlot(pDistrict:GetX(), pDistrict:GetY());
                        if plot then
                            local iconName = nil;
                            if districtInfo.DistrictType == "DISTRICT_WONDER" then
                                local eWonderType = plot:GetWonderType();
                                if eWonderType and eWonderType ~= -1 then
                                    local wonderDef = GameInfo.Buildings[eWonderType];
                                    if wonderDef then
                                        iconName = "ICON_" .. wonderDef.BuildingType;
                                    end
                                end
                            else
                                iconName = "ICON_" .. districtInfo.DistrictType;
                            end
                            if iconName then
                                expectedPins[plot:GetIndex()] = iconName;
                            end
                        end
                    end
                end
            end
        end
    end

    local bChanged = false;

    for plotIndex, iconName in pairs(expectedPins) do
        local plot = Map.GetPlotByIndex(plotIndex);
        if plot then
            local x, y = plot:GetX(), plot:GetY();
            local pMapPin = pPlayerCfg:GetMapPin(x, y);

            -- 같은 위치에 수동 핀이 있으면 제거 후 자동 핀이 그 자리를 차지하도록 한다.
            if pMapPin and not DMT_IsAutoPinIcon(pMapPin:GetIconName()) then
                local oldId = pMapPin:GetID();
                LuaEvents.DMT_MapPinRemoved(pMapPin);
                pPlayerCfg:DeleteMapPin(oldId);
                pMapPin = nil;
                bChanged = true;
            end

            -- 핀이 없으면 생성. GetMapPin(x,y) lazy-create 가정 후 실패 시 AddMapPin 시도.
            if pMapPin == nil then
                pMapPin = EnsurePinAt(pPlayerCfg, x, y);
            end

            if pMapPin and (pMapPin:GetIconName() ~= iconName or pMapPin:GetName() ~= "") then
                pMapPin:SetIconName(iconName);
                pMapPin:SetName("");
                LuaEvents.DMT_MapPinAdded(pMapPin);
                bChanged = true;
            end
        end
    end

    -- 영토 상실·건설 취소로 사라진 자동 핀만 정리한다. 수동 핀은 보존.
    if ENABLE_AUTO_PIN_CLEANUP then
        local pinsToDelete = nil;
        for pinID, pMapPin in pairs(pPlayerCfg:GetMapPins()) do
            local plot = Map.GetPlot(pMapPin:GetHexX(), pMapPin:GetHexY());
            local plotIndex = plot and plot:GetIndex() or -1;
            if not expectedPins[plotIndex] and DMT_IsAutoPinIcon(pMapPin:GetIconName()) then
                pinsToDelete = pinsToDelete or {};
                pinsToDelete[#pinsToDelete + 1] = pinID;
            end
        end
        if pinsToDelete then
            for i = 1, #pinsToDelete do
                local pMapPin = pPlayerCfg:GetMapPinID(pinsToDelete[i]);
                if pMapPin then
                    LuaEvents.DMT_MapPinRemoved(pMapPin);
                    pPlayerCfg:DeleteMapPin(pinsToDelete[i]);
                    bChanged = true;
                end
            end
        end
    end

    if bChanged then
        Network.BroadcastPlayerInfo();
    end
end

function DMT_Initialize()
    Events.InputActionTriggered.Add(OnInputActionTriggered);

    Events.LocalPlayerTurnEnd.Add(AutoSyncMapPins);
    Events.CityProductionChanged.Add(AutoSyncMapPins);
    Events.DistrictAddedToMap.Add(AutoSyncMapPins);
    Events.BuildingAddedToMap.Add(AutoSyncMapPins);
end
DMT_Initialize()
