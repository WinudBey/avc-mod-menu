--- Unit tests for glasses_mesh.lua

local glasses_config = require("glasses_config")
local glasses_mesh = require("glasses_mesh")

local function assert_valid_buffer(buf, tag)
    _G.T.assert_true(type(buf) == "table", tag .. " buffer is table")
    local vcount = #buf.vertices
    local tcount = #buf.triangles
    _G.T.assert_true(vcount > 0, tag .. " has vertices")
    _G.T.assert_true(tcount > 0, tag .. " has triangles")
    _G.T.assert_eq(tcount % 3, 0, tag .. " triangles divisible by 3")
    _G.T.assert_eq(#buf.normals, vcount, tag .. " normals match vertices")
    _G.T.assert_eq(#buf.uvs, vcount, tag .. " uvs match vertices")
    _G.T.assert_eq(#buf.colors, vcount, tag .. " colors match vertices")

    for i = 1, tcount do
        local idx = buf.triangles[i]
        _G.T.assert_true(idx >= 0 and idx < vcount, tag .. " triangle index in 0-based range")
    end

    local min_y = 1e9
    local max_y = -1e9
    local min_z = 1e9
    local max_z = -1e9
    for i = 1, vcount do
        local v = buf.vertices[i]
        local n = buf.normals[i]
        _G.T.assert_true(v.X == v.X and v.Y == v.Y and v.Z == v.Z, tag .. " vertex finite")
        local nlen = math.sqrt(n.X * n.X + n.Y * n.Y + n.Z * n.Z)
        _G.T.assert_true(math.abs(nlen - 1.0) < 0.01, tag .. " unit normal length")
        if v.Y < min_y then min_y = v.Y end
        if v.Y > max_y then max_y = v.Y end
        if v.Z < min_z then min_z = v.Z end
        if v.Z > max_z then max_z = v.Z end
    end
    _G.T.assert_true(math.abs(min_y + max_y) < 0.1, tag .. " bilateral Y symmetry")
    return (max_y - min_y), (max_z - min_z)
end

-- Test all 4 styles with clear lens and with no lens
for _, style in ipairs(glasses_config.STYLES) do
    local clear_lens = glasses_config.LENS_MODES[1]
    local built_with_lens = glasses_mesh.build(style.id, glasses_config.COLORS[1].rgba, clear_lens)
    local frame_w, frame_h = assert_valid_buffer(built_with_lens.frame, style.id .. "_frame_clear")
    _G.T.assert_true(frame_w >= 11.8, style.id .. " frame width >= 11.8 cm (got " .. tostring(frame_w) .. ")")
    local min_frame_h = (style.id == "halfrim") and 2.4 or 3.4
    _G.T.assert_true(frame_h >= min_frame_h, style.id .. " frame height >= " .. tostring(min_frame_h) .. " cm (got " .. tostring(frame_h) .. ")")
    assert_valid_buffer(built_with_lens.lens, style.id .. "_lens_clear")

    local no_lens = glasses_config.LENS_MODES[4]
    local built_no_lens = glasses_mesh.build(style.id, glasses_config.COLORS[2].rgba, no_lens)
    assert_valid_buffer(built_no_lens.frame, style.id .. "_frame_nolens")
    _G.T.assert_eq(built_no_lens.lens, nil, style.id .. " lens is nil when lens_mode=none")
end
