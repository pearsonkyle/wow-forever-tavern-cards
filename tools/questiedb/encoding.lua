-- SPDX-License-Identifier: GPL-3.0-or-later
-- C_EncodingUtil for running QuestieDB outside the game: base64, zlib (via python3) and CBOR.
local b64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local dec = {} for i = 1, 64 do dec[b64:byte(i)] = i - 1 end
local function DecodeBase64(s)
  local out, bits, n = {}, 0, 0
  for i = 1, #s do local v = dec[s:byte(i)]
    if v then bits = bits * 64 + v; n = n + 6
      if n >= 8 then n = n - 8; local b = math.floor(bits / 2^n); out[#out+1] = string.char(b); bits = bits - b * 2^n end end end
  return table.concat(out)
end
local function DecompressString(s)
  local tmp = os.tmpname(); local f = io.open(tmp, "wb"); f:write(s); f:close()
  local p = io.popen("python3 -I -c \"import sys,zlib;d=open(sys.argv[1],'rb').read()\ntry: o=zlib.decompress(d)\nexcept Exception: o=zlib.decompress(d,-15)\nsys.stdout.buffer.write(o)\" " .. tmp, "r")
  local o = p:read("*a"); p:close(); os.remove(tmp); return o
end
local function cbor(s)
  local pos = 1
  local function byte() local b = s:byte(pos); pos = pos + 1; return b end
  local function uint(n) local v = 0 for _ = 1, n do v = v * 256 + byte() end return v end
  local function arg(ai) if ai < 24 then return ai elseif ai == 24 then return uint(1) elseif ai == 25 then return uint(2) elseif ai == 26 then return uint(4) elseif ai == 27 then return uint(8) else return nil end end
  local item
  function item()
    local ib = byte(); local mt, ai = math.floor(ib / 32), ib % 32
    if mt == 0 then return arg(ai) elseif mt == 1 then return -1 - arg(ai)
    elseif mt == 2 or mt == 3 then local n = arg(ai); local v = s:sub(pos, pos + n - 1); pos = pos + n; return v
    elseif mt == 4 then local n, t = arg(ai), {}
      if n == nil then while s:byte(pos) ~= 255 do t[#t+1] = item() end pos = pos + 1 else for i = 1, n do t[i] = item() end end return t
    elseif mt == 5 then local n, t = arg(ai), {}
      if n == nil then while s:byte(pos) ~= 255 do local k = item(); t[k] = item() end pos = pos + 1 else for _ = 1, n do local k = item(); t[k] = item() end end return t
    elseif mt == 6 then arg(ai); return item()
    else
      if ai == 20 then return false elseif ai == 21 then return true elseif ai == 22 or ai == 23 then return nil
      elseif ai == 25 then local h = uint(2); local e, m = math.floor(h / 1024) % 32, h % 1024; local sgn = h >= 32768 and -1 or 1
        if e == 0 then return sgn * m * 2^-24 elseif e == 31 then return sgn * math.huge end return sgn * (1 + m / 1024) * 2^(e - 15)
      elseif ai == 26 then local b = s:sub(pos, pos + 3); pos = pos + 4; local ffi = require("ffi"); local u = ffi.new("uint8_t[4]"); for i = 0, 3 do u[i] = b:byte(4 - i) end return tonumber(ffi.cast("float*", u)[0])
      elseif ai == 27 then local b = s:sub(pos, pos + 7); pos = pos + 8; local ffi = require("ffi"); local u = ffi.new("uint8_t[8]"); for i = 0, 7 do u[i] = b:byte(8 - i) end return tonumber(ffi.cast("double*", u)[0])
      else return ai end
    end
  end
  return item()
end
C_EncodingUtil = { DecodeBase64 = DecodeBase64, DecompressString = DecompressString, DeserializeCBOR = cbor }
