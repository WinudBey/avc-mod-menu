--- Single Source of Truth (SSOT) EN/TR localization module for AVCModMenu.
--- Pure Lua (no Unreal Engine dependencies) with English ("en") as default.

local M = {}

M.DEFAULT_LANGUAGE = "en"

M.LANGUAGES = {
    { id = "en", label = "English (EN)" },
    { id = "tr", label = "Turkce (TR)" }
}

M.VALID_LANGUAGES = {
    en = true,
    tr = true
}

M.STRINGS = {
    en = {
        -- Tabs, sub-tabs & page titles
        ["tab.models"] = "Models",
        ["tab.glasses"] = "Glasses",
        ["tab.settings"] = "Settings",
        ["tab.about"] = "About",
        ["page.models_nodoka"] = "Nodoka Outfits",
        ["page.models_heroines"] = "Other Main Heroines",
        ["page.glasses_general"] = "Glasses General",
        ["page.glasses_fit"] = "Position / Scale",
        ["subtab.models_nodoka"] = "Nodoka (%d)",
        ["subtab.models_heroines"] = "Characters (%d)",
        ["subtab.glasses_general"] = "General",
        ["subtab.glasses_fit"] = "Position / Scale",

        -- Quick actions
        ["qa.auto_lock"] = "Auto Lock",
        ["qa.apply"] = "Apply",
        ["qa.original"] = "Original",
        ["qa.glasses"] = "Glasses",
        ["qa.reset_fit"] = "Reset Fit",

        -- Common badges & chrome
        ["common.on"] = "On",
        ["common.off"] = "Off",
        ["common.active"] = "Active",
        ["common.none"] = "None",
        ["chrome.breadcrumb_root"] = "In-Game Mod Menu",
        ["chrome.subtitle_init"] = "v%s | In-Game Control",
        ["chrome.list_prefix"] = "List: %s",
        ["chrome.scroll_up"] = "^ Up",
        ["chrome.scroll_down"] = "v Down",
        ["footer.default"] = "F8: Close | Outside Click: Close | Q/E: Tab | Wheel: Scroll",
        ["footer.capturing"] = "Press a key... | ESC: Cancel | Backspace: Clear",
        ["footer.outside_close"] = " | Outside Click: Close",
        ["footer.format"] = "%s: Close%s | Q/E: Tab | Wheel: Scroll",

        -- Themes
        ["theme.night_blue"] = "Night Blue",
        ["theme.emerald"] = "Emerald",
        ["theme.purple"] = "Purple",
        ["theme.crimson"] = "Crimson",
        ["theme.gold"] = "Gold",

        -- Model switcher & status
        ["models.status_line"] = "Active: %s | %s",
        ["switcher.ready"] = "Ready",
        ["switcher.original_label"] = "Original (No Change)",
        ["switcher.load_error"] = "Error: Failed loading model (%s)",
        ["switcher.queued"] = "Selected (Nodoka not in scene, applies on spawn)",
        ["switcher.applied"] = "Applied (%d comp.)",
        ["switcher.found_count"] = "Found %d Nodoka component(s) in scene",
        ["switcher.restored"] = "Restored original model (%d comp.)",
        ["switcher.auto_applied"] = "Auto-applied (%d comp.)",

        -- Nodoka outfits
        ["outfit.SK_H1_001"] = "Nodoka - Outfit 01 (Default)",
        ["outfit.SK_H1_002"] = "Nodoka - Outfit 02",
        ["outfit.SK_H1_003"] = "Nodoka - Outfit 03",
        ["outfit.SK_H1_003NoBoots"] = "Nodoka - Outfit 03 (No Boots)",
        ["outfit.SK_H1_003BrowseOff"] = "Nodoka - Outfit 03 (Top Off)",
        ["outfit.SK_H1_003_BrowseOffPantieON"] = "Nodoka - Outfit 03 (Top Off / Panties)",
        ["outfit.SK_H1_003_HalfNude"] = "Nodoka - Outfit 03 (Half Nude)",
        ["outfit.SK_H1_004"] = "Nodoka - Outfit 04",
        ["outfit.SK_H1_004N"] = "Nodoka - Outfit 04 (N)",
        ["outfit.SK_H1_005"] = "Nodoka - Outfit 05",
        ["outfit.SK_H1_005N"] = "Nodoka - Outfit 05 (N)",
        ["outfit.SK_H1_006"] = "Nodoka - Outfit 06",
        ["outfit.SK_H1_006N"] = "Nodoka - Outfit 06 (N)",
        ["outfit.SK_H1_007a"] = "Nodoka - Outfit 07a",
        ["outfit.SK_H1_007Na"] = "Nodoka - Outfit 07a (N)",
        ["outfit.SK_H1_008"] = "Nodoka - Outfit 08",
        ["outfit.SK_H1_008N"] = "Nodoka - Outfit 08 (N)",

        -- Other heroine outfits (short labels under character group headers)
        ["outfit_short.SK_H2_001"] = "Outfit 01",
        ["outfit_short.SK_H2_002"] = "Outfit 02",
        ["outfit_short.SK_H2_003"] = "Outfit 03",
        ["outfit_short.SK_H2_003_OuterOff"] = "Outfit 03 (No Outer)",
        ["outfit_short.SK_H2_003_Topless"] = "Outfit 03 (Topless)",
        ["outfit_short.SK_H3_001"] = "Outfit 01",
        ["outfit_short.SK_H3_002"] = "Outfit 02",
        ["outfit_short.SK_H3_003"] = "Outfit 03",
        ["outfit_short.SK_H4_001"] = "Outfit 01",
        ["outfit_short.SK_H4_002"] = "Outfit 02",
        ["outfit_short.SK_H4_002_WithOuter"] = "Outfit 02 (With Outer)",
        ["outfit_short.SK_H4_003"] = "Outfit 03",
        ["outfit_short.SK_H4_003_OuterOnly"] = "Outfit 03 (Outer Only)",
        ["outfit_short.SK_H5_001"] = "Outfit 01",
        ["outfit_short.SK_H7_001"] = "Outfit 01",

        -- Glasses UI & presets
        ["glasses.style"] = "Glasses Style",
        ["glasses.color"] = "Frame Color",
        ["glasses.lens"] = "Lens Type",
        ["glasses.offset_forward"] = "Forward / Back",
        ["glasses.offset_up"] = "Up / Down",
        ["glasses.offset_right"] = "Right / Left",
        ["glasses.rot_pitch"] = "Tilt (Angle)",
        ["glasses.scale"] = "Scale",
        ["glasses.status_line"] = "Status: %s",
        ["glasses.status_ready_on"] = "Ready (On)",
        ["glasses.status_off"] = "Off",
        ["glasses.status_on_none"] = "On (No heroine in scene)",
        ["glasses.status_on_count"] = "On (%d character(s))",
        ["glasses.style.classic"] = "Classic Square",
        ["glasses.style.round"] = "Round",
        ["glasses.style.halfrim"] = "Half-Rim",
        ["glasses.style.sunglasses"] = "Sunglasses",
        ["glasses.color.black"] = "Black",
        ["glasses.color.red"] = "Red",
        ["glasses.color.gold"] = "Gold",
        ["glasses.color.silver"] = "Silver",
        ["glasses.color.brown"] = "Brown",
        ["glasses.color.white"] = "White",
        ["glasses.lens.clear"] = "Clear",
        ["glasses.lens.tinted"] = "Light Tint",
        ["glasses.lens.dark"] = "Dark",
        ["glasses.lens.none"] = "No Lens",

        -- Settings & keybind capture
        ["settings.language"] = "Language",
        ["settings.toggle_key"] = "Menu Toggle Key",
        ["settings.glasses_key"] = "Glasses Toggle Key",
        ["settings.theme"] = "Theme Color",
        ["settings.font_size"] = "Font Size",
        ["settings.pos_x"] = "Menu Position X",
        ["settings.pos_y"] = "Menu Position Y",
        ["settings.opacity"] = "Background Opacity",
        ["settings.mouse_enabled"] = "Mouse Support",
        ["settings.close_outside"] = "Close on Outside Click",
        ["settings.reset"] = "Reset to Defaults",
        ["keybind.press_prompt"] = "Press a key...",
        ["keybind.capture_glasses"] = "Press new key | Backspace: Clear | ESC: Cancel",
        ["keybind.capture_menu"] = "Press new key | ESC: Cancel",
        ["keybind.canceled"] = "Key assignment canceled",
        ["keybind.glasses_cleared"] = "Glasses key cleared (None)",
        ["keybind.menu_required"] = "Menu toggle key cannot be empty",
        ["keybind.in_use_menu"] = "Key is already used for menu toggle",
        ["keybind.swapped"] = "Keys swapped: %s",
        ["keybind.assigned"] = "Assigned: %s",

        -- About tab
        ["about.header_mod"] = "-> Mod Info",
        ["about.mod"] = "  Mod",
        ["about.version"] = "  Version",
        ["about.author"] = "  Author",
        ["about.features"] = "  Features",
        ["about.features_val"] = "Model, Outfit, 3D Glasses",
        ["about.header_controls"] = "-> Shortcuts & Mouse",
        ["about.menu_key"] = "  Menu Toggle",
        ["about.glasses_key"] = "  Glasses Toggle",
        ["about.keyboard"] = "  Keyboard",
        ["about.keyboard_val"] = "Q/E Tab | Arrows | Enter",
        ["about.mouse"] = "  Mouse",
        ["about.mouse_val"] = "Left Click | Drag | Wheel"
    },
    tr = {
        -- Tabs, sub-tabs & page titles
        ["tab.models"] = "Model",
        ["tab.glasses"] = "Gozluk",
        ["tab.settings"] = "Ayarlar",
        ["tab.about"] = "Hakkinda",
        ["page.models_nodoka"] = "Nodoka Kiyafetleri",
        ["page.models_heroines"] = "Diger Ana Karakterler",
        ["page.glasses_general"] = "Gozluk Genel",
        ["page.glasses_fit"] = "Konum / Olcek",
        ["subtab.models_nodoka"] = "Nodoka (%d)",
        ["subtab.models_heroines"] = "Karakterler (%d)",
        ["subtab.glasses_general"] = "Genel",
        ["subtab.glasses_fit"] = "Konum / Olcek",

        -- Quick actions
        ["qa.auto_lock"] = "Oto Koru",
        ["qa.apply"] = "Uygula",
        ["qa.original"] = "Orijinal",
        ["qa.glasses"] = "Gozluk",
        ["qa.reset_fit"] = "Konum Sifirla",

        -- Common badges & chrome
        ["common.on"] = "Acik",
        ["common.off"] = "Kapali",
        ["common.active"] = "Aktif",
        ["common.none"] = "Yok",
        ["chrome.breadcrumb_root"] = "Oyun Ici Mod Menusu",
        ["chrome.subtitle_init"] = "v%s | Oyun Ici Kontrol",
        ["chrome.list_prefix"] = "Liste: %s",
        ["chrome.scroll_up"] = "^ Yukari",
        ["chrome.scroll_down"] = "v Asagi",
        ["footer.default"] = "F8: Kapat | Disa Tikla: Kapat | Q/E: Sekme | Tekerlek: Kaydir",
        ["footer.capturing"] = "Tusa basin... | ESC: Iptal | Backspace: Temizle",
        ["footer.outside_close"] = " | Disa Tikla: Kapat",
        ["footer.format"] = "%s: Kapat%s | Q/E: Sekme | Tekerlek: Kaydir",

        -- Themes
        ["theme.night_blue"] = "Gece Mavi",
        ["theme.emerald"] = "Zumrut",
        ["theme.purple"] = "Mor",
        ["theme.crimson"] = "Kirmizi",
        ["theme.gold"] = "Altin",

        -- Model switcher & status
        ["models.status_line"] = "Aktif: %s | %s",
        ["switcher.ready"] = "Hazir",
        ["switcher.original_label"] = "Orijinal (Degisiklik Yok)",
        ["switcher.load_error"] = "Hata: Model yuklenemedi (%s)",
        ["switcher.queued"] = "Secildi (Nodoka sahnede degil, cikinca uygulanacak)",
        ["switcher.applied"] = "Uygulandi (%d bilesen)",
        ["switcher.found_count"] = "Sahnede %d Nodoka bileseni bulundu",
        ["switcher.restored"] = "Orijinal modele donuldu (%d bilesen)",
        ["switcher.auto_applied"] = "Otomatik uygulandi (%d bilesen)",

        -- Nodoka outfits
        ["outfit.SK_H1_001"] = "Nodoka - Kiyafet 01 (Varsayilan)",
        ["outfit.SK_H1_002"] = "Nodoka - Kiyafet 02",
        ["outfit.SK_H1_003"] = "Nodoka - Kiyafet 03",
        ["outfit.SK_H1_003NoBoots"] = "Nodoka - Kiyafet 03 (Botsuz)",
        ["outfit.SK_H1_003BrowseOff"] = "Nodoka - Kiyafet 03 (Ust Yok)",
        ["outfit.SK_H1_003_BrowseOffPantieON"] = "Nodoka - Kiyafet 03 (Ust Yok / Ic Camasirli)",
        ["outfit.SK_H1_003_HalfNude"] = "Nodoka - Kiyafet 03 (Yari Ciplak)",
        ["outfit.SK_H1_004"] = "Nodoka - Kiyafet 04",
        ["outfit.SK_H1_004N"] = "Nodoka - Kiyafet 04 (N)",
        ["outfit.SK_H1_005"] = "Nodoka - Kiyafet 05",
        ["outfit.SK_H1_005N"] = "Nodoka - Kiyafet 05 (N)",
        ["outfit.SK_H1_006"] = "Nodoka - Kiyafet 06",
        ["outfit.SK_H1_006N"] = "Nodoka - Kiyafet 06 (N)",
        ["outfit.SK_H1_007a"] = "Nodoka - Kiyafet 07a",
        ["outfit.SK_H1_007Na"] = "Nodoka - Kiyafet 07a (N)",
        ["outfit.SK_H1_008"] = "Nodoka - Kiyafet 08",
        ["outfit.SK_H1_008N"] = "Nodoka - Kiyafet 08 (N)",

        -- Other heroine outfits (short labels under character group headers)
        ["outfit_short.SK_H2_001"] = "Kiyafet 01",
        ["outfit_short.SK_H2_002"] = "Kiyafet 02",
        ["outfit_short.SK_H2_003"] = "Kiyafet 03",
        ["outfit_short.SK_H2_003_OuterOff"] = "Kiyafet 03 (Dislik Yok)",
        ["outfit_short.SK_H2_003_Topless"] = "Kiyafet 03 (Ustsuz)",
        ["outfit_short.SK_H3_001"] = "Kiyafet 01",
        ["outfit_short.SK_H3_002"] = "Kiyafet 02",
        ["outfit_short.SK_H3_003"] = "Kiyafet 03",
        ["outfit_short.SK_H4_001"] = "Kiyafet 01",
        ["outfit_short.SK_H4_002"] = "Kiyafet 02",
        ["outfit_short.SK_H4_002_WithOuter"] = "Kiyafet 02 (Dislikli)",
        ["outfit_short.SK_H4_003"] = "Kiyafet 03",
        ["outfit_short.SK_H4_003_OuterOnly"] = "Kiyafet 03 (Sadece Dislik)",
        ["outfit_short.SK_H5_001"] = "Kiyafet 01",
        ["outfit_short.SK_H7_001"] = "Kiyafet 01",

        -- Glasses UI & presets
        ["glasses.style"] = "Gozluk Stili",
        ["glasses.color"] = "Cerceve Rengi",
        ["glasses.lens"] = "Cam Tipi",
        ["glasses.offset_forward"] = "Ileri / Geri",
        ["glasses.offset_up"] = "Yukari / Asagi",
        ["glasses.offset_right"] = "Sag / Sol",
        ["glasses.rot_pitch"] = "Egilme (Aci)",
        ["glasses.scale"] = "Olcek",
        ["glasses.status_line"] = "Durum: %s",
        ["glasses.status_ready_on"] = "Hazir (Acik)",
        ["glasses.status_off"] = "Kapali",
        ["glasses.status_on_none"] = "Acik (Kadin karakter sahnede degil)",
        ["glasses.status_on_count"] = "Acik (%d karakter)",
        ["glasses.style.classic"] = "Klasik Kare",
        ["glasses.style.round"] = "Yuvarlak",
        ["glasses.style.halfrim"] = "Yarim Cerceve",
        ["glasses.style.sunglasses"] = "Gunes Gozlugu",
        ["glasses.color.black"] = "Siyah",
        ["glasses.color.red"] = "Kirmizi",
        ["glasses.color.gold"] = "Altin",
        ["glasses.color.silver"] = "Gumus",
        ["glasses.color.brown"] = "Kahverengi",
        ["glasses.color.white"] = "Beyaz",
        ["glasses.lens.clear"] = "Seffaf",
        ["glasses.lens.tinted"] = "Hafif Renkli",
        ["glasses.lens.dark"] = "Koyu",
        ["glasses.lens.none"] = "Camsiz",

        -- Settings & keybind capture
        ["settings.language"] = "Dil",
        ["settings.toggle_key"] = "Menu Ac/Kapa Tusu",
        ["settings.glasses_key"] = "Gozluk Ac/Kapa Tusu",
        ["settings.theme"] = "Tema Rengi",
        ["settings.font_size"] = "Yazi boyutu",
        ["settings.pos_x"] = "Menu konumu X",
        ["settings.pos_y"] = "Menu konumu Y",
        ["settings.opacity"] = "Arka plan opakligi",
        ["settings.mouse_enabled"] = "Fare destegi",
        ["settings.close_outside"] = "Disa tiklayinca kapat",
        ["settings.reset"] = "Varsayilana Sifirla",
        ["keybind.press_prompt"] = "Tusa basin...",
        ["keybind.capture_glasses"] = "Yeni tusa basin | Backspace: Temizle | ESC: Iptal",
        ["keybind.capture_menu"] = "Yeni tusa basin | ESC: Iptal",
        ["keybind.canceled"] = "Tus atama iptal edildi",
        ["keybind.glasses_cleared"] = "Gozluk tusu temizlendi (Yok)",
        ["keybind.menu_required"] = "Menu ac/kapa tusu bos birakilamaz",
        ["keybind.in_use_menu"] = "Bu tus menu ac/kapa icin kullaniyor",
        ["keybind.swapped"] = "Tuslar yer degistirdi: %s",
        ["keybind.assigned"] = "Atandi: %s",

        -- About tab
        ["about.header_mod"] = "-> Mod Bilgisi",
        ["about.mod"] = "  Mod",
        ["about.version"] = "  Surum",
        ["about.author"] = "  Yapimci",
        ["about.features"] = "  Ozellikler",
        ["about.features_val"] = "Model, Kiyafet, 3D Gozluk",
        ["about.header_controls"] = "-> Kisayollar ve Fare",
        ["about.menu_key"] = "  Menu Ac/Kapa",
        ["about.glasses_key"] = "  Gozluk Ac/Kapa",
        ["about.keyboard"] = "  Klavye",
        ["about.keyboard_val"] = "Q/E Sekme | Oklar | Enter",
        ["about.mouse"] = "  Fare",
        ["about.mouse_val"] = "Sol Tik | Surukle | Tekerlek"
    }
}

local active_language = M.DEFAULT_LANGUAGE

--- Check whether a language identifier is supported ("en" or "tr", case-insensitive).
---@param lang any
---@return boolean
function M.is_valid(lang)
    if type(lang) ~= "string" then
        return false
    end
    return M.VALID_LANGUAGES[string.lower(lang)] == true
end

--- Normalize a language identifier, falling back to DEFAULT_LANGUAGE ("en").
---@param lang any
---@return string
function M.normalize(lang)
    if type(lang) ~= "string" then
        return M.DEFAULT_LANGUAGE
    end
    local cleaned = string.lower((string.gsub(lang, "%s+", "")))
    if M.VALID_LANGUAGES[cleaned] then
        return cleaned
    end
    return M.DEFAULT_LANGUAGE
end

--- Return the currently active language code ("en" or "tr").
---@return string
function M.get_language()
    return active_language
end

--- Set the active language code, normalizing invalid values to DEFAULT_LANGUAGE ("en").
---@param lang any
---@return string Applied language code
function M.set_language(lang)
    active_language = M.normalize(lang)
    return active_language
end

--- Return 1-based language index for a language ID (uses active language when omitted).
---@param lang any
---@return number
function M.get_language_index(lang)
    local target = (lang ~= nil) and M.normalize(lang) or active_language
    for idx, entry in ipairs(M.LANGUAGES) do
        if entry.id == target then
            return idx
        end
    end
    return 1
end

--- Return clamped language entry from M.LANGUAGES for a 1-based index.
---@param idx number|nil
---@return table { id, label }
function M.get_language_by_index(idx)
    local n = math.floor((tonumber(idx) or 1) + 0.5)
    if n < 1 then
        n = 1
    elseif n > #M.LANGUAGES then
        n = #M.LANGUAGES
    end
    return M.LANGUAGES[n]
end

--- Translate a localization key using the active language with safe EN/TR/key fallback.
---@param key string
---@param ... any Optional string.format arguments
---@return string
function M.t(key, ...)
    local dict = M.STRINGS[active_language] or M.STRINGS[M.DEFAULT_LANGUAGE]
    local tmpl = (dict and dict[key])
        or (M.STRINGS.en and M.STRINGS.en[key])
        or (M.STRINGS.tr and M.STRINGS.tr[key])
        or tostring(key)
    if select("#", ...) > 0 then
        local args = { ... }
        local ok, formatted = pcall(function()
            return string.format(tmpl, table.unpack(args))
        end)
        if ok and type(formatted) == "string" then
            return formatted
        end
    end
    return tmpl
end

return M
