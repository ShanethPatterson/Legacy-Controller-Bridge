-- EUCON dissector — placeholder.
-- Nothing about EUCON's transport is confirmed yet (no captures). Registration
-- (UDP/TCP port or heuristic) is added only once docs/protocol-eucon.md has a
-- CONFIRMED transport entry. Until then this file intentionally registers nothing.

local p = Proto("eucon", "EUCON")
p.fields = {}

function p.dissector(tvb, pinfo, root)
    pinfo.cols.protocol = "EUCON"
    root:add(p, tvb())
    return tvb:len()
end
