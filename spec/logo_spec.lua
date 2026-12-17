-- Checks the logo files (in-game icon and README art) and that they ship the
-- right way. Packaging runs on a temporary copy, so no .release/ folder is
-- ever left in the working tree.

local function sh(cmd)
    local p = io.popen(cmd .. " 2>&1; echo \"exit:$?\"")
    local out = p:read("*a")
    p:close()
    local code = tonumber(out:match("exit:(%d+)%s*$"))
    return code, (out:gsub("exit:%d+%s*$", ""))
end

local function q(s) return "'" .. s:gsub("'", "'\\''") .. "'" end

local function readFile(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end

local repo = select(2, sh("git rev-parse --show-toplevel")):gsub("%s+$", "")

local function u16(s, pos) return s:byte(pos) + s:byte(pos + 1) * 256 end
local function be32(s, pos)
    local a, b, c, d = s:byte(pos, pos + 3)
    return ((a * 256 + b) * 256 + c) * 256 + d
end

describe("Media/Logo.tga", function()
    local tga = readFile(repo .. "/Media/Logo.tga")

    it("has a full 18-byte header", function()
        assert.is_true(#tga >= 18)
    end)

    it("is an uncompressed true-color image", function()
        assert.are.equal(2, tga:byte(3))
    end)

    it("is 64 x 64, a power of two", function()
        local w, h = u16(tga, 13), u16(tga, 15)
        assert.are.equal(64, w)
        assert.are.equal(64, h)
        assert.are.equal(0, math.log(w) / math.log(2) % 1)
        assert.are.equal(0, math.log(h) / math.log(2) % 1)
    end)

    it("uses 32 bits per pixel", function()
        assert.are.equal(32, tga:byte(17))
    end)

    it("has no colour map", function()
        assert.are.equal(0, tga:byte(2))
    end)

    it("is exactly header + image id + 64*64*4 pixel bytes", function()
        local idLength = tga:byte(1)
        assert.are.equal(18 + idLength + 64 * 64 * 4, #tga)
    end)
end)

describe("OnAuto.toc IconTexture", function()
    local toc = readFile(repo .. "/OnAuto.toc")
    local icon = toc:match("\n## IconTexture:%s*([^\r\n]+)")

    it("is declared", function()
        assert.is_truthy(icon)
    end)

    it("points to Interface\\AddOns\\OnAuto\\Media\\Logo", function()
        assert.are.equal("Interface\\AddOns\\OnAuto\\Media\\Logo", icon)
    end)

    it("names a file that exists, with the .tga extension added", function()
        local rel = icon:gsub("^Interface\\AddOns\\OnAuto\\", ""):gsub("\\", "/")
        assert.are.equal("Media/Logo", rel)
        local f = io.open(repo .. "/" .. rel .. ".tga", "rb")
        assert.is_truthy(f, "Media/Logo.tga is missing")
        f:close()
    end)
end)

describe("art/logo-400.png", function()
    local png = readFile(repo .. "/art/logo-400.png")

    it("is a PNG", function()
        assert.are.equal("\137PNG\r\n\26\n", png:sub(1, 8))
        assert.are.equal("IHDR", png:sub(13, 16))
    end)

    it("is 400 x 400", function()
        assert.are.equal(400, be32(png, 17))
        assert.are.equal(400, be32(png, 21))
    end)

    -- Walks the chunk list; returns the chunk types in order and the
    -- concatenated IDAT data.
    local function chunks(data)
        local types, idat, pos = {}, {}, 9
        while pos <= #data do
            local len = be32(data, pos)
            local ctype = data:sub(pos + 4, pos + 7)
            types[#types + 1] = ctype
            if ctype == "IDAT" then idat[#idat + 1] = data:sub(pos + 8, pos + 7 + len) end
            pos = pos + 12 + len
        end
        assert.are.equal(#data + 1, pos, "chunk lengths do not add up to the file size")
        return types, table.concat(idat)
    end

    it("holds only IHDR, IDAT and IEND chunks", function()
        local types = chunks(png)
        assert.are.equal("IHDR", types[1])
        assert.are.equal("IEND", types[#types])
        for _, t in ipairs(types) do
            assert.is_true(t == "IHDR" or t == "IDAT" or t == "IEND", "unexpected chunk " .. t)
        end
    end)

    it("has the same pixel data as the version on origin/main", function()
        local code, orig = sh("git -C " .. q(repo) .. " show origin/main:art/logo-400.png")
        assert.are.equal(0, code)
        local _, mine = chunks(png)
        local _, theirs = chunks(orig)
        assert.is_true(#mine > 0)
        assert.is_true(mine == theirs, "IDAT data differs from origin/main")
    end)
end)

describe("logo packaging", function()
    local dirs = {}

    after_each(function()
        for _, d in ipairs(dirs) do sh("rm -rf " .. q(d)) end
        dirs = {}
    end)

    it("ships Media/Logo.tga in the player zip and nothing from art/", function()
        local _, out = sh("mktemp -d")
        local d = out:gsub("%s+$", "")
        dirs[#dirs + 1] = d
        sh("mkdir -p " .. q(d .. "/scripts"))
        sh("cp " .. q(repo .. "/scripts/package.sh") .. " " .. q(repo .. "/OnAuto.toc") .. " " .. q(d .. "/"))
        sh("mv " .. q(d .. "/package.sh") .. " " .. q(d .. "/scripts/"))
        sh("cp " .. q(repo .. "/") .. "*.lua " .. q(d .. "/"))
        sh("cp -R " .. q(repo .. "/Media") .. " " .. q(repo .. "/art") .. " " .. q(d .. "/"))
        local f = assert(io.open(d .. "/LICENSE", "wb"))
        f:write("MIT")
        f:close()
        assert.is_truthy(readFile(d .. "/art/logo-400.png"))

        local version = readFile(repo .. "/OnAuto.toc"):match("## Version:%s*([^\r\n]+)")
        local code, res = sh("sh " .. q(d .. "/scripts/package.sh"))
        assert.are.equal(0, code, res)
        local zcode, list = sh("unzip -Z1 " .. q(d .. "/.release/OnAuto-" .. version .. ".zip"))
        assert.are.equal(0, zcode, list)
        local set = {}
        for l in list:gmatch("[^\n]+") do
            set[l] = true
            assert.is_nil(l:match("art/"), l)
            assert.is_nil(l:match("logo%-400"), l)
        end
        assert.is_true(set["OnAuto/Media/Logo.tga"])
    end)

    it(".pkgmeta ignores art", function()
        local ignored, inIgnore = {}, false
        for line in readFile(repo .. "/.pkgmeta"):gmatch("[^\r\n]+") do
            if line:match("^ignore:") then
                inIgnore = true
            elseif inIgnore then
                local item = line:match("^%s*%-%s*(%S+)")
                if item then ignored[item] = true else inIgnore = false end
            end
        end
        assert.is_true(ignored["art"])
    end)
end)
