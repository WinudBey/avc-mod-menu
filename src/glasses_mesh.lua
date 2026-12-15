--- Pure Lua procedural 3D glasses geometry builder.
--- Canonical coordinate space (UE cm, centered at nose bridge between eyes):
---   +X = forward (away from face), +Y = right, +Z = up.
--- Produces 0-based triangle buffers compatible with UE5 UProceduralMeshComponent.

local M = {}

local function v3(x, y, z)
    return { X = x, Y = y, Z = z }
end

local function v_sub(a, b)
    return { X = a.X - b.X, Y = a.Y - b.Y, Z = a.Z - b.Z }
end

local function v_add(a, b)
    return { X = a.X + b.X, Y = a.Y + b.Y, Z = a.Z + b.Z }
end

local function v_scale(a, s)
    return { X = a.X * s, Y = a.Y * s, Z = a.Z * s }
end

local function v_dot(a, b)
    return a.X * b.X + a.Y * b.Y + a.Z * b.Z
end

local function v_cross(a, b)
    return {
        X = a.Y * b.Z - a.Z * b.Y,
        Y = a.Z * b.X - a.X * b.Z,
        Z = a.X * b.Y - a.Y * b.X
    }
end

local function v_norm(a)
    local len = math.sqrt(a.X * a.X + a.Y * a.Y + a.Z * a.Z)
    if len < 1e-8 then
        return { X = 0.0, Y = 0.0, Z = 1.0 }
    end
    return { X = a.X / len, Y = a.Y / len, Z = a.Z / len }
end

local function clone_color(rgba)
    local c = rgba or { R = 0.08, G = 0.08, B = 0.10, A = 1.0 }
    return { R = c.R, G = c.G, B = c.B, A = c.A or 1.0 }
end

--- Allocate an empty procedural mesh section buffer.
---@return table
function M.new_buffer()
    return {
        vertices = {},
        triangles = {},
        normals = {},
        uvs = {},
        colors = {}
    }
end

--- Append a single vertex and return its 0-based index.
---@param buf table
---@param pos table { X, Y, Z }
---@param norm table { X, Y, Z }
---@param u number
---@param v number
---@param rgba table
---@return number 0-based index
local function push_vertex(buf, pos, norm, u, v, rgba)
    local verts = buf.vertices
    local norms = buf.normals
    local uvs = buf.uvs
    local cols = buf.colors
    local idx = #verts
    verts[idx + 1] = v3(pos.X, pos.Y, pos.Z)
    norms[idx + 1] = v_norm(norm)
    uvs[idx + 1] = { X = u, Y = v }
    cols[idx + 1] = clone_color(rgba)
    return idx
end

--- Append a triangle using 0-based indices.
---@param buf table
---@param i0 number
---@param i1 number
---@param i2 number
local function push_tri(buf, i0, i1, i2)
    if i0 == nil or i1 == nil or i2 == nil then
        return
    end
    local tris = buf.triangles
    local n = #tris
    tris[n + 1] = i0
    tris[n + 2] = i1
    tris[n + 3] = i2
end

--- Compute an initial orthonormal reference vector perpendicular to `tangent`.
---@param tangent table
---@return table
local function initial_normal(tangent)
    local up = math.abs(tangent.Z) < 0.9 and v3(0.0, 0.0, 1.0) or v3(1.0, 0.0, 0.0)
    return v_norm(v_cross(up, tangent))
end

--- Sweep a smooth radial tube along a 3D polyline using parallel-transport frames.
---@param buf table Target mesh buffer
---@param points table Array of { X, Y, Z } points (>= 2)
---@param radius number Tube radius in cm
---@param radial_segs number Cross-section segments (e.g. 8)
---@param closed boolean Whether last point connects seamlessly back to first
---@param rgba table Color { R, G, B, A }
function M.add_tube_path(buf, points, radius, radial_segs, closed, rgba)
    local n = #points
    if n < 2 then
        return
    end
    radial_segs = radial_segs or 8

    -- Compute per-point unit tangents
    local tangents = {}
    for i = 1, n do
        local prev_p = closed and points[((i - 2) % n) + 1] or points[math.max(1, i - 1)]
        local next_p = closed and points[(i % n) + 1] or points[math.min(n, i + 1)]
        tangents[i] = v_norm(v_sub(next_p, prev_p))
    end

    -- Parallel-transport normal frames along the polyline
    local normals = {}
    local binormals = {}
    normals[1] = initial_normal(tangents[1])
    binormals[1] = v_norm(v_cross(tangents[1], normals[1]))

    for i = 2, n do
        local t = tangents[i]
        local prev_n = normals[i - 1]
        local proj = v_sub(prev_n, v_scale(t, v_dot(prev_n, t)))
        local len2 = v_dot(proj, proj)
        if len2 < 1e-6 then
            normals[i] = initial_normal(t)
        else
            normals[i] = v_norm(proj)
        end
        binormals[i] = v_norm(v_cross(t, normals[i]))
    end

    -- Build rings (duplicate ring seam on closed loops for clean UV wrap)
    local ring_starts = {}
    local two_pi = math.pi * 2.0
    for i = 1, n do
        local p = points[i]
        local nrm = normals[i]
        local bin = binormals[i]
        local u_val = (i - 1) / math.max(1, n - 1)
        ring_starts[i] = #buf.vertices
        for s = 0, radial_segs - 1 do
            local ang = (s / radial_segs) * two_pi
            local ca = math.cos(ang)
            local sa = math.sin(ang)
            local dir = v_add(v_scale(nrm, ca), v_scale(bin, sa))
            local pos = v_add(p, v_scale(dir, radius))
            push_vertex(buf, pos, dir, u_val, s / radial_segs, rgba)
        end
    end

    local seg_count = closed and n or (n - 1)
    for i = 1, seg_count do
        local next_i = (i % n) + 1
        local r0 = ring_starts[i]
        local r1 = ring_starts[next_i]
        for s = 0, radial_segs - 1 do
            local ns = (s + 1) % radial_segs
            local a = r0 + s
            local b = r1 + s
            local c = r1 + ns
            local d = r0 + ns
            push_tri(buf, a, b, c)
            push_tri(buf, a, c, d)
        end
    end

    -- Add flat end-caps for open tubes (e.g. temples, half-rim arcs)
    if not closed then
        local start_center = push_vertex(buf, points[1], v_scale(tangents[1], -1.0), 0.5, 0.5, rgba)
        local r_first = ring_starts[1]
        for s = 0, radial_segs - 1 do
            local ns = (s + 1) % radial_segs
            local ang0 = (s / radial_segs) * two_pi
            local ang1 = (ns / radial_segs) * two_pi
            local p0 = v_add(points[1], v_scale(v_add(v_scale(normals[1], math.cos(ang0)), v_scale(binormals[1], math.sin(ang0))), radius))
            local p1 = v_add(points[1], v_scale(v_add(v_scale(normals[1], math.cos(ang1)), v_scale(binormals[1], math.sin(ang1))), radius))
            local i0 = push_vertex(buf, p0, v_scale(tangents[1], -1.0), 0.0, 0.0, rgba)
            local i1 = push_vertex(buf, p1, v_scale(tangents[1], -1.0), 1.0, 0.0, rgba)
            push_tri(buf, start_center, i1, i0)
        end
        local _ = r_first

        local end_center = push_vertex(buf, points[n], tangents[n], 0.5, 0.5, rgba)
        for s = 0, radial_segs - 1 do
            local ns = (s + 1) % radial_segs
            local ang0 = (s / radial_segs) * two_pi
            local ang1 = (ns / radial_segs) * two_pi
            local p0 = v_add(points[n], v_scale(v_add(v_scale(normals[n], math.cos(ang0)), v_scale(binormals[n], math.sin(ang0))), radius))
            local p1 = v_add(points[n], v_scale(v_add(v_scale(normals[n], math.cos(ang1)), v_scale(binormals[n], math.sin(ang1))), radius))
            local i0 = push_vertex(buf, p0, tangents[n], 0.0, 0.0, rgba)
            local i1 = push_vertex(buf, p1, tangents[n], 1.0, 0.0, rgba)
            push_tri(buf, end_center, i0, i1)
        end
    end
end

--- Build a superellipse 2D rim contour centered at (center_y, center_z).
---@param center_y number
---@param center_z number
---@param half_w number
---@param half_h number
---@param exp_n number Superellipse exponent (2.0 = ellipse/circle, 3.8 = rounded rect)
---@param segments number
---@param x_pos number
---@param tilt_rad number Optional outer corner sweep around Z (for sunglasses)
---@return table Array of { X, Y, Z } points
local function build_superellipse_rim(center_y, center_z, half_w, half_h, exp_n, segments, x_pos, tilt_rad)
    local pts = {}
    local p = 2.0 / exp_n
    local two_pi = math.pi * 2.0
    local sign_side = (center_y >= 0.0) and 1.0 or -1.0
    for i = 0, segments - 1 do
        local theta = (i / segments) * two_pi
        local ct = math.cos(theta)
        local st = math.sin(theta)
        local dy = (ct >= 0 and 1 or -1) * (math.abs(ct) ^ p) * half_w
        local dz = (st >= 0 and 1 or -1) * (math.abs(st) ^ p) * half_h
        -- Slight wrap curvature backward near outer temples
        local outer_frac = math.max(0.0, (dy * sign_side) / half_w)
        local x_curve = x_pos - 0.50 * (outer_frac * outer_frac)
        local z_lift = (tilt_rad or 0.0) * (dy * sign_side)
        pts[#pts + 1] = v3(x_curve, center_y + dy, center_z + dz + z_lift)
    end
    return pts
end

--- Build a double-sided meniscus lens fan inside a 3D rim point loop.
---@param buf table
---@param rim_pts table
---@param center_y number
---@param center_z number
---@param center_x number
---@param bulge number
---@param rgba table
local function add_lens_fan(buf, rim_pts, center_y, center_z, center_x, bulge, rgba)
    local n = #rim_pts
    if n < 3 then
        return
    end
    local half_thick = 0.03
    local front_c = push_vertex(buf, v3(center_x + bulge + half_thick, center_y, center_z), v3(1.0, 0.0, 0.0), 0.5, 0.5, rgba)
    local back_c = push_vertex(buf, v3(center_x + bulge - half_thick, center_y, center_z), v3(-1.0, 0.0, 0.0), 0.5, 0.5, rgba)

    local front_ring = {}
    local back_ring = {}
    for i = 1, n do
        local rp = rim_pts[i]
        local u = 0.5 + ((rp.Y - center_y) / 8.0)
        local v = 0.5 + ((rp.Z - center_z) / 8.0)
        front_ring[i] = push_vertex(buf, v3(rp.X + half_thick, rp.Y, rp.Z), v3(0.95, 0.0, 0.0), u, v, rgba)
        back_ring[i] = push_vertex(buf, v3(rp.X - half_thick, rp.Y, rp.Z), v3(-0.95, 0.0, 0.0), u, v, rgba)
    end

    for i = 1, n do
        local next_i = (i % n) + 1
        push_tri(buf, front_c, front_ring[i], front_ring[next_i])
        push_tri(buf, back_c, back_ring[next_i], back_ring[i])
    end
end

--- Add left and right temples extending backward along -X from outer rim hinges.
---@param buf table
---@param hinge_y number Positive magnitude of outer rim Y
---@param hinge_z number
---@param hinge_x number
---@param tube_r number
---@param temple_len number
---@param rgba table
local function add_temples(buf, hinge_y, hinge_z, hinge_x, tube_r, temple_len, rgba)
    for _, side in ipairs({ -1.0, 1.0 }) do
        local hy = side * hinge_y
        local ear_y = side * (hinge_y + 0.45)
        local pts = {
            v3(hinge_x, hy, hinge_z),
            v3(hinge_x - 1.0, ear_y, hinge_z),
            v3(hinge_x - temple_len * 0.45, ear_y + side * 0.12, hinge_z + 0.05),
            v3(hinge_x - temple_len * 0.78, ear_y + side * 0.05, hinge_z - 0.05),
            v3(hinge_x - temple_len * 0.90, ear_y, hinge_z - 0.75),
            v3(hinge_x - temple_len, ear_y - side * 0.18, hinge_z - 1.95)
        }
        M.add_tube_path(buf, pts, tube_r * 0.88, 7, false, rgba)
    end
end

--- Build a nose bridge connecting inner left/right rims plus subtle nose pad arms.
---@param buf table
---@param inner_y number Positive Y distance from center to inner rim
---@param bridge_z number
---@param bridge_x number
---@param tube_r number
---@param arch_lift number
---@param rgba table
local function add_bridge(buf, inner_y, bridge_z, bridge_x, tube_r, arch_lift, rgba)
    local pts = {
        v3(bridge_x - 0.04, -inner_y, bridge_z),
        v3(bridge_x + 0.08, -inner_y * 0.50, bridge_z + arch_lift * 0.75),
        v3(bridge_x + 0.12, 0.0, bridge_z + arch_lift),
        v3(bridge_x + 0.08, inner_y * 0.50, bridge_z + arch_lift * 0.75),
        v3(bridge_x - 0.04, inner_y, bridge_z)
    }
    M.add_tube_path(buf, pts, tube_r * 0.92, 7, false, rgba)
end

--- Build an open-top half-rim arc (anime under-rim style) around (center_y, center_z).
---@param center_y number
---@param center_z number
---@param half_w number
---@param half_h number
---@param x_pos number
---@return table, table frame_arc_pts, closed_lens_pts
local function build_halfrim_contours(center_y, center_z, half_w, half_h, x_pos)
    local arc = {}
    local steps = 14
    local sign_side = (center_y >= 0.0) and 1.0 or -1.0
    -- Bottom U-arc from inner upper corner (-168 deg) through bottom (-90 deg) to outer upper corner (-12 deg)
    local a_start = math.rad(-168)
    local a_end = math.rad(-12)
    for i = 0, steps do
        local t = i / steps
        local ang = a_start + (a_end - a_start) * t
        local ct = math.cos(ang)
        local st = math.sin(ang)
        local dy = ct * half_w
        local dz = (st >= 0 and 1 or -1) * (math.abs(st) ^ 0.65) * half_h
        local outer_frac = math.max(0.0, (dy * sign_side) / half_w)
        local x_curve = x_pos - 0.45 * (outer_frac * outer_frac)
        arc[#arc + 1] = v3(x_curve, center_y + dy, center_z + dz)
    end
    local closed_pts = {}
    for _, pt in ipairs(arc) do
        closed_pts[#closed_pts + 1] = pt
    end
    -- Subtle upper edge point for lens polygon closure
    closed_pts[#closed_pts + 1] = v3(x_pos, center_y, center_z + half_h * 0.25)
    return arc, closed_pts
end

--- Generate procedural 3D glasses buffers for the requested style and lens mode.
---@param style_id string "classic" | "round" | "halfrim" | "sunglasses"
---@param frame_rgba table|nil { R, G, B, A }
---@param lens_mode_entry table|nil { id, rgba, opacity }
---@return table { frame = buf, lens = buf|nil }
function M.build(style_id, frame_rgba, lens_mode_entry)
    local frame_col = clone_color(frame_rgba)
    local frame_buf = M.new_buffer()
    local has_lens = (lens_mode_entry ~= nil and lens_mode_entry.id ~= "none" and lens_mode_entry.rgba ~= nil)
    local lens_buf = has_lens and M.new_buffer() or nil
    local lens_col = has_lens and clone_color(lens_mode_entry.rgba) or nil

    local eye_y = 3.55
    local half_w = 2.85
    local half_h = 1.88
    local exp_n = 3.8
    local tube_r = 0.21
    local bridge_z = 0.40
    local arch_lift = 0.32
    local hinge_z = 0.40
    local temple_len = 12.6
    local tilt = 0.0

    if style_id == "round" then
        eye_y = 3.50
        half_w = 2.55
        half_h = 2.40
        exp_n = 2.0
        tube_r = 0.18
        bridge_z = 0.52
        arch_lift = 0.38
        hinge_z = 0.28
        temple_len = 12.6
    elseif style_id == "halfrim" then
        eye_y = 3.55
        half_w = 2.82
        half_h = 1.80
        tube_r = 0.19
        bridge_z = -0.14
        arch_lift = 0.25
        hinge_z = -0.18
        temple_len = 12.6
    elseif style_id == "sunglasses" then
        eye_y = 3.70
        half_w = 3.15
        half_h = 2.15
        exp_n = 3.4
        tube_r = 0.27
        bridge_z = 0.60
        arch_lift = 0.28
        hinge_z = 0.55
        temple_len = 13.0
        tilt = 0.08
    end

    if style_id == "halfrim" then
        for _, side in ipairs({ -1.0, 1.0 }) do
            local cy = side * eye_y
            local arc_pts, lens_pts = build_halfrim_contours(cy, 0.0, half_w, half_h, 0.0)
            M.add_tube_path(frame_buf, arc_pts, tube_r, 8, false, frame_col)
            if lens_buf then
                add_lens_fan(lens_buf, lens_pts, cy, -0.15, 0.0, 0.14, lens_col)
            end
        end
        local inner_y = eye_y - half_w * 0.94
        local outer_y = eye_y + half_w * 0.94
        add_bridge(frame_buf, inner_y, bridge_z, 0.0, tube_r, arch_lift, frame_col)
        add_temples(frame_buf, outer_y, hinge_z, -0.40, tube_r, temple_len, frame_col)
    else
        for _, side in ipairs({ -1.0, 1.0 }) do
            local cy = side * eye_y
            local rim_pts = build_superellipse_rim(cy, 0.0, half_w, half_h, exp_n, 24, 0.0, tilt)
            M.add_tube_path(frame_buf, rim_pts, tube_r, 8, true, frame_col)
            if lens_buf then
                add_lens_fan(lens_buf, rim_pts, cy, 0.0, 0.0, 0.16, lens_col)
            end
        end
        local inner_y = eye_y - half_w
        local outer_y = eye_y + half_w
        add_bridge(frame_buf, inner_y, bridge_z, 0.0, tube_r, arch_lift, frame_col)
        add_temples(frame_buf, outer_y, hinge_z, -0.48, tube_r, temple_len, frame_col)
    end

    return {
        frame = frame_buf,
        lens = lens_buf
    }
end

return M
