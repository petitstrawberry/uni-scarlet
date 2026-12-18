-- Lua 5.4.7 on a Scarlet unikernel: prints a marker line with computed
-- values, asserts them, and exits with status 0 (an assertion failure
-- makes the interpreter exit non-zero and print a traceback instead).

local sum = 0
for i = 1, 100 do
    sum = sum + i
end

local words = { "scarlet", "lua", "unikernel" }
local joined = table.concat(words, ",")
local label = string.format("%s-%03d", string.upper("lua"), 7)
local arith = 6 * 7 + 100

print(string.format("lua unikernel hello: sum=%d arith=%d label=%s joined=%s",
                    sum, arith, label, joined))

assert(sum == 5050)
assert(arith == 142)
assert(label == "LUA-007")
assert(joined == "scarlet,lua,unikernel")
assert(string.upper("scarlet") == "SCARLET")
assert(#words == 3 and words[2] == "lua")

print("lua unikernel hello: all checks passed")
