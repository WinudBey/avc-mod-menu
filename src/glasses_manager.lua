--- Runtime procedural 3D glasses attachment manager for all active main female heroines (H1..H7).
--- Detects BP_H[1-7]_Look / SK_H[1-7]_ SkeletalMeshComponents, resolves the head bone,
--- attaches a UProceduralMeshComponent, and synchronizes styles, colors, lenses, and fit transforms.

local logger = require("logger")
local ue_util = require("ue_util")
local i18n = require("i18n")

local M = {}

local HEAD_BONE_CANDIDATES = {
    "Head",
    "head",
    "J_Bip_C_Head",
    "Bip001_Head",
    "Bip001 Head",
    "DEF-head"
}

--- Calibrated base transform in the Head bone's local coordinate space (UE cm).
--- Measured on SK_H1_001_Skeleton: Head +X=Up, Head +Y=Forward, Head +Z=Right.
--- LOCAL_EYE_MID=(7.23,-1.64,0.00), LOCAL_NOSE3=(7.00,7.93,0.00), LOCAL_NOSE2=(3.43,9.48,0.00).
--- Canonical eyewear frame: +X=forward, +Y=right, +Z=up.
local BASE_HEAD_TRANSFORM = {
    loc = { X = 6.9, Y = 9.4, Z = 0.0 },
    rot = { Pitch = 0.0, Yaw = 90.0, Roll = -90.0 },
    axis_map = {
        forward = { axis = "Y", sign = 1.0 },
        up = { axis = "X", sign = 1.0 },
        right = { axis = "Z", sign = 1.0 }
    }
}

--- Safely convert an FName or userdata to string.
---@param val any
---@return string
local function fname_to_string(val)
    if val == nil then
        return ""
    end
    if type(val) == "string" then
        return val
    end
    local ok, s = pcall(function()
        if val.ToString then
            return val:ToString()
        end
        return tostring(val)
    end)
    if ok and type(s) == "string" then
        return s
    end
    return ""
end

--- Safely read a UObject full name.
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

--- Read the currently assigned SkeletalMesh on a SkeletalMeshComponent.
---@param comp userdata
---@return userdata|nil
local function get_comp_mesh(comp)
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
        return comp.SkeletalMeshAsset or comp.SkeletalMesh
    end)
    if ok_p and ue_util.is_valid(prop) then
        return prop
    end
    return nil
end

--- Create a runtime glasses manager instance.
---@param config_mod table glasses_config module
---@param mesh_mod table glasses_mesh module
---@param mat_mgr table glasses_materials instance
---@param config_path string|nil Path to glasses_config.json
---@return table
function M.create(config_mod, mesh_mod, mat_mgr, config_path)
    local loaded_cfg, loaded_ok = config_mod.load(config_path)
    if loaded_ok then
        logger.info("Loaded glasses config from: " .. tostring(config_path))
    else
        logger.debug("Using default glasses config (no existing file at " .. tostring(config_path) .. ")")
    end

    local init_status_key = loaded_cfg.enabled and "glasses.status_ready_on" or "glasses.status_off"
    local self = {
        cfg = loaded_cfg,
        config_path = config_path,
        tracked = {},
        pmc_class_cache = nil,
        bone_cache = {},
        last_status_key = init_status_key,
        last_status_arg = nil,
        last_status = i18n.t(init_status_key),
        logged_pmc_method = false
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

    --- Persist current configuration to disk.
    local function persist()
        if not self.config_path then
            return
        end
        local ok, err = config_mod.save(self.config_path, self.cfg)
        if not ok then
            logger.warn("Failed saving glasses config: " .. tostring(err))
        end
    end

    --- Find and cache /Script/ProceduralMeshComponent.ProceduralMeshComponent UClass.
    ---@return userdata|nil
    local function get_pmc_class()
        if ue_util.is_valid(self.pmc_class_cache) then
            return self.pmc_class_cache
        end
        if type(StaticFindObject) == "function" then
            local ok, cls = pcall(StaticFindObject, "/Script/ProceduralMeshComponent.ProceduralMeshComponent")
            if ok and ue_util.is_valid(cls) then
                self.pmc_class_cache = cls
                return cls
            end
        end
        return nil
    end

    --- Check whether a SkeletalMeshComponent belongs to any main heroine (H1..H7).
    ---@param comp userdata
    ---@return boolean, string|nil, string|nil comp_name, mesh_name
    function self.is_heroine_component(comp)
        if not ue_util.is_valid(comp) then
            return false, nil, nil
        end
        local comp_name = get_full_name(comp)
        if comp_name == "" or string.find(comp_name, "Default__", 1, true) then
            return false, nil, nil
        end
        local ok_own, owner = pcall(function() return comp:GetOwner() end)
        local owner_name = (ok_own and get_full_name(owner)) or ""
        if owner_name ~= "" and string.find(owner_name, "Default__", 1, true) then
            return false, nil, nil
        end

        -- Skip anime outline duplicate sub-meshes so glasses attach once per character
        if string.find(comp_name, "Outline", 1, true) then
            return false, nil, nil
        end

        local mesh = get_comp_mesh(comp)
        local mesh_name = get_full_name(mesh)

        if string.find(owner_name, "BP_H[1-7]_Look") or string.find(mesh_name, "SK_H[1-7]_") then
            return true, comp_name, mesh_name
        end
        return false, nil, nil
    end

    --- Resolve the head bone FName string on a SkeletalMeshComponent.
    ---@param comp userdata
    ---@param mesh_name string
    ---@return string|nil
    function self.resolve_head_bone(comp, mesh_name)
        if mesh_name ~= "" and self.bone_cache[mesh_name] then
            return self.bone_cache[mesh_name]
        end
        if not ue_util.is_valid(comp) then
            return nil
        end
        for _, cand in ipairs(HEAD_BONE_CANDIDATES) do
            local ok_idx, idx = pcall(function()
                if comp.GetBoneIndex then
                    return comp:GetBoneIndex(FName(cand))
                end
                return -1
            end)
            if ok_idx and type(idx) == "number" and idx >= 0 then
                if mesh_name ~= "" then
                    self.bone_cache[mesh_name] = cand
                end
                return cand
            end
        end

        local ok_num, num_bones = pcall(function()
            return comp.GetNumBones and comp:GetNumBones() or 0
        end)
        if ok_num and type(num_bones) == "number" and num_bones > 0 then
            for b = 0, num_bones - 1 do
                local ok_bn, bn = pcall(function() return comp:GetBoneName(b) end)
                local bstr = ok_bn and fname_to_string(bn) or ""
                if bstr ~= "" then
                    local low = string.lower(bstr)
                    if string.find(low, "head", 1, true)
                        and not string.find(low, "hair", 1, true)
                        and not string.find(low, "eye", 1, true)
                        and not string.find(low, "band", 1, true)
                        and not string.find(low, "end", 1, true)
                        and not string.find(low, "top", 1, true) then
                        if mesh_name ~= "" then
                            self.bone_cache[mesh_name] = bstr
                        end
                        return bstr
                    end
                end
            end
        end
        return nil
    end

    --- Log head and eye bone names/transforms for real-game calibration.
    ---@return table Diagnostics summary
    function self.inspect_heroine_bones()
        local reports = {}
        if type(FindAllOf) ~= "function" then
            return reports
        end
        local ok, comps = pcall(FindAllOf, "SkeletalMeshComponent")
        if not ok or type(comps) ~= "table" then
            return reports
        end
        for _, comp in ipairs(comps) do
            local match, comp_name, mesh_name = self.is_heroine_component(comp)
            if match and comp_name then
                local head_bone = self.resolve_head_bone(comp, mesh_name or "")
                local bones_info = {}
                local all_bone_names = {}
                pcall(function()
                    local num = comp.GetNumBones and comp:GetNumBones() or 0
                    for b = 0, num - 1 do
                        local bn = fname_to_string(comp:GetBoneName(b))
                        if b < 45 then
                            table.insert(all_bone_names, bn)
                        end
                        local low = string.lower(bn)
                        if string.find(low, "head", 1, true)
                            or string.find(low, "eye", 1, true)
                            or string.find(low, "face", 1, true)
                            or string.find(low, "nose", 1, true)
                            or string.find(low, "ear", 1, true)
                            or string.find(low, "neck", 1, true) then
                            if not string.find(low, "hair", 1, true) then
                                local loc = nil
                                pcall(function()
                                    if comp.GetSocketLocation then
                                        loc = comp:GetSocketLocation(FName(bn))
                                    end
                                end)
                                local lstr = loc and string.format("(%.2f,%.2f,%.2f)", tonumber(loc.X) or 0, tonumber(loc.Y) or 0, tonumber(loc.Z) or 0) or "?"
                                table.insert(bones_info, bn .. "=" .. lstr)
                            end
                        end
                    end
                end)
                local head_rot = nil
                local head_loc = nil
                local comp_fwd = nil
                local head_xform_str = ""
                local local_info = ""
                pcall(function()
                    local head_tr = nil
                    if head_bone and comp.GetSocketTransform then
                        head_tr = comp:GetSocketTransform(FName(head_bone), 0) -- 0 = RTS_World
                        if head_tr and head_tr.Translation then
                            head_loc = head_tr.Translation
                            head_xform_str = string.format("head_pos=(%.2f,%.2f,%.2f)",
                                tonumber(head_loc.X) or 0, tonumber(head_loc.Y) or 0, tonumber(head_loc.Z) or 0)
                        end
                    end
                    if head_bone and comp.GetSocketRotation then
                        head_rot = comp:GetSocketRotation(FName(head_bone))
                    end
                    if comp.GetForwardVector then
                        comp_fwd = comp:GetForwardVector()
                    end
                    if head_tr and head_tr.Rotation and head_loc then
                        local q = head_tr.Rotation
                        local qx, qy, qz, qw = tonumber(q.X) or 0, tonumber(q.Y) or 0, tonumber(q.Z) or 0, tonumber(q.W) or 1
                        local function world_to_head_local(wp)
                            local dx = (tonumber(wp.X) or 0) - (tonumber(head_loc.X) or 0)
                            local dy = (tonumber(wp.Y) or 0) - (tonumber(head_loc.Y) or 0)
                            local dz = (tonumber(wp.Z) or 0) - (tonumber(head_loc.Z) or 0)
                            -- Conjugate quaternion q^-1 = (-qx, -qy, -qz, qw) applied to vector v
                            local ix, iy, iz, iw = -qx, -qy, -qz, qw
                            local tx = iw * dx + iy * dz - iz * dy
                            local ty = iw * dy + iz * dx - ix * dz
                            local tz = iw * dz + ix * dy - iy * dx
                            local tw = -ix * dx - iy * dy - iz * dz
                            return {
                                X = tx * qw + tw * -ix + ty * -iz - tz * -iy,
                                Y = ty * qw + tw * -iy + tz * -ix - tx * -iz,
                                Z = tz * qw + tw * -iz + tx * -iy - ty * -ix
                            }
                        end
                        local el = comp:GetSocketLocation(FName("c_eye_l"))
                        local er = comp:GetSocketLocation(FName("c_eye_r"))
                        local n2 = comp:GetSocketLocation(FName("c_nose_02_x"))
                        local n3 = comp:GetSocketLocation(FName("c_nose_03_x"))
                        local lel = world_to_head_local(el)
                        local ler = world_to_head_local(er)
                        local ln2 = world_to_head_local(n2)
                        local ln3 = world_to_head_local(n3)
                        local mid_x = (lel.X + ler.X) * 0.5
                        local mid_y = (lel.Y + ler.Y) * 0.5
                        local mid_z = (lel.Z + ler.Z) * 0.5
                        local_info = string.format(
                            "LOCAL_EYE_L=(%.2f,%.2f,%.2f) LOCAL_EYE_R=(%.2f,%.2f,%.2f) LOCAL_EYE_MID=(%.2f,%.2f,%.2f) LOCAL_NOSE2=(%.2f,%.2f,%.2f) LOCAL_NOSE3=(%.2f,%.2f,%.2f) q=(%.3f,%.3f,%.3f,%.3f)",
                            lel.X, lel.Y, lel.Z, ler.X, ler.Y, ler.Z, mid_x, mid_y, mid_z,
                            ln2.X, ln2.Y, ln2.Z, ln3.X, ln3.Y, ln3.Z, qx, qy, qz, qw)
                    end
                end)
                local summary = string.format("BONE_INSPECT comp=%s head=%s %s head_rot=(%.1f,%.1f,%.1f) comp_fwd=(%.2f,%.2f,%.2f) %s",
                    comp_name, tostring(head_bone), head_xform_str,
                    head_rot and (tonumber(head_rot.Pitch) or 0) or 0,
                    head_rot and (tonumber(head_rot.Yaw) or 0) or 0,
                    head_rot and (tonumber(head_rot.Roll) or 0) or 0,
                    comp_fwd and (tonumber(comp_fwd.X) or 0) or 0,
                    comp_fwd and (tonumber(comp_fwd.Y) or 0) or 0,
                    comp_fwd and (tonumber(comp_fwd.Z) or 0) or 0,
                    local_info)
                logger.info(summary)
                table.insert(reports, summary)
            end
        end
        return reports
    end

    --- Compute calibrated relative location, rotation, and scale in Head bone space.
    ---@return table, table, table loc, rot, scale
    local function compute_relative_transform()
        local base = BASE_HEAD_TRANSFORM
        local loc = { X = base.loc.X, Y = base.loc.Y, Z = base.loc.Z }

        local function add_axis(map_def, delta)
            loc[map_def.axis] = loc[map_def.axis] + (delta * map_def.sign)
        end
        add_axis(base.axis_map.forward, tonumber(self.cfg.offset_forward) or 0.0)
        add_axis(base.axis_map.up, tonumber(self.cfg.offset_up) or 0.0)
        add_axis(base.axis_map.right, tonumber(self.cfg.offset_right) or 0.0)

        local pitch_delta = tonumber(self.cfg.rot_pitch) or 0.0
        local rot = {
            Pitch = base.rot.Pitch,
            Yaw = base.rot.Yaw - pitch_delta,
            Roll = base.rot.Roll
        }
        local s = tonumber(self.cfg.scale) or 1.0
        local scale = { X = s, Y = s, Z = s }
        return loc, rot, scale
    end

    --- Apply current relative transform to one ProceduralMeshComponent.
    ---@param pmc userdata
    local function apply_transform_to_pmc(pmc)
        if not ue_util.is_valid(pmc) then
            return
        end
        local loc, rot, scale = compute_relative_transform()
        pcall(function()
            if pmc.K2_SetRelativeLocationAndRotation then
                pmc:K2_SetRelativeLocationAndRotation(loc, rot, false, {}, true)
            elseif pmc.SetRelativeLocation then
                pmc:SetRelativeLocation(loc)
                pmc:SetRelativeRotation(rot)
            end
        end)
        pcall(function()
            if pmc.SetRelativeScale3D then
                pmc:SetRelativeScale3D(scale)
            end
        end)
    end

    --- Upload one geometry buffer into a UProceduralMeshComponent section.
    ---@param pmc userdata
    ---@param section_idx number
    ---@param buf table
    ---@return boolean
    local function upload_section(pmc, section_idx, buf)
        if not (ue_util.is_valid(pmc) and buf) then
            return false
        end
        local ok_lc, err_lc = pcall(function()
            pmc:CreateMeshSection_LinearColor(
                section_idx,
                buf.vertices,
                buf.triangles,
                buf.normals,
                buf.uvs,
                {},
                {},
                {},
                buf.colors,
                {},
                false,
                false
            )
        end)
        if ok_lc then
            if not self.logged_pmc_method then
                self.logged_pmc_method = true
                logger.info("ProceduralMesh upload method: CreateMeshSection_LinearColor OK")
            end
            return true
        end

        -- Convert LinearColor [0..1] to FColor bytes [0..255] for CreateMeshSection fallback
        local byte_colors = {}
        if buf.colors then
            for idx, c in ipairs(buf.colors) do
                byte_colors[idx] = {
                    B = math.max(0, math.min(255, math.floor((c.B or 1.0) * 255 + 0.5))),
                    G = math.max(0, math.min(255, math.floor((c.G or 1.0) * 255 + 0.5))),
                    R = math.max(0, math.min(255, math.floor((c.R or 1.0) * 255 + 0.5))),
                    A = math.max(0, math.min(255, math.floor((c.A or 1.0) * 255 + 0.5)))
                }
            end
        end

        local ok_std, err_std = pcall(function()
            pmc:CreateMeshSection(
                section_idx,
                buf.vertices,
                buf.triangles,
                buf.normals,
                buf.uvs,
                byte_colors,
                {},
                false
            )
        end)
        if ok_std then
            if not self.logged_pmc_method then
                self.logged_pmc_method = true
                logger.info("ProceduralMesh upload method: CreateMeshSection fallback OK (lc_err=" .. tostring(err_lc) .. ")")
            end
            return true
        end

        logger.error("Failed uploading procedural mesh section " .. tostring(section_idx)
            .. ": " .. tostring(err_lc) .. " / " .. tostring(err_std))
        return false
    end

    --- Rebuild frame and lens sections + materials on an existing ProceduralMeshComponent.
    ---@param pmc userdata
    local function rebuild_pmc_geometry(pmc)
        if not ue_util.is_valid(pmc) then
            return
        end
        pcall(function()
            if pmc.ClearAllMeshSections then
                pmc:ClearAllMeshSections()
            end
        end)

        local style = config_mod.get_style(self.cfg)
        local color = config_mod.get_color(self.cfg)
        local lens = config_mod.get_lens(self.cfg)

        local built = mesh_mod.build(style.id, color.rgba, lens)
        if built.frame and upload_section(pmc, 0, built.frame) then
            mat_mgr.apply_frame_material(pmc, color)
        end
        if built.lens and upload_section(pmc, 1, built.lens) then
            mat_mgr.apply_lens_material(pmc, lens)
        end
    end

    --- Spawn and attach a UProceduralMeshComponent onto one heroine SkeletalMeshComponent.
    ---@param comp userdata
    ---@param comp_name string
    ---@param mesh_name string
    ---@return boolean
    local function attach_to_component(comp, comp_name, mesh_name)
        local pmc_class = get_pmc_class()
        if not ue_util.is_valid(pmc_class) then
            logger.error("ProceduralMeshComponent UClass not found")
            return false
        end
        local head_bone = self.resolve_head_bone(comp, mesh_name or "")
        if not head_bone then
            logger.warn("Head bone not found for heroine component: " .. comp_name)
            return false
        end
        local ok_own, owner = pcall(function() return comp:GetOwner() end)
        if not (ok_own and ue_util.is_valid(owner)) then
            return false
        end

        local id_xform = {
            Rotation = { X = 0.0, Y = 0.0, Z = 0.0, W = 1.0 },
            Translation = { X = 0.0, Y = 0.0, Z = 0.0 },
            Scale3D = { X = 1.0, Y = 1.0, Z = 1.0 }
        }

        local ok_add, pmc = pcall(function()
            return owner:AddComponentByClass(pmc_class, true, id_xform, false)
        end)
        if not (ok_add and ue_util.is_valid(pmc)) then
            local ok_add2, pmc2 = pcall(function()
                return owner:AddComponentByClass(pmc_class, false, id_xform, false)
            end)
            if ok_add2 and ue_util.is_valid(pmc2) then
                pmc = pmc2
            else
                logger.error("AddComponentByClass(ProceduralMeshComponent) failed: " .. tostring(pmc))
                return false
            end
        end

        pcall(function()
            if pmc.SetCollisionEnabled then
                pmc:SetCollisionEnabled(0)
            end
            if pmc.SetCastShadow then
                pmc:SetCastShadow(false)
            end
        end)

        local ok_att, err_att = pcall(function()
            -- EAttachmentRule.KeepRelative == 0
            pmc:K2_AttachToComponent(comp, FName(head_bone), 0, 0, 0, true)
        end)
        if not ok_att then
            logger.warn("K2_AttachToComponent failed (" .. tostring(err_att) .. "), destroying component")
            pcall(function() pmc:K2_DestroyComponent(owner) end)
            return false
        end

        rebuild_pmc_geometry(pmc)
        apply_transform_to_pmc(pmc)
        pcall(function() pmc:SetVisibility(true, true) end)

        self.tracked[comp_name] = {
            comp = comp,
            owner = owner,
            pmc = pmc,
            head_bone = head_bone
        }
        logger.info("Attached glasses to " .. comp_name .. " bone=" .. tostring(head_bone))
        return true
    end

    --- Destroy all currently attached glasses components cleanly.
    ---@return number Count removed
    function self.detach_all()
        local removed = 0
        for key, rec in pairs(self.tracked) do
            if ue_util.is_valid(rec.pmc) then
                pcall(function() rec.pmc:SetVisibility(false, true) end)
                pcall(function() rec.pmc:K2_DetachFromComponent(0, 0, 0) end)
                pcall(function()
                    local obj = ue_util.is_valid(rec.owner) and rec.owner or rec.pmc
                    rec.pmc:K2_DestroyComponent(obj)
                end)
                removed = removed + 1
            end
            self.tracked[key] = nil
        end
        set_status("glasses.status_off", nil)
        return removed
    end

    --- Scan active heroine SkeletalMeshComponents and attach/prune glasses components.
    ---@param quiet boolean|nil Suppress debug logging when no changes occur
    ---@return number Active attached component count
    function self.sync_now(quiet)
        for key, rec in pairs(self.tracked) do
            if not (ue_util.is_valid(rec.comp) and ue_util.is_valid(rec.pmc)) then
                if ue_util.is_valid(rec.pmc) then
                    pcall(function() rec.pmc:K2_DestroyComponent(rec.pmc) end)
                end
                self.tracked[key] = nil
            end
        end

        if not self.cfg.enabled then
            local removed = self.detach_all()
            if removed > 0 and not quiet then
                logger.info("Detached " .. tostring(removed) .. " glasses component(s)")
            end
            return 0
        end

        local added = 0
        if type(FindAllOf) == "function" then
            local ok, comps = pcall(FindAllOf, "SkeletalMeshComponent")
            if ok and type(comps) == "table" then
                for _, comp in ipairs(comps) do
                    local match, comp_name, mesh_name = self.is_heroine_component(comp)
                    if match and comp_name then
                        local rec = self.tracked[comp_name]
                        if not (rec and ue_util.is_valid(rec.pmc)) then
                            if attach_to_component(comp, comp_name, mesh_name or "") then
                                added = added + 1
                            end
                        end
                    end
                end
            end
        end

        local active = 0
        for _ in pairs(self.tracked) do
            active = active + 1
        end
        if active == 0 then
            set_status("glasses.status_on_none", nil)
        else
            set_status("glasses.status_on_count", active)
        end
        if (added > 0 or not quiet) then
            logger.debug("Glasses sync_now: " .. self.last_status .. " (added=" .. tostring(added) .. ")")
        end
        return active
    end

    --- Enable or disable glasses across all heroines and persist setting.
    ---@param val boolean
    function self.set_enabled(val)
        self.cfg.enabled = (val == true)
        persist()
        if self.cfg.enabled then
            self.sync_now(false)
        else
            self.detach_all()
        end
    end

    --- Update glasses style index, persist, and rebuild active meshes.
    ---@param idx number
    function self.set_style_index(idx)
        self.cfg.style_index = idx
        self.cfg = config_mod.sanitize(self.cfg)
        persist()
        if self.cfg.enabled then
            for _, rec in pairs(self.tracked) do
                if ue_util.is_valid(rec.pmc) then
                    rebuild_pmc_geometry(rec.pmc)
                end
            end
        end
    end

    --- Update frame color index, persist, and refresh active meshes/materials.
    ---@param idx number
    function self.set_color_index(idx)
        self.cfg.color_index = idx
        self.cfg = config_mod.sanitize(self.cfg)
        persist()
        if self.cfg.enabled then
            for _, rec in pairs(self.tracked) do
                if ue_util.is_valid(rec.pmc) then
                    rebuild_pmc_geometry(rec.pmc)
                end
            end
        end
    end

    --- Update lens mode index, persist, and rebuild active meshes.
    ---@param idx number
    function self.set_lens_index(idx)
        self.cfg.lens_index = idx
        self.cfg = config_mod.sanitize(self.cfg)
        persist()
        if self.cfg.enabled then
            for _, rec in pairs(self.tracked) do
                if ue_util.is_valid(rec.pmc) then
                    rebuild_pmc_geometry(rec.pmc)
                end
            end
        end
    end

    --- Update a single fit transform field and reapply transforms live.
    ---@param field string
    ---@param value number
    function self.set_fit_param(field, value)
        self.cfg[field] = value
        self.cfg = config_mod.sanitize(self.cfg)
        persist()
        if self.cfg.enabled then
            for _, rec in pairs(self.tracked) do
                if ue_util.is_valid(rec.pmc) then
                    apply_transform_to_pmc(rec.pmc)
                end
            end
        end
    end

    --- Reset fit/position/rotation/scale fields to calibrated defaults and reapply.
    function self.reset_fit()
        config_mod.reset_fit(self.cfg)
        persist()
        if self.cfg.enabled then
            for _, rec in pairs(self.tracked) do
                if ue_util.is_valid(rec.pmc) then
                    apply_transform_to_pmc(rec.pmc)
                end
            end
        end
        logger.info("Glasses fit reset to defaults")
    end

    --- Periodic sync tick (called on game thread when needs_tick() is true).
    function self.tick_sync()
        if self.cfg.enabled then
            self.sync_now(true)
        end
    end

    ---@return boolean
    function self.needs_tick()
        return self.cfg.enabled == true
    end

    --- Clear UObject caches on map travel and schedule delayed re-attach when enabled.
    function self.on_map_loaded()
        self.tracked = {}
        self.pmc_class_cache = nil
        self.bone_cache = {}
        mat_mgr.on_map_loaded()
        if self.cfg.enabled then
            ue_util.run_in_game_thread_delayed(1500, "GlassesManager_MapReapply", function()
                self.sync_now(false)
            end)
        end
    end

    --- Return live configuration table.
    ---@return table
    function self.get_config()
        return self.cfg
    end

    --- Return UI status snapshot.
    ---@return table
    function self.get_status()
        local active = 0
        for _ in pairs(self.tracked) do
            active = active + 1
        end
        local status_txt = (self.last_status_arg ~= nil)
            and i18n.t(self.last_status_key, self.last_status_arg)
            or i18n.t(self.last_status_key)
        local style_lbl = config_mod.get_style_label
            and config_mod.get_style_label(config_mod.get_style(self.cfg))
            or config_mod.get_style(self.cfg).label
        local color_lbl = config_mod.get_color_label
            and config_mod.get_color_label(config_mod.get_color(self.cfg))
            or config_mod.get_color(self.cfg).label
        local lens_lbl = config_mod.get_lens_label
            and config_mod.get_lens_label(config_mod.get_lens(self.cfg))
            or config_mod.get_lens(self.cfg).label
        return {
            enabled = (self.cfg.enabled == true),
            active_count = active,
            style_label = style_lbl,
            color_label = color_lbl,
            lens_label = lens_lbl,
            last_status = status_txt
        }
    end

    return self
end

return M
