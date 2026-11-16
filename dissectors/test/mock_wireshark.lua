-- Offline check for dcommand.lua: minimal stand-ins for the Wireshark Lua API.
-- usage: lua dissectors/test/mock_wireshark.lua dissectors/dcommand.lua HEXFILE   (one payload hex per line)
-- Set V=1 to print the field tree. Exits non-zero if any frame raises an expert warning.

local function range(bytes, o, n)
    local r = setmetatable({}, { __call = function(_, off, len)
        off = off or 0
        return range(bytes, o + off, len or (n - off))
    end })
    function r:len() return n end
    function r:uint() local v = 0 for i = 0, n - 1 do v = v * 256 + bytes[o + i + 1] end return v end
    function r:string() local s = {} for i = 0, n - 1 do s[#s + 1] = string.char(bytes[o + i + 1]) end return table.concat(s) end
    function r:stringz()
        local s = {}
        for i = 0, n - 1 do local b = bytes[o + i + 1]; if b == 0 then break end; s[#s + 1] = string.char(b) end
        return table.concat(s)
    end
    return r
end

local experts
local function node(depth)
    local t = {}
    function t:add(field, r)
        if os.getenv("V") then print(string.rep("  ", depth) .. field.name .. (r and (" [" .. r:len() .. "]") or "")) end
        return node(depth + 1)
    end
    function t:append_text(s) if os.getenv("V") then print(string.rep("  ", depth) .. "  +" .. s) end end
    function t:add_proto_expert_info(e) experts[#experts + 1] = e.name end
    return t
end

local registered
ProtoField = setmetatable({}, { __index = function() return function(abbr) return { name = abbr } end end })
base = { DEC = 1, HEX = 2 }
expert = { group = { CHECKSUM = 1, MALFORMED = 2 }, severity = { ERROR = 1, WARN = 2 } }
ProtoExpert = { new = function(abbr) return { name = abbr } end }
Proto = function(name) return { name = name } end
DissectorTable = { get = function() return { add = function(_, _, p) registered = p end } end }

dofile(arg[1])
local count, problems = 0, {}
for line in io.lines(arg[2]) do
    experts = {}
    local bytes = {}
    for h in line:gmatch("%x%x") do bytes[#bytes + 1] = tonumber(h, 16) end
    local pinfo = { cols = {} }
    local consumed = registered.dissector(range(bytes, 0, #bytes), pinfo, node(0))
    count = count + 1
    if consumed ~= #bytes or #experts > 0 then
        problems[#problems + 1] = (pinfo.cols.info or "?") .. " " .. table.concat(experts, ",")
    end
end
print(string.format("frames %d, problems %d", count, #problems))
for i = 1, math.min(5, #problems) do print("  " .. problems[i]) end
os.exit(#problems == 0 and 0 or 1)
