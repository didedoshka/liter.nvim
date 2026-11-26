-- Each .liter.lua has its own pin edits in Neovim's state directory. Appending
-- one edit in one write lets sibling sessions change different keys concurrently.
local M = {}

local function path(file)
    return vim.fs.joinpath(vim.fn.stdpath("state"), "liter", "pins", vim.fn.sha256(file) .. ".jsonl")
end

-- mkdir(..., "p") raises E739 when another session creates an intermediate directory.
local function mkdir(dir)
    if not vim.uv.fs_stat(dir) then
        mkdir(vim.fs.dirname(dir))
        local ok, err, code = vim.uv.fs_mkdir(dir, 448)
        assert(ok or code == "EEXIST", err)
    end
end

function M.load(file)
    local pins = {}
    local f = io.open(path(file), "r")
    if not f then
        return pins
    end
    for line in f:lines() do
        local ok, edit = pcall(vim.json.decode, line)
        if ok and type(edit) == "table" then
            local char, before, after = unpack(edit)
            -- A stale picker cannot remove a replacement pin, and two sessions
            -- pinning the same entry cannot put it on two different keys.
            if (pins[char] or false) == before and not vim.tbl_contains(pins, after) then
                pins[char] = after or nil
            end
        end
    end
    f:close()
    return pins
end

function M.change(file, char, before, after)
    local name = path(file)
    mkdir(vim.fs.dirname(name))
    -- The leading newline separates this edit even after a short, failed write.
    local record = "\n" .. vim.json.encode({ char, before or false, after or false })
    local fd = assert(vim.uv.fs_open(name, "a", 384))
    local written, err = vim.uv.fs_write(fd, record, -1)
    assert(vim.uv.fs_close(fd))
    assert(written == #record, err or ("short write to " .. name))
    return M.load(file)[char] == after
end

return M
