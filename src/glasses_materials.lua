--- UE5 runtime material loader and dynamic material instance manager for 3D glasses.
--- Uses cached StaticFindObject / LoadAsset lookups with safe fallbacks and map-load cleanup.

local logger = require("logger")
local ue_util = require("ue_util")

local M = {}

local FRAME_MAT_CANDIDATES = {
    "/Game/AVC/EngineContents_Copy/BasicShapeMaterial.BasicShapeMaterial",
    "/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial",
    "/Engine/EngineMaterials/DefaultMaterial.DefaultMaterial"
}

local LENS_MAT_CANDIDATES = {
    "/Engine/EngineDebugMaterials/M_SimpleUnlitTranslucent.M_SimpleUnlitTranslucent",
    "/Game/AssetsvilleTown/Materials/MI_GlassBasic.MI_GlassBasic",
    "/Game/StarterContent/Materials/M_Glass.M_Glass",
    "/Game/ClothingStore/Materials/Mat_Glass_01.Mat_Glass_01",
    "/Game/PhotoStudios/Materials/MI_Glass_02.MI_Glass_02"
}

local FRAME_COLOR_PARAMS = { "Color", "BaseColor", "Tint", "Base Color" }
local LENS_COLOR_PARAMS = { "Color", "Tint", "BaseColor", "GlassColor" }
local LENS_OPACITY_PARAMS = { "Opacity", "Alpha", "OpacityValue", "GlassOpacity" }

--- Create a material manager instance.
---@return table
function M.create()
    local self = {
        frame_base = nil,
        frame_base_path = nil,
        lens_base = nil,
        lens_base_path = nil,
        logged_frame = false,
        logged_lens = false
    }

    --- Try locating or loading a UE material asset by full object path.
    ---@param obj_path string
    ---@return userdata|nil
    local function try_load_asset(obj_path)
        if type(obj_path) ~= "string" or obj_path == "" then
            return nil
        end
        if type(StaticFindObject) == "function" then
            local ok_f, res_f = pcall(StaticFindObject, obj_path)
            if ok_f and ue_util.is_valid(res_f) then
                return res_f
            end
        end
        if type(LoadAsset) == "function" then
            local ok_l, res_l = pcall(LoadAsset, obj_path)
            if ok_l and ue_util.is_valid(res_l) then
                return res_l
            end
        end
        return nil
    end

    --- Resolve first loadable base material from a candidate list.
    ---@param candidates table
    ---@return userdata|nil, string|nil
    local function resolve_candidate(candidates)
        for _, path in ipairs(candidates) do
            local mat = try_load_asset(path)
            if ue_util.is_valid(mat) then
                return mat, path
            end
        end
        return nil, nil
    end

    --- Invalidate cached base material UObject proxies (call on map travel).
    function self.on_map_loaded()
        self.frame_base = nil
        self.frame_base_path = nil
        self.lens_base = nil
        self.lens_base_path = nil
    end

    --- Return cached or freshly loaded frame base material.
    ---@return userdata|nil
    function self.get_frame_base()
        if ue_util.is_valid(self.frame_base) then
            return self.frame_base
        end
        local mat, path = resolve_candidate(FRAME_MAT_CANDIDATES)
        self.frame_base = mat
        self.frame_base_path = path
        if ue_util.is_valid(mat) and not self.logged_frame then
            self.logged_frame = true
            logger.info("Glasses frame base material: " .. tostring(path))
        elseif not ue_util.is_valid(mat) then
            logger.warn("No frame base material could be loaded.")
        end
        return mat
    end

    --- Return cached or freshly loaded lens base material.
    ---@return userdata|nil
    function self.get_lens_base()
        if ue_util.is_valid(self.lens_base) then
            return self.lens_base
        end
        local mat, path = resolve_candidate(LENS_MAT_CANDIDATES)
        self.lens_base = mat
        self.lens_base_path = path
        if ue_util.is_valid(mat) and not self.logged_lens then
            self.logged_lens = true
            logger.info("Glasses lens base material: " .. tostring(path))
        elseif not ue_util.is_valid(mat) then
            logger.warn("No lens base material could be loaded.")
        end
        return mat
    end

    --- Create or reuse a UMaterialInstanceDynamic for a given procedural mesh section.
    ---@param pmc userdata UProceduralMeshComponent
    ---@param section_idx number 0-based section index
    ---@param base_mat userdata
    ---@return userdata|nil MID
    local function acquire_mid(pmc, section_idx, base_mat)
        if not (ue_util.is_valid(pmc) and ue_util.is_valid(base_mat)) then
            return nil
        end
        local cur_mat = nil
        pcall(function()
            if pmc.GetMaterial then
                cur_mat = pmc:GetMaterial(section_idx)
            end
        end)
        if ue_util.is_valid(cur_mat) then
            local is_mid = false
            pcall(function()
                is_mid = (cur_mat.SetVectorParameterValue ~= nil)
            end)
            if is_mid then
                return cur_mat
            end
        end
        local mid = nil
        local ok_mid, res_mid = pcall(function()
            if pmc.CreateDynamicMaterialInstance then
                return pmc:CreateDynamicMaterialInstance(section_idx, base_mat, FName("None"))
            end
            return nil
        end)
        if ok_mid and ue_util.is_valid(res_mid) then
            mid = res_mid
        else
            -- Some UE4SS bindings omit the optional FName parameter
            local ok_mid2, res_mid2 = pcall(function()
                if pmc.CreateDynamicMaterialInstance then
                    return pmc:CreateDynamicMaterialInstance(section_idx, base_mat)
                end
                return nil
            end)
            if ok_mid2 and ue_util.is_valid(res_mid2) then
                mid = res_mid2
            end
        end
        if not ue_util.is_valid(mid) then
            pcall(function()
                if pmc.SetMaterial then
                    pmc:SetMaterial(section_idx, base_mat)
                end
            end)
            return nil
        end
        return mid
    end

    --- Set a vector color parameter across a list of common parameter names.
    ---@param mid userdata
    ---@param names table
    ---@param rgba table { R, G, B, A }
    local function set_vector_params(mid, names, rgba)
        if not (ue_util.is_valid(mid) and rgba) then
            return
        end
        local col = { R = rgba.R, G = rgba.G, B = rgba.B, A = rgba.A or 1.0 }
        for _, p in ipairs(names) do
            pcall(function()
                mid:SetVectorParameterValue(FName(p), col)
            end)
        end
    end

    --- Set a scalar parameter across a list of common parameter names.
    ---@param mid userdata
    ---@param names table
    ---@param value number
    local function set_scalar_params(mid, names, value)
        if not ue_util.is_valid(mid) then
            return
        end
        for _, p in ipairs(names) do
            pcall(function()
                mid:SetScalarParameterValue(FName(p), value)
            end)
        end
    end

    --- Log available vector/scalar parameter names on a MaterialInstanceDynamic.
    ---@param tag string
    ---@param mid userdata
    local function log_mid_params(tag, mid)
        if not ue_util.is_valid(mid) then
            return
        end
        pcall(function()
            local kml = StaticFindObject("/Script/Engine.Default__KismetMaterialLibrary")
            if ue_util.is_valid(kml) and kml.GetVectorParameterNames then
                local vnames = kml:GetVectorParameterNames(mid)
                local snames = kml:GetScalarParameterNames(mid)
                local vl = {}
                local sl = {}
                if type(vnames) == "table" then
                    for _, n in ipairs(vnames) do table.insert(vl, tostring(n:ToString())) end
                end
                if type(snames) == "table" then
                    for _, n in ipairs(snames) do table.insert(sl, tostring(n:ToString())) end
                end
                logger.info(string.format("MAT_PARAMS[%s] vec=[%s] scalar=[%s]",
                    tag, table.concat(vl, ","), table.concat(sl, ",")))
            end
        end)
    end

    --- Apply frame material and color to section 0 of a UProceduralMeshComponent.
    ---@param pmc userdata
    ---@param color_entry table { id, label, rgba }
    function self.apply_frame_material(pmc, color_entry)
        local base_mat = self.get_frame_base()
        if not (ue_util.is_valid(pmc) and ue_util.is_valid(base_mat) and color_entry) then
            return
        end
        local mid = acquire_mid(pmc, 0, base_mat)
        if ue_util.is_valid(mid) then
            if not self.logged_frame_params then
                self.logged_frame_params = true
                log_mid_params("frame", mid)
            end
            set_vector_params(mid, FRAME_COLOR_PARAMS, color_entry.rgba)
            local is_metal = (color_entry.id == "gold" or color_entry.id == "silver")
            set_scalar_params(mid, { "Metallic" }, is_metal and 0.45 or 0.08)
            set_scalar_params(mid, { "Roughness" }, is_metal and 0.22 or 0.30)
        end
    end

    --- Apply lens material and tint/opacity to section 1 of a UProceduralMeshComponent.
    ---@param pmc userdata
    ---@param lens_entry table { id, label, rgba, opacity }
    function self.apply_lens_material(pmc, lens_entry)
        if not (ue_util.is_valid(pmc) and lens_entry and lens_entry.id ~= "none") then
            return
        end
        local base_mat = self.get_lens_base()
        if not ue_util.is_valid(base_mat) then
            return
        end
        local mid = acquire_mid(pmc, 1, base_mat)
        if ue_util.is_valid(mid) then
            if not self.logged_lens_params then
                self.logged_lens_params = true
                log_mid_params("lens", mid)
            end
            set_vector_params(mid, LENS_COLOR_PARAMS, lens_entry.rgba)
            set_scalar_params(mid, LENS_OPACITY_PARAMS, tonumber(lens_entry.opacity) or 0.25)
        end
    end

    return self
end

return M
