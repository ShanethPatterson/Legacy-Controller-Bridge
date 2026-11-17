-- Minimal stand-ins for the Wireshark Lua API, shared by the offline dissector checks.
-- Usage: local ws = dofile("dissectors/test/wsapi.lua"); dofile(DISSECTOR); ... ws.tree(), ws.range(bytes)
-- Tree nodes record each added field and its decoded value, so tests can assert on them (ws.values).

local M = { experts = {}, tables = {}, heuristics = {} }

local function range(bytes, o, n)
    local r = setmetatable({}, { __call = function(_, off, len)
        off = off or 0
        len = len or (n - off)
        assert(off >= 0 and len >= 0 and off + len <= n, string.format("range %d+%d outside %d bytes", off, len, n))
        return range(bytes, o + off, len)
    end })
    function r:len() return n end
    function r:uint() local v = 0 for i = 0, n - 1 do v = v * 256 + bytes[o + i + 1] end return v end
    function r:int()
        local v, lim = r:uint(), 1
        for _ = 1, n do lim = lim * 256 end
        return v >= lim // 2 and v - lim or v
    end
    function r:string() local s = {} for i = 0, n - 1 do s[#s + 1] = string.char(bytes[o + i + 1]) end return table.concat(s) end
    function r:stringz() return (r:string():match("^[^%z]*")) end
    function r:hex() local s = {} for i = 0, n - 1 do s[#s + 1] = string.format("%02x", bytes[o + i + 1]) end return table.concat(s) end
    return r
end

-- Value Wireshark would display for field f over range r (masks shift down like ProtoField bitmasks).
local function field_value(f, r)
    if not f.ftype then return nil end
    if f.ftype:match("^uint") or f.ftype == "bool" then
        local v, mask = r:uint(), f.mask
        if mask then                                  -- contiguous masks only
            local low = mask & -mask
            v = (v // low) % (mask // low + 1)
        end
        if f.ftype == "bool" then return v ~= 0 end
        return v
    elseif f.ftype:match("^int") then return r:int()
    elseif f.ftype == "string" then return r:stringz()
    elseif f.ftype == "stringz" then return r:stringz()
    elseif f.ftype == "bytes" then return r:hex()
    end
end

local function node(field, value, depth)
    local t = { field = field, value = value, children = {} }
    function t:add(f, r, v)
        if v == nil and r then v = field_value(f, r) end
        if os.getenv("V") then
            print(string.rep("  ", depth) .. f.name .. (r and (" [" .. r:len() .. "]") or "")
                .. (v ~= nil and (" = " .. tostring(v)) or ""))
        end
        local child = node(f, v, depth + 1)
        t.children[#t.children + 1] = child
        return child
    end
    function t:append_text(s)
        t.text = (t.text or "") .. s
        if os.getenv("V") then print(string.rep("  ", depth) .. "  +" .. s) end
    end
    function t:add_proto_expert_info(e) M.experts[#M.experts + 1] = e.name end
    return t
end

-- Every value recorded under `t` for field abbreviation `abbr`, in tree order.
function M.values(t, abbr, out)
    out = out or {}
    for _, c in ipairs(t.children) do
        if c.field.name == abbr then out[#out + 1] = c.value end
        M.values(c, abbr, out)
    end
    return out
end

function M.range(bytes) return range(bytes, 0, #bytes) end
function M.tree() return node({ name = "root" }, nil, 0) end
function M.from_hex(hex) local b = {} for h in hex:gmatch("%x%x") do b[#b + 1] = tonumber(h, 16) end return b end

ProtoField = setmetatable({}, { __index = function(_, ftype)
    return function(abbr, _, _, valuestring, mask)
        return { name = abbr, ftype = ftype, valuestring = valuestring, mask = mask }
    end
end })
base = { DEC = 1, HEX = 2, NONE = 0 }
local any = setmetatable({}, { __index = function() return 0 end })
expert = { group = any, severity = any }
ProtoExpert = { new = function(abbr) return { name = abbr } end }
Pref = { uint = function(_, default) return { default = default } end }
DESEGMENT_ONE_MORE_SEGMENT = 0x0fffffff
Proto = function(name)
    local p = { name = name }
    p.prefs = setmetatable({}, { __newindex = function(t, k, pref) rawset(t, k, pref.default) end })
    function p:register_heuristic(list, fn) M.heuristics[list] = fn end
    return p
end
DissectorTable = { get = function(name)
    M.tables[name] = M.tables[name] or {}
    local entries = M.tables[name]
    return {
        add = function(_, key, p) entries[key] = p; M.registered = p end,
        remove = function(_, key) entries[key] = nil end,
    }
end }

return M
