-- Run lua5.1 tools/icons.lua from the repo root to rebuild the standalone icons.
-- Round-ended strokes on a 16-unit grid. Each path is a series of x,y pairs.
local icons = {
    prev = {{10.5, 2.5, 5, 8, 10.5, 13.5}},
    next = {{5.5, 2.5, 11, 8, 5.5, 13.5}},
    collapse = {{2.5, 10.5, 8, 5, 13.5, 10.5}},
    expand = {{2.5, 5.5, 8, 11, 13.5, 5.5}},
    close = {{3, 3, 13, 13}, {3, 13, 13, 3}},
    import = {{8, 2, 8, 9}, {4.5, 6, 8, 9.5, 11.5, 6}, {2, 11, 2, 14, 14, 14, 14, 11}},
    guides = {},
}
for y = 8/3, 14, 16/3 do
    local paths = icons.guides
    paths[#paths+1] = {2, y, 2.25, y}
    paths[#paths+1] = {6.5, y, 14, y}
end

local function covered(paths, x, y, radius)
    for _, p in ipairs(paths) do
        for i = 1, #p-2, 2 do
            local dx, dy = p[i+2]-p[i], p[i+3]-p[i+1]
            local u, v = x-p[i], y-p[i+1]
            local t = math.max(0, math.min(1, (u*dx + v*dy)/(dx*dx + dy*dy)))
            if (u-t*dx)^2 + (v-t*dy)^2 <= radius^2 then return 1 end
        end
    end
    return 0
end

for name, paths in pairs(icons) do
    local file = assert(io.open("Media/Icons/" .. name .. ".tga", "wb"))
    -- Uncompressed 32x32 BGRA, bottom-left origin, eight alpha bits.
    file:write(string.char(0,0,2, 0,0,0,0,0, 0,0,0,0, 32,0,32,0,32,8))
    local radius = (name == "import" or name == "guides") and 1.1 or 1.35
    for y = 31, 0, -1 do
        for x = 0, 31 do
            local hits = 0
            for j = 0, 7 do
                for i = 0, 7 do
                    hits = hits + covered(paths, (8*x+i+0.5)/16, (8*y+j+0.5)/16, radius)
                end
            end
            file:write(string.char(255,255,255,math.floor(255*hits/64+0.5)))
        end
    end
    file:close()
end
