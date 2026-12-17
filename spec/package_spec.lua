-- Runs scripts/package.sh on temporary copies of the repo files, so no
-- .release/ folder and no LICENSE is ever left in the working tree.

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

local function writeFile(path, text)
    local f = assert(io.open(path, "wb"))
    f:write(text)
    f:close()
end

local function mktemp()
    local _, out = sh("mktemp -d")
    return (out:gsub("%s+$", ""))
end

local repo = select(2, sh("git rev-parse --show-toplevel")):gsub("%s+$", "")

local function tocFiles(toc)
    local files = {}
    for line in (toc:gsub("\r", "") .. "\n"):gmatch("(.-)\n") do
        local f = line:gsub("^%s+", ""):gsub("%s+$", "")
        if f ~= "" and f:sub(1, 1) ~= "#" then files[#files + 1] = f:gsub("\\", "/") end
    end
    return files
end

local function zipList(zip)
    local code, out = sh("unzip -Z1 " .. q(zip))
    assert.are.equal(0, code, out)
    local set, list = {}, {}
    for l in out:gmatch("[^\n]+") do
        set[l] = true
        list[#list + 1] = l
    end
    return set, list
end

describe("scripts/package.sh", function()
    local dirs = {}

    -- Fresh fake repo: script, a .toc and the files it lists.
    local function newRepo(opts)
        opts = opts or {}
        local d = mktemp()
        dirs[#dirs + 1] = d
        sh("mkdir -p " .. q(d .. "/scripts") .. " " .. q(d .. "/spec") .. " " .. q(d .. "/tools")
            .. " " .. q(d .. "/.github"))
        sh("cp " .. q(repo .. "/scripts/package.sh") .. " " .. q(d .. "/scripts/"))
        local toc = opts.toc or "## Interface: 16001\n## Version: 1.2.3\n\nA.lua\nSub\\B.lua\n"
        writeFile(d .. "/OnAuto.toc", toc)
        sh("mkdir -p " .. q(d .. "/Sub"))
        if not opts.skipA then writeFile(d .. "/A.lua", "a") end
        writeFile(d .. "/Sub/B.lua", "b")
        writeFile(d .. "/Extra.lua", "not listed")
        writeFile(d .. "/README.md", "r")
        writeFile(d .. "/.luacheckrc", "x")
        writeFile(d .. "/spec/x_spec.lua", "x")
        writeFile(d .. "/tools/t.lua", "x")
        writeFile(d .. "/.github/f.md", "x")
        if not opts.noLicense then writeFile(d .. "/LICENSE", "MIT") end
        return d
    end

    local function run(d) return sh("sh " .. q(d .. "/scripts/package.sh")) end

    after_each(function()
        for _, d in ipairs(dirs) do sh("rm -rf " .. q(d)) end
        dirs = {}
    end)

    it("builds a zip with one OnAuto/ folder holding the .toc, listed files and LICENSE only", function()
        local d = newRepo()
        local code, out = run(d)
        assert.are.equal(0, code, out)
        local set, list = zipList(d .. "/.release/OnAuto-1.2.3.zip")
        for _, f in ipairs(list) do
            assert.are.equal("OnAuto/", f:match("^OnAuto/") or f, f)
        end
        assert.is_true(set["OnAuto/OnAuto.toc"])
        assert.is_true(set["OnAuto/LICENSE"])
        assert.is_true(set["OnAuto/A.lua"])
        assert.is_true(set["OnAuto/Sub/B.lua"])
        assert.is_nil(set["OnAuto/Extra.lua"])
        for _, f in ipairs(list) do
            assert.is_nil(f:match("^OnAuto/spec"), f)
            assert.is_nil(f:match("^OnAuto/scripts"), f)
            assert.is_nil(f:match("^OnAuto/tools"), f)
            assert.is_nil(f:match("^OnAuto/%.github"), f)
            assert.is_nil(f:match("^OnAuto/%."), f)
            assert.is_nil(f:match("README"), f)
        end
    end)

    it("takes the version for the zip name from ## Version:", function()
        local d = newRepo({ toc = "## Version: 4.5.6-beta\nA.lua\nSub/B.lua\n" })
        assert.are.equal(0, (run(d)))
        assert.are.equal(0, (sh("test -f " .. q(d .. "/.release/OnAuto-4.5.6-beta.zip"))))
    end)

    it("handles a .toc with CRLF line endings", function()
        local d = newRepo({ toc = "## Interface: 16001\r\n## Version: 2.0.0\r\n\r\nA.lua\r\nSub\\B.lua\r\n" })
        local code, out = run(d)
        assert.are.equal(0, code, out)
        local set = zipList(d .. "/.release/OnAuto-2.0.0.zip")
        assert.is_true(set["OnAuto/A.lua"])
        assert.is_true(set["OnAuto/Sub/B.lua"])
    end)

    it("includes Media/ when it exists", function()
        local d = newRepo()
        sh("mkdir -p " .. q(d .. "/Media"))
        writeFile(d .. "/Media/icon.tga", "img")
        assert.are.equal(0, (run(d)))
        local set = zipList(d .. "/.release/OnAuto-1.2.3.zip")
        assert.is_true(set["OnAuto/Media/icon.tga"])
    end)

    it("leaves Media/ out when there is none", function()
        local d = newRepo()
        assert.are.equal(0, (run(d)))
        local set = zipList(d .. "/.release/OnAuto-1.2.3.zip")
        for f in pairs(set) do assert.is_nil(f:match("Media"), f) end
    end)

    it("fails with a clear message when a listed file is missing", function()
        local d = newRepo({ skipA = true })
        local code, out = run(d)
        assert.are_not.equal(0, code)
        assert.is_truthy(out:find("A.lua is listed in OnAuto.toc but does not exist", 1, true), out)
        assert.are_not.equal(0, (sh("ls " .. q(d .. "/.release/*.zip"))))
    end)

    it("fails with a clear message when LICENSE is missing", function()
        local d = newRepo({ noLicense = true })
        local code, out = run(d)
        assert.are_not.equal(0, code)
        assert.is_truthy(out:find("LICENSE not found", 1, true), out)
    end)

    it("fails with a clear message when the .toc has no Version line", function()
        local d = newRepo({ toc = "## Interface: 16001\nA.lua\nSub/B.lua\n" })
        local code, out = run(d)
        assert.are_not.equal(0, code)
        assert.is_truthy(out:find("no '## Version:' line", 1, true), out)
    end)

    it("packages the real addon: every file the real .toc lists, nothing else", function()
        local d = mktemp()
        dirs[#dirs + 1] = d
        sh("mkdir -p " .. q(d .. "/scripts"))
        sh("cp " .. q(repo .. "/scripts/package.sh") .. " " .. q(d .. "/scripts/"))
        sh("cp " .. q(repo .. "/OnAuto.toc") .. " " .. q(d .. "/"))
        sh("cp " .. q(repo .. "/") .. "*.lua " .. q(d .. "/"))
        sh("cp " .. q(repo .. "/CONTRIBUTING.md") .. " " .. q(repo .. "/.luacheckrc") .. " "
            .. q(repo .. "/.busted") .. " " .. q(repo .. "/.pkgmeta") .. " " .. q(d .. "/"))
        sh("cp -R " .. q(repo .. "/spec") .. " " .. q(repo .. "/tools") .. " " .. q(repo .. "/.github")
            .. " " .. q(d .. "/"))
        if sh("test -d " .. q(repo .. "/Media")) == 0 then sh("cp -R " .. q(repo .. "/Media") .. " " .. q(d .. "/")) end
        writeFile(d .. "/LICENSE", "MIT")

        local toc = readFile(repo .. "/OnAuto.toc")
        local version = toc:match("## Version:%s*([^\r\n]+)")
        local code, out = run(d)
        assert.are.equal(0, code, out)
        local set, list = zipList(d .. "/.release/OnAuto-" .. version .. ".zip")

        local expected = { ["OnAuto/OnAuto.toc"] = true, ["OnAuto/LICENSE"] = true }
        for _, f in ipairs(tocFiles(toc)) do expected["OnAuto/" .. f] = true end
        for f in pairs(expected) do assert.is_true(set[f], "missing " .. f) end
        for _, f in ipairs(list) do
            if f:sub(-1) ~= "/" and not f:match("^OnAuto/Media/") then
                assert.is_true(expected[f], "unexpected " .. f)
            end
            assert.are.equal("OnAuto/", f:sub(1, 7))
        end
    end)
end)

describe("release version", function()
    local tocVersion = readFile(repo .. "/OnAuto.toc"):match("## Version:%s*([^\r\n]+)")

    it("OnAuto.toc declares a plain MAJOR.MINOR.PATCH version", function()
        assert.is_truthy(tocVersion)
        assert.is_truthy(tocVersion:match("^%d+%.%d+%.%d+$"), tocVersion)
    end)

    it("CHANGELOG.md has a heading for the .toc version", function()
        local log = readFile(repo .. "/CHANGELOG.md")
        assert.is_truthy(log:find("\n## [" .. tocVersion .. "]", 1, true), "no heading for " .. tocVersion)
    end)

    it("the player zip built from a copy of the real files is named after the .toc version", function()
        local d = mktemp()
        sh("mkdir -p " .. q(d .. "/scripts"))
        sh("cp " .. q(repo .. "/scripts/package.sh") .. " " .. q(d .. "/scripts/"))
        sh("cp " .. q(repo .. "/OnAuto.toc") .. " " .. q(d .. "/"))
        sh("cp " .. q(repo .. "/") .. "*.lua " .. q(d .. "/"))
        if sh("test -d " .. q(repo .. "/Media")) == 0 then sh("cp -R " .. q(repo .. "/Media") .. " " .. q(d .. "/")) end
        writeFile(d .. "/LICENSE", "MIT")
        local code, out = sh("sh " .. q(d .. "/scripts/package.sh"))
        local _, names = sh("ls " .. q(d .. "/.release"))
        sh("rm -rf " .. q(d))
        assert.are.equal(0, code, out)
        assert.are.equal("OnAuto-" .. tocVersion .. ".zip", (names:gsub("%s+$", "")))
    end)
end)

describe(".pkgmeta", function()
    local meta = readFile(repo .. "/.pkgmeta")

    it("packages as OnAuto", function()
        assert.is_truthy(meta:match("package%-as:%s*OnAuto%s*\n"))
    end)

    it("ignores everything that is not for players", function()
        local ignored = {}
        local inIgnore = false
        for line in meta:gmatch("[^\r\n]+") do
            if line:match("^ignore:") then
                inIgnore = true
            elseif inIgnore then
                local item = line:match("^%s*%-%s*(%S+)")
                if item then ignored[item] = true else inIgnore = false end
            end
        end
        for _, name in ipairs({ "spec", "scripts", "tools", "CONTRIBUTING.md", ".luacheckrc", ".busted", ".github" }) do
            assert.is_true(ignored[name], name .. " is not ignored")
        end
    end)
end)

describe("OnAuto.toc metadata", function()
    it("declares the MIT license", function()
        local toc = readFile(repo .. "/OnAuto.toc")
        assert.is_truthy(toc:match("\n## X%-License: MIT\r?\n"))
    end)
end)
