--- Unit tests for model_switcher.lua BoneTree hair retargeting and runtime mesh swap.

local model_catalog = require("model_catalog")
local model_switcher = require("model_switcher")

local function with_globals(overrides, fn)
    local saved = {}
    for k, v in pairs(overrides) do
        saved[k] = _G[k]
        if v == false then
            _G[k] = nil
        else
            _G[k] = v
        end
    end
    local ok, err = pcall(fn)
    for k, _ in pairs(overrides) do
        _G[k] = saved[k]
    end
    if not ok then
        error(err, 2)
    end
end

local function make_bonetree_tarray(len)
    local nodes = {}
    for i = 1, len do
        nodes[i] = { TranslationRetargetingMode = 0 }
    end
    local bt = {
        nodes = nodes,
        ForEach = function(self_bt, cb)
            for idx1, node in ipairs(self_bt.nodes) do
                cb(idx1, {
                    get = function()
                        return node
                    end
                })
            end
        end
    }
    return bt
end

local function make_skeleton(full_name, bt)
    return {
        IsValid = function() return true end,
        GetFullName = function() return full_name end,
        BoneTree = bt
    }
end

local function make_mesh(full_name, skel)
    return {
        IsValid = function() return true end,
        GetFullName = function() return full_name end,
        GetSkeleton = function() return skel end,
        Skeleton = skel
    }
end

local function make_comp(comp_name, owner_name, initial_mesh, events)
    local state = { mesh = initial_mesh }
    return {
        IsValid = function() return true end,
        GetFullName = function() return comp_name end,
        GetOwner = function()
            return {
                IsValid = function() return true end,
                GetFullName = function() return owner_name end
            }
        end,
        GetSkeletalMeshAsset = function() return state.mesh end,
        EmptyOverrideMaterials = function() end,
        SetSkeletalMesh = function(_, new_mesh, reinit)
            if events then
                local bt = new_mesh:GetSkeleton().BoneTree
                local all_hair_one = true
                if bt and bt.nodes then
                    for idx = 325, 367 do
                        if not bt.nodes[idx] or bt.nodes[idx].TranslationRetargetingMode ~= 1 then
                            all_hair_one = false
                            break
                        end
                    end
                else
                    all_hair_one = false
                end
                table.insert(events, {
                    comp = comp_name,
                    mesh = new_mesh:GetFullName(),
                    reinit = reinit,
                    hair_range_all_one = all_hair_one
                })
            end
            state.mesh = new_mesh
        end
    }
end

-- 1. set_hair_retargeting sets ONLY BoneTree[325..367] to 1 on SK_H1_001_Skeleton and restores original modes
do
    local bt = make_bonetree_tarray(487)
    bt.nodes[340].TranslationRetargetingMode = 2
    local skel = make_skeleton("Skeleton /Game/AVC/Mesh/H1_Nodoka/SK_H1_001_Skeleton.SK_H1_001_Skeleton", bt)
    local mesh = make_mesh("SkeletalMesh /Game/AVC/Mesh/H5_Mobuko/SK_H5_001.SK_H5_001", skel)
    local sw = model_switcher.create(model_catalog)

    local changed_on = sw.set_hair_retargeting(mesh, true)
    _G.T.assert_true(changed_on, "set_hair_retargeting(true) returns true on first enable")
    for i = 1, 487 do
        if i >= 325 and i <= 367 then
            _G.T.assert_eq(bt.nodes[i].TranslationRetargetingMode, 1, "Hair BoneTree[" .. i .. "] set to Skeleton (1)")
        else
            _G.T.assert_eq(bt.nodes[i].TranslationRetargetingMode, 0, "Non-hair BoneTree[" .. i .. "] stays 0")
        end
    end

    local changed_again = sw.set_hair_retargeting(mesh, true)
    _G.T.assert_false(changed_again, "second enable is a no-op returning false")

    -- Re-applying preserves originally saved modes even if an entry drifted back to 0
    bt.nodes[359].TranslationRetargetingMode = 0
    local repaired = sw.set_hair_retargeting(mesh, true)
    _G.T.assert_true(repaired, "set_hair_retargeting(true) repairs drifted hair index")
    _G.T.assert_eq(bt.nodes[359].TranslationRetargetingMode, 1, "BoneTree[359] restored to 1")

    local restored = sw.set_hair_retargeting(mesh, false)
    _G.T.assert_true(restored, "set_hair_retargeting(false) restores original modes")
    for i = 325, 367 do
        local expected = (i == 340) and 2 or 0
        _G.T.assert_eq(bt.nodes[i].TranslationRetargetingMode, expected, "BoneTree[" .. i .. "] restored to " .. expected)
    end
end

-- 2. select_and_apply enables BoneTree[325..367]=1 BEFORE SetSkeletalMesh, and restore_original restores 0
do
    local bt = make_bonetree_tarray(487)
    local skel = make_skeleton("Skeleton /Game/AVC/Mesh/H1_Nodoka/SK_H1_001_Skeleton.SK_H1_001_Skeleton", bt)
    local h1_mesh = make_mesh("SkeletalMesh /Game/AVC/Mesh/H1_Nodoka/SK_H1_001.SK_H1_001", skel)
    local h5_mesh = make_mesh("SkeletalMesh /Game/AVC/Mesh/H5_Mobuko/SK_H5_001.SK_H5_001", skel)
    local events = {}
    local comp_base = make_comp(
        "SkeletalMeshComponent /Game/Test.Test:PersistentLevel.ActorA.base",
        "BP_H1_Look_C /Game/Test.Test:PersistentLevel.ActorA",
        h1_mesh,
        events
    )
    local comp_outline = make_comp(
        "SkeletalMeshComponent /Game/Test.Test:PersistentLevel.ActorA.Outline",
        "BP_H1_Look_C /Game/Test.Test:PersistentLevel.ActorA",
        h1_mesh,
        events
    )

    with_globals({
        StaticFindObject = false,
        LoadAsset = function(path)
            if string.find(path, "SK_H5_001", 1, true) then
                return h5_mesh
            end
            return nil
        end,
        FindAllOf = function(cls)
            if cls == "SkeletalMeshComponent" then
                return { comp_base, comp_outline }
            end
            return {}
        end
    }, function()
        local sw = model_switcher.create(model_catalog)
        local entry = model_catalog.find_by_id("SK_H5_001")
        local applied = sw.select_and_apply(entry)
        _G.T.assert_eq(applied, 2, "select_and_apply updates both base and Outline")
        _G.T.assert_eq(#events, 2, "SetSkeletalMesh called twice")
        _G.T.assert_true(events[1].hair_range_all_one, "BoneTree[325..367] are all 1 BEFORE first SetSkeletalMesh")
        _G.T.assert_true(events[2].hair_range_all_one, "BoneTree[325..367] are all 1 BEFORE second SetSkeletalMesh")
        _G.T.assert_false(events[1].reinit, "same skeleton keeps bReinitPose=false")

        local st = sw.get_status()
        _G.T.assert_eq(st.active_id, "SK_H5_001", "active_id is SK_H5_001")
        _G.T.assert_eq(st.tracked_count, 2, "2 tracked components")
        _G.T.assert_true(sw.needs_tick(), "needs_tick is true when auto_lock=true and active_entry set")

        local restored = sw.restore_original()
        _G.T.assert_eq(restored, 2, "restore_original restores 2 components")
        for i = 325, 367 do
            _G.T.assert_eq(bt.nodes[i].TranslationRetargetingMode, 0, "restore_original resets BoneTree[" .. i .. "] to 0")
        end
        _G.T.assert_false(sw.needs_tick(), "needs_tick is false after restore_original")
        _G.T.assert_eq(sw.get_status().active_id, nil, "active_id is nil after restore_original")
    end)
end

-- 3. Unrelated skeleton and missing/short BoneTree handled safely without errors
do
    local bt_npc = make_bonetree_tarray(487)
    local npc_skel = make_skeleton("Skeleton /Game/AVC/Mesh/NPC/SKL_NPC_VRM.SKL_NPC_VRM", bt_npc)
    local npc_mesh = make_mesh("SkeletalMesh /Game/AVC/Mesh/NPC/SK_NPC.SK_NPC", npc_skel)

    local short_bt = { { TranslationRetargetingMode = 0 } }
    local short_skel = make_skeleton("Skeleton /Game/AVC/Mesh/H1_Nodoka/SK_H1_001_Skeleton.SK_H1_001_Skeleton", short_bt)
    local short_mesh = make_mesh("SkeletalMesh /Game/AVC/Mesh/H1_Nodoka/SK_H1_Short.SK_H1_Short", short_skel)

    local no_bt_skel = make_skeleton("Skeleton /Game/AVC/Mesh/H1_Nodoka/SK_H1_001_Skeleton.SK_H1_001_Skeleton", nil)
    local no_bt_mesh = make_mesh("SkeletalMesh /Game/AVC/Mesh/H1_Nodoka/SK_H1_NoBT.SK_H1_NoBT", no_bt_skel)

    local sw = model_switcher.create(model_catalog)
    _G.T.assert_false(sw.set_hair_retargeting(npc_mesh, true), "unrelated skeleton ignored")
    _G.T.assert_eq(bt_npc.nodes[325].TranslationRetargetingMode, 0, "unrelated skeleton BoneTree untouched")
    _G.T.assert_false(sw.set_hair_retargeting(short_mesh, true), "short BoneTree safely returns false")
    _G.T.assert_false(sw.set_hair_retargeting(no_bt_mesh, true), "nil BoneTree safely returns false")
    _G.T.assert_false(sw.set_hair_retargeting(nil, true), "nil mesh safely returns false")
end

-- 4. auto_lock toggle updates needs_tick and get_status
do
    local sw = model_switcher.create(model_catalog)
    _G.T.assert_true(sw.get_auto_lock(), "auto_lock defaults to true")
    sw.set_auto_lock(false)
    _G.T.assert_false(sw.get_auto_lock(), "auto_lock becomes false")
    _G.T.assert_false(sw.needs_tick(), "needs_tick is false when auto_lock=false")
    _G.T.assert_false(sw.get_status().auto_lock, "get_status reflects auto_lock=false")
end
