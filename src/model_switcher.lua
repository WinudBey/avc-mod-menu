--- Runtime SkeletalMesh switcher for Nodoka (H1_Nodoka) and female character models.
--- All UObject interactions must run on the Unreal Engine game thread.

local logger = require("logger")
local ue_util = require("ue_util")
local i18n = require("i18n")

local M = {}

local SK_H1_HAIR_BONETREE_START_IDX1 = 325
local SK_H1_HAIR_BONETREE_END_IDX1 = 367
local RETARGET_MODE_SKELETON = 1

--- Safely read a UObject's full name.
---@param obj any
---@return string
local function get_full_name(obj)
    if not ue_util.is_valid(obj) then
        return ""
    end
    local ok, res = pcall(function()
        return obj:GetFullName()
    end)
    if ok and type(res) == "string" then
        return res
    end
    return ""
end

--- Create a runtime model switcher instance backed by a catalog module.
---@param catalog table model_catalog module
---@return table Switcher instance
function M.create(catalog)
    local self = {
        catalog = catalog,
        active_entry = nil,
        auto_lock = true,
        tracked = {},
        mesh_cache = {},
        saved_hair_retarget_modes = nil,
        last_status_key = "switcher.ready",
        last_status_arg = nil,
        last_status = i18n.t("switcher.ready"),
        last_applied_count = 0
    }

    local function set_status(key, arg)
        self.last_status_key = key
        self.last_status_arg = arg
        if arg ~= nil then
            self.last_status = i18n.t(key, arg)
        else
            self.last_status = i18n.t(key)
        end
    end

    --- Read the currently assigned SkeletalMesh from a SkeletalMeshComponent.
    ---@param comp userdata
    ---@return userdata|nil
    function self.get_comp_mesh(comp)
        if not ue_util.is_valid(comp) then
            return nil
        end
        local ok, mesh = pcall(function()
            if comp.GetSkeletalMeshAsset then
                return comp:GetSkeletalMeshAsset()
            end
            return nil
        end)
        if ok and ue_util.is_valid(mesh) then
            return mesh
        end
        local ok_p, prop = pcall(function()
            return comp.SkeletalMeshAsset
        end)
        if ok_p and ue_util.is_valid(prop) then
            return prop
        end
        local ok_legacy, legacy = pcall(function()
            return comp.SkeletalMesh
        end)
        if ok_legacy and ue_util.is_valid(legacy) then
            return legacy
        end
        return nil
    end

    --- Read the skeleton asset full name from a SkeletalMesh.
    ---@param mesh userdata
    ---@return string
    function self.get_skeleton_name(mesh)
        if not ue_util.is_valid(mesh) then
            return "unknown"
        end
        local skel = nil
        local ok_fn, res_fn = pcall(function()
            if mesh.GetSkeleton then
                return mesh:GetSkeleton()
            end
            return nil
        end)
        if ok_fn and ue_util.is_valid(res_fn) then
            skel = res_fn
        else
            local ok_prop, res_prop = pcall(function()
                return mesh.Skeleton
            end)
            if ok_prop and ue_util.is_valid(res_prop) then
                skel = res_prop
            end
        end
        local name = get_full_name(skel)
        if name == "" then
            return "unknown"
        end
        return name
    end

    --- Resolve the skeleton UObject from a SkeletalMesh asset.
    ---@param mesh userdata
    ---@return userdata|nil
    local function get_skeleton_obj(mesh)
        if not ue_util.is_valid(mesh) then
            return nil
        end
        local ok_fn, res_fn = pcall(function()
            if mesh.GetSkeleton then
                return mesh:GetSkeleton()
            end
            return nil
        end)
        if ok_fn and ue_util.is_valid(res_fn) then
            return res_fn
        end
        local ok_prop, res_prop = pcall(function()
            return mesh.Skeleton
        end)
        if ok_prop and ue_util.is_valid(res_prop) then
            return res_prop
        end
        return nil
    end

    --- Read and optionally update TranslationRetargetingMode for a BoneTree index range in one pass.
    ---@param bt any BoneTree TArray or mock array
    ---@param start_idx1 number First 1-based BoneTree index
    ---@param end_idx1 number Last 1-based BoneTree index
    ---@param write_val number|table|nil Uniform mode or [idx1]=mode map to apply when current differs
    ---@return table, number Map of [idx1]=previous_mode and count of modified entries
    local function update_bonetree_modes(bt, start_idx1, end_idx1, write_val)
        local prev_modes = {}
        local changed = 0
        if bt == nil then
            return prev_modes, 0
        end

        local function apply_entry(i, target)
            if target == nil then
                return
            end
            local cur = target.TranslationRetargetingMode
            prev_modes[i] = cur
            if write_val ~= nil then
                local desired = (type(write_val) == "table") and write_val[i] or write_val
                if desired ~= nil and cur ~= desired then
                    target.TranslationRetargetingMode = desired
                    changed = changed + 1
                end
            end
        end

        local used_foreach = false
        pcall(function()
            if bt.ForEach then
                used_foreach = true
                bt:ForEach(function(i, proxy)
                    if i >= start_idx1 and i <= end_idx1 then
                        local ok_g, elem = pcall(function() return proxy:get() end)
                        local target = (ok_g and elem ~= nil) and elem or proxy
                        apply_entry(i, target)
                    end
                end)
            end
        end)

        if not used_foreach then
            pcall(function()
                for i = start_idx1, end_idx1 do
                    apply_entry(i, bt[i])
                end
            end)
        end
        return prev_modes, changed
    end

    --- Toggle TranslationRetargetingMode on all SK_H1_001_Skeleton hair BoneTree entries
    --- (cc_hairBase_x and all child hair bones, 325..367) so swapped heroines keep their
    --- own hair root and strand/tip offsets under Nodoka animations.
    ---@param mesh userdata SkeletalMesh sharing SK_H1_001_Skeleton
    ---@param enable boolean True to force Skeleton retargeting (1); false to restore original modes
    ---@return boolean True if any BoneTree mode was modified
    function self.set_hair_retargeting(mesh, enable)
        local skel = get_skeleton_obj(mesh)
        if not ue_util.is_valid(skel) then
            return false
        end
        local skel_name = get_full_name(skel)
        if not string.find(skel_name, "SK_H1_001_Skeleton", 1, true) then
            return false
        end

        local ok_bt, bt = pcall(function() return skel.BoneTree end)
        if not ok_bt or bt == nil then
            return false
        end

        if enable then
            local prev_modes, changed = update_bonetree_modes(
                bt, SK_H1_HAIR_BONETREE_START_IDX1, SK_H1_HAIR_BONETREE_END_IDX1, RETARGET_MODE_SKELETON)
            if self.saved_hair_retarget_modes == nil and next(prev_modes) ~= nil then
                self.saved_hair_retarget_modes = prev_modes
            end
            if changed > 0 then
                logger.info(string.format("set_hair_retargeting: BoneTree[%d..%d] -> %d (%d updated)",
                    SK_H1_HAIR_BONETREE_START_IDX1, SK_H1_HAIR_BONETREE_END_IDX1, RETARGET_MODE_SKELETON, changed))
                return true
            end
            return false
        end

        if self.saved_hair_retarget_modes == nil then
            return false
        end
        local restore_map = self.saved_hair_retarget_modes
        self.saved_hair_retarget_modes = nil
        local _, changed = update_bonetree_modes(
            bt, SK_H1_HAIR_BONETREE_START_IDX1, SK_H1_HAIR_BONETREE_END_IDX1, restore_map)
        if changed > 0 then
            logger.info(string.format("set_hair_retargeting: restored BoneTree[%d..%d] (%d entries)",
                SK_H1_HAIR_BONETREE_START_IDX1, SK_H1_HAIR_BONETREE_END_IDX1, changed))
            return true
        end
        return false
    end

    --- Check whether a SkeletalMeshComponent belongs to Nodoka (H1).
    ---@param comp userdata
    ---@return boolean, string|nil Component full name when valid
    function self.is_nodoka_component(comp)
        if not ue_util.is_valid(comp) then
            return false, nil
        end
        local comp_name = get_full_name(comp)
        if comp_name == "" or string.find(comp_name, "Default__", 1, true) then
            return false, nil
        end
        local ok_own, owner = pcall(function() return comp:GetOwner() end)
        local owner_name = (ok_own and get_full_name(owner)) or ""
        if owner_name ~= "" and string.find(owner_name, "Default__", 1, true) then
            return false, nil
        end

        if self.tracked[comp_name] then
            return true, comp_name
        end
        if owner_name ~= "" and string.find(owner_name, "BP_H1_Look", 1, true) then
            return true, comp_name
        end
        local mesh = self.get_comp_mesh(comp)
        local mesh_name = get_full_name(mesh)
        if mesh_name ~= "" and string.find(mesh_name, "SK_H1_", 1, true) then
            return true, comp_name
        end
        return false, nil
    end

    --- Find all active Nodoka SkeletalMeshComponents in the world and track their originals.
    ---@return table Array of valid SkeletalMeshComponent userdata
    function self.find_nodoka_components()
        for key, rec in pairs(self.tracked) do
            if not ue_util.is_valid(rec.comp) then
                self.tracked[key] = nil
            end
        end

        local found = {}
        if type(FindAllOf) ~= "function" then
            return found
        end
        local ok, comps = pcall(FindAllOf, "SkeletalMeshComponent")
        if not ok or type(comps) ~= "table" then
            return found
        end

        for _, comp in ipairs(comps) do
            local match, comp_name = self.is_nodoka_component(comp)
            if match and comp_name then
                if not self.tracked[comp_name] then
                    local orig = self.get_comp_mesh(comp)
                    local orig_name = get_full_name(orig)
                    self.tracked[comp_name] = {
                        comp = comp,
                        original_mesh = orig,
                        original_mesh_name = orig_name
                    }
                    logger.debug("Tracked Nodoka component: " .. comp_name .. " orig=" .. tostring(orig_name))
                else
                    self.tracked[comp_name].comp = comp
                end
                table.insert(found, comp)
            end
        end
        return found
    end

    --- Load (or fetch cached) SkeletalMesh asset for a catalog entry. Must run on game thread.
    ---@param entry table Catalog item { id, label, path }
    ---@return userdata|nil
    function self.load_mesh(entry)
        if not entry or not entry.path then
            return nil
        end
        local cached = self.mesh_cache[entry.id]
        if ue_util.is_valid(cached) then
            return cached
        end

        local obj_path = self.catalog.to_object_path(entry.path)
        local mesh = nil

        if type(StaticFindObject) == "function" then
            local ok1, r1 = pcall(StaticFindObject, obj_path)
            if ok1 and ue_util.is_valid(r1) then
                mesh = r1
            else
                local ok2, r2 = pcall(StaticFindObject, entry.path)
                if ok2 and ue_util.is_valid(r2) then
                    mesh = r2
                end
            end
        end

        if not ue_util.is_valid(mesh) and type(LoadAsset) == "function" then
            local ok3, r3 = pcall(LoadAsset, obj_path)
            if ok3 and ue_util.is_valid(r3) then
                mesh = r3
            else
                local ok4, r4 = pcall(LoadAsset, entry.path)
                if ok4 and ue_util.is_valid(r4) then
                    mesh = r4
                else
                    logger.warn("load_mesh LoadAsset failed for " .. obj_path .. ": " .. tostring(r3 or r4))
                end
            end
        end

        if ue_util.is_valid(mesh) then
            self.mesh_cache[entry.id] = mesh
            local skel = self.get_skeleton_name(mesh)
            logger.debug("load_mesh: " .. tostring(entry.id) .. " OK skeleton=" .. tostring(skel))
            return mesh
        end

        logger.error("load_mesh failed for " .. tostring(entry.id) .. " (" .. obj_path .. ")")
        return nil
    end

    --- Apply a SkeletalMesh onto a component, skipping if already identical.
    ---@param comp userdata
    ---@param new_mesh userdata
    ---@param quiet boolean|nil Suppress per-apply debug logs when true
    ---@return boolean True if a swap was performed
    function self.apply_mesh_to_comp(comp, new_mesh, quiet)
        if not (ue_util.is_valid(comp) and ue_util.is_valid(new_mesh)) then
            return false
        end
        local cur_mesh = self.get_comp_mesh(comp)
        local cur_name = get_full_name(cur_mesh)
        local new_name = get_full_name(new_mesh)
        if cur_name ~= "" and cur_name == new_name then
            return false
        end

        if self.active_entry ~= nil then
            self.set_hair_retargeting(new_mesh, true)
        end

        local old_skel = self.get_skeleton_name(cur_mesh)
        local new_skel = self.get_skeleton_name(new_mesh)
        local same_skel = (old_skel ~= "unknown" and new_skel ~= "unknown" and old_skel == new_skel)
        if not quiet then
            logger.debug(string.format("apply_mesh_to_comp: old_skel=%s new_skel=%s same=%s",
                old_skel, new_skel, tostring(same_skel)))
        end

        pcall(function()
            if comp.EmptyOverrideMaterials then
                comp:EmptyOverrideMaterials()
            end
        end)

        local ok_set, err_set = pcall(function()
            comp:SetSkeletalMesh(new_mesh, not same_skel)
        end)
        if not ok_set then
            local ok_alt, err_alt = pcall(function()
                comp:SetSkeletalMeshAsset(new_mesh)
            end)
            if not ok_alt then
                logger.error("Failed setting SkeletalMesh (" .. tostring(err_set) .. " / " .. tostring(err_alt) .. ")")
                return false
            end
        end
        return true
    end

    --- Select a catalog entry and apply it to all current Nodoka components.
    ---@param entry table Catalog item
    ---@return number Number of components updated
    function self.select_and_apply(entry)
        if not entry then
            return 0
        end
        self.active_entry = entry
        local mesh = self.load_mesh(entry)
        if not ue_util.is_valid(mesh) then
            set_status("switcher.load_error", tostring(entry.id))
            self.last_applied_count = 0
            return 0
        end

        self.set_hair_retargeting(mesh, true)
        local comps = self.find_nodoka_components()
        local changed = 0
        local matching = 0
        local target_name = get_full_name(mesh)
        for _, comp in ipairs(comps) do
            if self.apply_mesh_to_comp(comp, mesh, changed > 0) then
                changed = changed + 1
            end
            if get_full_name(self.get_comp_mesh(comp)) == target_name then
                matching = matching + 1
            end
        end

        self.last_applied_count = matching
        if #comps == 0 then
            set_status("switcher.queued", nil)
        else
            set_status("switcher.applied", matching)
        end
        logger.info("select_and_apply: " .. tostring(entry.id) .. " -> " .. self.last_status .. " (changed=" .. tostring(changed) .. ")")
        return matching
    end

    --- Re-scan world and apply the active entry (or report Nodoka count when none active).
    ---@return number
    function self.reapply_now()
        if self.active_entry then
            return self.select_and_apply(self.active_entry)
        end
        local comps = self.find_nodoka_components()
        set_status("switcher.found_count", #comps)
        logger.info("reapply_now: " .. self.last_status)
        return #comps
    end

    --- Restore all tracked Nodoka components back to their original SkeletalMesh.
    ---@return number Number of components restored
    function self.restore_original()
        self.active_entry = nil
        local restored_retarget = false
        local restored = 0
        for key, rec in pairs(self.tracked) do
            if ue_util.is_valid(rec.comp) and ue_util.is_valid(rec.original_mesh) then
                if not restored_retarget then
                    self.set_hair_retargeting(rec.original_mesh, false)
                    restored_retarget = true
                end
                if self.apply_mesh_to_comp(rec.comp, rec.original_mesh, false) then
                    restored = restored + 1
                end
            elseif not ue_util.is_valid(rec.comp) then
                self.tracked[key] = nil
            end
        end
        self.last_applied_count = 0
        set_status("switcher.restored", restored)
        logger.info("restore_original: " .. self.last_status)
        return restored
    end

    --- Periodic auto-lock check (called on game thread when needs_tick() is true).
    function self.tick_auto_lock()
        if not (self.auto_lock and self.active_entry) then
            return
        end
        local mesh = self.load_mesh(self.active_entry)
        if not ue_util.is_valid(mesh) then
            return
        end
        self.set_hair_retargeting(mesh, true)
        local comps = self.find_nodoka_components()
        local changed = 0
        for _, comp in ipairs(comps) do
            if self.apply_mesh_to_comp(comp, mesh, true) then
                changed = changed + 1
            end
        end
        if changed > 0 then
            set_status("switcher.auto_applied", #comps)
            logger.debug("tick_auto_lock applied " .. tostring(self.active_entry.id) .. " to " .. tostring(changed) .. " component(s)")
        end
    end

    --- Handle map transitions: prune stale references and schedule reapply if auto-locked.
    function self.on_map_loaded()
        for key, rec in pairs(self.tracked) do
            if not ue_util.is_valid(rec.comp) then
                self.tracked[key] = nil
            end
        end
        for id, mesh in pairs(self.mesh_cache) do
            if not ue_util.is_valid(mesh) then
                self.mesh_cache[id] = nil
            end
        end
        if self.auto_lock and self.active_entry then
            ue_util.run_in_game_thread_delayed(1500, "ModelSwitcher_MapReapply", function()
                self.tick_auto_lock()
            end)
        end
    end

    ---@return boolean
    function self.get_auto_lock()
        return self.auto_lock
    end

    ---@param val boolean
    function self.set_auto_lock(val)
        self.auto_lock = (val == true)
        logger.debug("auto_lock set to " .. tostring(self.auto_lock))
    end

    ---@return boolean
    function self.needs_tick()
        return self.auto_lock and self.active_entry ~= nil
    end

    --- Return current UI status snapshot.
    ---@return table { active_id, active_label, auto_lock, last_status, tracked_count }
    function self.get_status()
        local count = 0
        for _ in pairs(self.tracked) do
            count = count + 1
        end
        local active_lbl = self.active_entry
            and (self.catalog.get_item_label and self.catalog.get_item_label(self.active_entry) or self.active_entry.label)
            or i18n.t("switcher.original_label")
        local status_txt = (self.last_status_arg ~= nil)
            and i18n.t(self.last_status_key, self.last_status_arg)
            or i18n.t(self.last_status_key)
        return {
            active_id = self.active_entry and self.active_entry.id or nil,
            active_label = active_lbl,
            auto_lock = self.auto_lock,
            last_status = status_txt,
            tracked_count = count
        }
    end

    return self
end

return M
