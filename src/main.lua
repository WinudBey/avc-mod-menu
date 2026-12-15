--- Entry point for AVCModMenu UE4SS Lua mod.
--- Wires logger, persistent configs, tabbed menu model, pages, model switcher,
--- glasses manager, UMG view, pure-Slate mouse controller, keybinds, and map-load hook.

local logger = require("logger")
logger.init()
logger.info("AVCModMenu starting up...")

--- Run a setup step inside xpcall and log OK or full traceback on failure.
---@param step_name string Step label for diagnostics
---@param fn function Setup function to run
---@return boolean, any
local function run_step(step_name, fn)
    local ok, res = xpcall(fn, function(err)
        if debug and debug.traceback then
            return debug.traceback(tostring(err), 2)
        end
        return tostring(err)
    end)
    if ok then
        logger.debug("step: " .. step_name .. " OK")
        return true, res
    end
    logger.error("step: " .. step_name .. " FAILED:\n" .. tostring(res))
    return false, nil
end

local ok_u, ue_util = run_step("require ue_util", function() return require("ue_util") end)
local ok_i18n, i18n = run_step("require i18n", function() return require("i18n") end)
local ok_m, menu_model = run_step("require menu_model", function() return require("menu_model") end)
local ok_t, theme = run_step("require menu_theme", function() return require("menu_theme") end)
local ok_cfg, menu_config = run_step("require menu_config", function() return require("menu_config") end)
local ok_kb, keybind_manager = run_step("require keybind_manager", function() return require("keybind_manager") end)
local ok_v, menu_view = run_step("require menu_view", function() return require("menu_view") end)
local ok_mc_ctrl, mouse_controller = run_step("require mouse_controller", function() return require("mouse_controller") end)
local ok_mc, model_catalog = run_step("require model_catalog", function() return require("model_catalog") end)
local ok_ms, model_switcher = run_step("require model_switcher", function() return require("model_switcher") end)
local ok_gc, glasses_config = run_step("require glasses_config", function() return require("glasses_config") end)
local ok_gm, glasses_mesh = run_step("require glasses_mesh", function() return require("glasses_mesh") end)
local ok_gmat, glasses_materials = run_step("require glasses_materials", function() return require("glasses_materials") end)
local ok_gmgr, glasses_manager = run_step("require glasses_manager", function() return require("glasses_manager") end)
local ok_md, page_models = run_step("require pages.models", function() return require("pages.models") end)
local ok_gl, page_glasses = run_step("require pages.glasses", function() return require("pages.glasses") end)
local ok_s, page_settings = run_step("require pages.settings", function() return require("pages.settings") end)
local ok_a, page_about = run_step("require pages.about", function() return require("pages.about") end)

if not (ok_u and ok_i18n and ok_m and ok_t and ok_cfg and ok_kb and ok_v and ok_mc_ctrl and ok_mc and ok_ms and ok_gc and ok_gm and ok_gmat and ok_gmgr and ok_md and ok_gl and ok_s and ok_a) then
    logger.error("Aborting AVCModMenu initialization due to module load failure.")
    return
end

local mod_dir = logger.detect_mod_dir()
local menu_cfg_path = mod_dir and (mod_dir .. "/menu_config.json") or "menu_config.json"
local glasses_cfg_path = mod_dir and (mod_dir .. "/glasses_config.json") or "glasses_config.json"
local view_config = menu_config.load(menu_cfg_path)
i18n.set_language(view_config.language)
theme.apply_theme(view_config.theme_id)

local model
local view
local switcher
local glasses_mgr
local mouse_ctrl
local keybinds

--- Persist current view_config to menu_config.json safely.
local function save_view_config()
    local ok_s, err_s = menu_config.save(menu_cfg_path, view_config)
    if not ok_s then
        logger.warn("Failed saving menu_config.json: " .. tostring(err_s))
    end
end

local function sync_view()
    view.render(model.get_render_state(10), view_config)
    if mouse_ctrl then
        mouse_ctrl.on_visibility_changed(model.is_open)
    end
end

local ok_init = run_step("create model/view/switcher/mouse and register tabs", function()
    model = menu_model.create()
    view = menu_view.create(view_config)
    switcher = model_switcher.create(model_catalog)
    local mat_mgr = glasses_materials.create()
    glasses_mgr = glasses_manager.create(glasses_config, glasses_mesh, mat_mgr, glasses_cfg_path)
    mouse_ctrl = mouse_controller.create(model, view, view_config, 10, function(px, py)
        view_config.pos_x = px
        view_config.pos_y = py
        save_view_config()
    end)

    keybinds = keybind_manager.create(view_config, function(should_save)
        if should_save then
            save_view_config()
        end
        sync_view()
    end)

    page_models.register(model, model_catalog, switcher)
    page_glasses.register(model, glasses_config, glasses_mgr)
    page_settings.register(model, view_config, keybinds, function(cfg)
        view.apply_style(cfg)
        save_view_config()
    end, function()
        mouse_ctrl.on_visibility_changed(model.is_open)
    end, function()
        keybinds.cancel_capture(true)
        menu_config.reset(view_config)
        i18n.set_language(view_config.language)
        view.apply_style(view_config)
        mouse_ctrl.on_visibility_changed(model.is_open)
        save_view_config()
    end)
    page_about.register(model, view_config)

    model.footer_provider = function()
        if keybinds and keybinds.is_capturing() then
            return i18n.t("footer.capturing")
        end
        local key_lbl = keybind_manager.format_key(view_config.toggle_key)
        local outside_part = (view_config.close_on_outside_click ~= false) and i18n.t("footer.outside_close") or ""
        return i18n.t("footer.format", key_lbl, outside_part)
    end

    model.on_navigation = function(_, reason)
        if keybinds and (reason == "close" or model.active_tab_id ~= "settings") then
            keybinds.cancel_capture(true)
            keybinds.clear_status()
        end
    end

    model.on_change = function()
        sync_view()
    end
end)

if not ok_init then
    logger.error("Aborting AVCModMenu initialization due to model/page setup failure.")
    return
end

--- Register a keybind safely and log errors on failure.
---@param key_code any Key enum entry
---@param name string Human-readable key name
---@param fn function Handler executed when key is pressed
---@param quiet boolean|nil Suppress per-key debug log when true
---@return boolean
local function safe_register_key(key_code, name, fn, quiet)
    if type(RegisterKeyBind) ~= "function" then
        logger.warn("RegisterKeyBind unavailable (not running inside UE4SS?)")
        return false
    end
    if key_code == nil then
        logger.error("Key code is nil for: " .. name)
        return false
    end
    local ok, err = pcall(RegisterKeyBind, key_code, fn)
    if ok then
        if not quiet then
            logger.debug("Registered keybind: " .. name)
        end
        return true
    end
    logger.error("Failed registering keybind " .. name .. ": " .. tostring(err))
    return false
end

local pending_keys = {}
local pending_mouse = { left = false, right = false }

--- Enqueue a keybind action name for consumption on the next game-thread tick.
---@param action_name string
local function enqueue_key_action(action_name)
    if #pending_keys < 16 then
        pending_keys[#pending_keys + 1] = action_name
    end
end

--- Drain buffered keybind actions strictly on the Unreal Engine game thread.
local function drain_pending_key_actions()
    if #pending_keys == 0 then
        return
    end
    local batch = {}
    for i = 1, #pending_keys do
        batch[i] = pending_keys[i]
        pending_keys[i] = nil
    end
    for _, act in ipairs(batch) do
        local cap_key = string.match(act, "^capture:(.+)$")
        if cap_key then
            keybinds.handle_capture_key(cap_key)
        elseif act == "capture_cancel" then
            keybinds.handle_capture_key("ESCAPE")
        elseif act == "capture_clear" then
            keybinds.handle_capture_key("BACKSPACE")
        elseif act == "toggle" then
            local now_open = model.toggle()
            logger.debug(tostring(view_config.toggle_key) .. " toggled menu -> is_open=" .. tostring(now_open))
            if not now_open then
                pending_mouse.left = false
                pending_mouse.right = false
            end
        elseif act == "toggle_glasses" then
            local cur = (glasses_mgr.get_config().enabled == true)
            glasses_mgr.set_enabled(not cur)
            logger.debug(tostring(view_config.glasses_key) .. " toggled glasses -> enabled=" .. tostring(not cur))
            if model.is_open then
                sync_view()
            end
        elseif model.is_open and not keybinds.is_capturing() then
            if act == "up" then
                model.move_up()
            elseif act == "down" then
                model.move_down()
            elseif act == "activate" then
                model.activate()
            elseif act == "left" then
                model.adjust_left()
            elseif act == "right" then
                model.adjust_right()
            elseif act == "prev_tab" then
                model.next_tab(-1)
            elseif act == "next_tab" then
                model.next_tab(1)
            elseif act == "back" then
                model.back()
                if not model.is_open then
                    pending_mouse.left = false
                    pending_mouse.right = false
                end
            end
        end
    end
end

run_step("register keybinds", function()
    if Key then
        local bound_count = 0
        for _, entry in ipairs(keybind_manager.BINDABLE_KEYS) do
            local kid = entry.id
            if Key[kid] ~= nil then
                local ok_r = safe_register_key(Key[kid], kid, function()
                    if keybinds.is_capturing() then
                        enqueue_key_action("capture:" .. kid)
                    elseif view_config.toggle_key == kid then
                        enqueue_key_action("toggle")
                    elseif view_config.glasses_key ~= "" and view_config.glasses_key == kid then
                        enqueue_key_action("toggle_glasses")
                    end
                end, true)
                if ok_r then
                    bound_count = bound_count + 1
                end
            end
        end
        logger.debug("Registered " .. tostring(bound_count) .. " bindable shortcut keys")

        safe_register_key(Key.ESCAPE, "ESCAPE", function()
            if keybinds.is_capturing() then
                enqueue_key_action("capture_cancel")
            end
        end)

        safe_register_key(Key.UP_ARROW, "UP_ARROW", function()
            if not model.is_open or keybinds.is_capturing() then return end
            enqueue_key_action("up")
        end)

        safe_register_key(Key.DOWN_ARROW, "DOWN_ARROW", function()
            if not model.is_open or keybinds.is_capturing() then return end
            enqueue_key_action("down")
        end)

        safe_register_key(Key.RETURN, "RETURN", function()
            if not model.is_open or keybinds.is_capturing() then return end
            enqueue_key_action("activate")
        end)

        safe_register_key(Key.LEFT_ARROW, "LEFT_ARROW", function()
            if not model.is_open or keybinds.is_capturing() then return end
            enqueue_key_action("left")
        end)

        safe_register_key(Key.RIGHT_ARROW, "RIGHT_ARROW", function()
            if not model.is_open or keybinds.is_capturing() then return end
            enqueue_key_action("right")
        end)

        safe_register_key(Key.Q, "Q (Prev Tab)", function()
            if not model.is_open or keybinds.is_capturing() then return end
            enqueue_key_action("prev_tab")
        end)

        safe_register_key(Key.E, "E (Next Tab)", function()
            if not model.is_open or keybinds.is_capturing() then return end
            enqueue_key_action("next_tab")
        end)

        safe_register_key(Key.BACKSPACE, "BACKSPACE", function()
            if keybinds.is_capturing() then
                enqueue_key_action("capture_clear")
                return
            end
            if not model.is_open then return end
            enqueue_key_action("back")
        end)

        safe_register_key(Key.LEFT_MOUSE_BUTTON, "LEFT_MOUSE_BUTTON", function()
            if not (model.is_open and view_config.mouse_enabled) then return end
            pending_mouse.left = true
        end)

        safe_register_key(Key.RIGHT_MOUSE_BUTTON, "RIGHT_MOUSE_BUTTON", function()
            if not (model.is_open and view_config.mouse_enabled) then return end
            pending_mouse.right = true
        end)
    else
        logger.warn("Global Key table missing; keybinds not registered.")
    end
end)

run_step("register LoadMapPostHook", function()
    if type(RegisterLoadMapPostHook) == "function" then
        local ok_hook, err_hook = pcall(RegisterLoadMapPostHook, function(Engine, World)
            local map_name = "unknown"
            pcall(function()
                if ue_util.is_valid(World) and World.GetMapName then
                    map_name = World:GetMapName()
                end
            end)
            logger.debug("LoadMapPostHook fired: map=" .. tostring(map_name))
            ue_util.invalidate_cache()
            view.invalidate()
            mouse_ctrl.on_map_loaded()
            switcher.on_map_loaded()
            glasses_mgr.on_map_loaded()
            if model.is_open then
                sync_view()
            end
        end)
        if ok_hook then
            logger.debug("Registered LoadMapPostHook")
        else
            logger.warn("RegisterLoadMapPostHook failed: " .. tostring(err_hook))
        end
    else
        logger.warn("RegisterLoadMapPostHook unavailable")
    end
end)

run_step("register periodic watchers", function()
    local tick_div = 0
    local _, backend = ue_util.loop_in_game_thread(20, "PeriodicTick", function()
        drain_pending_key_actions()
        local ext_lmb = pending_mouse.left
        local ext_rmb = pending_mouse.right
        pending_mouse.left = false
        pending_mouse.right = false
        if model.is_open and view_config.mouse_enabled then
            local ok_m, err_m = pcall(mouse_ctrl.poll_tick, ext_lmb, ext_rmb)
            if not ok_m then
                logger.error("MousePoll error: " .. tostring(err_m))
            end
        end
        tick_div = tick_div + 1
        if tick_div >= 100 then
            tick_div = 0
            if switcher.needs_tick() then
                switcher.tick_auto_lock()
            end
            if glasses_mgr.needs_tick() then
                glasses_mgr.tick_sync()
            end
        end
    end)
    if backend == "unavailable" then
        logger.warn("LoopInGameThreadWithDelay/LoopAsync unavailable; mouse hover/drag and periodic sync disabled")
    else
        logger.debug("Registered unified game-thread watcher via " .. tostring(backend) .. " (20 ms input / 2000 ms sync)")
    end
end)

-- DEV_ONLY_START
run_step("schedule i18n EN/TR real-game autotest harness", function()
    local attempts = 0
    local max_attempts = 20

    local function set_title_ui_visible(visible)
        local ok_w, wlist = pcall(FindAllOf, "UserWidget")
        if ok_w and type(wlist) == "table" then
            for _, w in ipairs(wlist) do
                if ue_util.is_valid(w) then
                    local wname = ""
                    pcall(function() wname = w:GetFullName() end)
                    if string.find(wname, "WBP_AVC_Title_Master_C", 1, true)
                        and not string.find(wname, "Default__", 1, true) then
                        pcall(function()
                            w:SetVisibility(visible and 0 or 1)
                        end)
                    end
                end
            end
        end
    end

    local function take_shot(pc, tag)
        local ok_s = false
        local ksl = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
        if ue_util.is_valid(ksl) and ksl.ExecuteConsoleCommand then
            ok_s = pcall(function()
                ksl:ExecuteConsoleCommand(pc, "Shot showui", pc)
            end)
        end
        if not ok_s and ue_util.is_valid(pc) and pc.ConsoleCommand then
            ok_s = pcall(function()
                pc:ConsoleCommand("Shot showui", false)
            end)
        end
        logger.info("AUTOTEST_SHOT tag=" .. tostring(tag) .. " ok=" .. tostring(ok_s))
    end

    local function run_autotest()
        attempts = attempts + 1
        local pc = ue_util.find_player_controller()
        if not ue_util.is_valid(pc) then
            if attempts < max_attempts then
                ue_util.run_in_game_thread_delayed(2500, "DEV_Autotest_UIWait", run_autotest)
            else
                logger.error("AUTOTEST_UI: PlayerController never became valid")
            end
            return
        end

        -- 1. Persistence check for language ("tr" and "en")
        view_config.language = "tr"
        save_view_config()
        local loaded_tr, ok_tr = menu_config.load(menu_cfg_path)
        view_config.language = "en"
        save_view_config()
        local loaded_en, ok_en = menu_config.load(menu_cfg_path)
        if ok_tr and loaded_tr.language == "tr" and ok_en and loaded_en.language == "en" then
            logger.info("AUTOTEST_CONFIG_I18N_OK")
        else
            logger.error("AUTOTEST_CONFIG_I18N_FAIL")
        end

        menu_config.reset(view_config)
        i18n.set_language(view_config.language)
        view.apply_style(view_config)
        save_view_config()
        glasses_mgr.set_style_index(1)
        glasses_mgr.set_color_index(1)
        glasses_mgr.set_lens_index(1)
        glasses_mgr.reset_fit()
        glasses_mgr.set_enabled(false)

        set_title_ui_visible(false)
        model.open()
        model.select_tab("settings")
        view.set_panel_pos(40, 40)

        local all_ok = true
        local function check(cond, msg)
            if cond then
                logger.info("AUTOTEST_PASS: " .. tostring(msg))
            else
                logger.error("AUTOTEST_FAIL: " .. tostring(msg))
                all_ok = false
            end
        end

        local function run_chain(steps, idx)
            if idx > #steps then
                return
            end
            local stp = steps[idx]
            ue_util.run_in_game_thread_delayed(stp.delay, "DEV_I18N_" .. tostring(idx), function()
                stp.fn()
                run_chain(steps, idx + 1)
            end)
        end

        run_chain({
            {
                delay = 900,
                fn = function()
                    local st = model.get_render_state(10)
                    check(i18n.get_language() == "en", "Default language is en")
                    check(st.active_tab_id == "settings", "Settings tab active")
                    check(st.page_title == "Settings", "Settings title is English")
                    check(#st.rows == 11 and st.has_scroll and st.scroll_hint == "1-10 / 11", "Settings has 11 rows with 1-10 / 11 scroll")
                    check(st.rows[1].label == "Language" and st.rows[1].value_text == "English (EN)", "Row 1 is Language = English (EN)")
                    check(st.rows[2].value_text == "F8", "Menu key defaults to F8")
                    check(st.rows[3].value_text == "None", "Glasses key defaults to None")
                    check(st.rows[4].value_text == "Night Blue", "Theme defaults to Night Blue")
                    take_shot(pc, "i18n_settings_en")
                end
            },
            {
                delay = 500,
                fn = function()
                    model.select_tab("about")
                    local st_abt = model.get_render_state(10)
                    check(st_abt.rows[1].label == "-> Mod Info", "About header 1 in EN")
                    check(st_abt.rows[3].value_text == "v0.5.0", "About version v0.5.0")
                    check(st_abt.rows[4].value_text == "Winud", "About author Winud")

                    model.select_tab("glasses")
                    local st_gl = model.get_render_state(10)
                    check(st_gl.tabs[2].label == "Glasses", "Glasses tab in EN")
                    check(st_gl.rows[1].value_text == "Classic Square", "Glasses style 1 in EN")
                    check(st_gl.rows[2].value_text == "Black", "Glasses color 1 in EN")
                    check(st_gl.rows[3].value_text == "Clear", "Glasses lens 1 in EN")
                    view.set_panel_pos(40, 40)
                end
            },
            {
                delay = 450,
                fn = function()
                    take_shot(pc, "i18n_glasses_en")
                end
            },
            {
                delay = 450,
                fn = function()
                    model.select_tab("models")
                    model.select_subtab("models_heroines")
                    local st_md = model.get_render_state(10)
                    check(st_md.tabs[1].label == "Models", "Models tab in EN")
                    check(st_md.subtabs[2].label == "Characters (15)", "Characters subtab in EN")
                    check(st_md.rows[1].label == "-> Maiko" and st_md.rows[2].label == "  Outfit 01", "Maiko Outfit 01 in EN")
                    view.set_panel_pos(40, 40)
                end
            },
            {
                delay = 450,
                fn = function()
                    take_shot(pc, "i18n_models_en")
                end
            },
            {
                delay = 450,
                fn = function()
                    -- Switch live to Turkish via Settings Row 1
                    model.select_tab("settings")
                    model.adjust_index(1, 1)
                    check(i18n.get_language() == "tr" and view_config.language == "tr", "Switched live to tr")
                    local st_tr = model.get_render_state(10)
                    check(st_tr.page_title == "Ayarlar", "Settings title switched to Ayarlar")
                    check(st_tr.rows[1].label == "Dil" and st_tr.rows[1].value_text == "Turkce (TR)", "Row 1 switched to Dil = Turkce (TR)")
                    check(st_tr.rows[3].value_text == "Yok", "Glasses key switched to Yok")
                    check(st_tr.rows[4].value_text == "Gece Mavi", "Theme switched to Gece Mavi")
                    view.set_panel_pos(40, 40)
                end
            },
            {
                delay = 450,
                fn = function()
                    take_shot(pc, "i18n_settings_tr")
                end
            },
            {
                delay = 450,
                fn = function()
                    model.select_tab("models")
                    model.select_subtab("models_heroines")
                    local st_md_tr = model.get_render_state(10)
                    check(st_md_tr.tabs[1].label == "Model", "Models tab in TR")
                    check(st_md_tr.subtabs[2].label == "Karakterler (15)", "Characters subtab in TR")
                    check(st_md_tr.rows[2].label == "  Kiyafet 01", "Maiko Kiyafet 01 in TR")

                    model.select_tab("glasses")
                    local st_gl_tr = model.get_render_state(10)
                    check(st_gl_tr.tabs[2].label == "Gozluk", "Glasses tab in TR")
                    check(st_gl_tr.rows[1].value_text == "Klasik Kare", "Glasses style 1 in TR")
                    check(st_gl_tr.rows[2].value_text == "Siyah", "Glasses color 1 in TR")
                    check(st_gl_tr.rows[3].value_text == "Seffaf", "Glasses lens 1 in TR")

                    model.select_tab("about")
                    local st_abt_tr = model.get_render_state(10)
                    check(st_abt_tr.page_title == "Hakkinda", "About title in TR")
                    check(st_abt_tr.rows[1].label == "-> Mod Bilgisi", "About header 1 in TR")
                    view.set_panel_pos(40, 40)
                end
            },
            {
                delay = 450,
                fn = function()
                    take_shot(pc, "i18n_about_tr")
                end
            },
            {
                delay = 500,
                fn = function()
                    -- Reset via Settings row 11 (Varsayilana Sifirla) -> restores default "en"
                    model.select_tab("settings")
                    model.activate_index(11)
                    check(i18n.get_language() == "en" and view_config.language == "en", "Reset restored language to en")
                    local st_rst = model.get_render_state(10)
                    check(st_rst.page_title == "Settings" and st_rst.rows[1].value_text == "English (EN)", "UI restored to English")
                    model.close()
                    if all_ok then
                        logger.info("AUTOTEST_I18N_OK")
                    else
                        logger.error("AUTOTEST_I18N_FAILED")
                    end
                end
            }
        }, 1)
    end

    local _, sched_backend = ue_util.run_in_game_thread_delayed(8000, "DEV_Autotest_I18nInit", run_autotest)
    logger.debug("i18n EN/TR autotest harness scheduled in 8000 ms via " .. tostring(sched_backend))
end)
-- DEV_ONLY_END

logger.info("AVCModMenu initialization complete.")
