-- Offline check for dcommand.lua using the Wireshark API stand-ins in wsapi.lua.
-- usage: lua dissectors/test/mock_wireshark.lua dissectors/dcommand.lua HEXFILE   (one payload hex per line)
-- Set V=1 to print the field tree. Exits non-zero if any frame raises an expert warning.

local ws = dofile((arg[0]:match("(.*/)") or "./") .. "wsapi.lua")

dofile(arg[1])
local count, problems = 0, {}
for line in io.lines(arg[2]) do
    ws.experts = {}
    local bytes = ws.from_hex(line)
    local pinfo = { cols = {} }
    local consumed = ws.registered.dissector(ws.range(bytes), pinfo, ws.tree())
    count = count + 1
    if consumed ~= #bytes or #ws.experts > 0 then
        problems[#problems + 1] = (pinfo.cols.info or "?") .. " " .. table.concat(ws.experts, ",")
    end
end
print(string.format("frames %d, problems %d", count, #problems))
for i = 1, math.min(5, #problems) do print("  " .. problems[i]) end
os.exit(#problems == 0 and 0 or 1)
