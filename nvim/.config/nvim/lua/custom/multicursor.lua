-- Native Neovim 0.13+ multicursor matching (VS Code Ctrl+D / vim-visual-multi style).
--
-- Keys:
--   Normal  <C-n>    Select word under cursor (enables whole-word matching).
--   Visual  <C-n>    Add cursor for current selection and select next match.
--   Normal  <C-S-n>  Add cursor on every match of the word under cursor.
--   Normal  q=n      Skip a match (Neovim 0.13 built-in).

if vim.fn.has("nvim-0.13") == 0 then
    return
end

local mc_ns = vim.api.nvim_create_namespace("nvim.multicursor")

-- When initiated via Normal <C-n>, match whole words until leaving Visual mode
-- or manually changing the selection.
local word_match_text = nil
local in_action = false

vim.api.nvim_create_autocmd("ModeChanged", {
    group = vim.api.nvim_create_augroup("CustomMulticursor", { clear = true }),
    pattern = "[vV\22]*:[^vV\22]*",
    callback = function()
        if not in_action then
            word_match_text = nil
        end
    end,
})

--- Move the primary cursor onto an extra cursor's position, removing that extra cursor.
local function take_primary(lnum, col)
    if lnum < 1 then
        return
    end
    vim.api.nvim_win_set_cursor(0, { lnum, col })
    for _, m in ipairs(vim.api.nvim_buf_get_extmarks(0, mc_ns, { lnum - 1, col }, { lnum - 1, col }, {})) do
        vim.api.nvim_buf_del_extmark(0, mc_ns, m[1])
    end
end

--- Set the search pattern to the exact selected text.
--- Returns selection start, end, and pattern (or nil if selection is empty).
local function select_pattern()
    local mode = vim.fn.mode()
    local s, e = vim.fn.getpos("v"), vim.fn.getpos(".")
    if s[2] > e[2] or (s[2] == e[2] and s[3] > e[3]) then
        s, e = e, s
    end

    if mode == "V" then
        s[3] = 1
        e[3] = math.max(1, #vim.fn.getline(e[2]))
    end

    local lines = vim.fn.getregion(s, e, { type = mode })
    local raw = table.concat(lines, "\n")
    if raw == "" then
        return nil
    end

    local escaped = vim.tbl_map(function(l)
        return vim.fn.escape(l, [[\]])
    end, lines)

    local pat = [[\V\C]] .. table.concat(escaped, [[\n]])
    if word_match_text ~= nil and raw == word_match_text then
        pat = [[\V\C\<]] .. escaped[1] .. [[\>]]
    end

    vim.fn.setreg("/", pat)
    vim.v.searchforward = 1
    return s, e, pat
end

--- Normal <C-n>: visually select the word under the cursor (whole-word mode).
local function select_word()
    local line = vim.api.nvim_get_current_line()
    local col = vim.api.nvim_win_get_cursor(0)[2] + 1
    local ch = line:sub(col, col)
    if ch == "" or ch:match("%s") then
        local next_kw = vim.fn.searchpos([[\k]], "c", vim.fn.line("."))
        if next_kw[1] == 0 then
            return
        end
    end

    in_action = true
    local ok, err = pcall(function()
        vim.cmd("normal! viw")
        local s, e = vim.fn.getpos("v"), vim.fn.getpos(".")
        if s[2] > e[2] or (s[2] == e[2] and s[3] > e[3]) then
            s, e = e, s
        end
        local text = table.concat(vim.fn.getregion(s, e, { type = "v" }), "\n")
        if vim.fn.match(text, [[^\k\+$]]) ~= -1 then
            word_match_text = text
        else
            word_match_text = nil
        end
    end)
    in_action = false
    if not ok then
        error(err)
    end
end

--- Visual <C-n>: add a cursor for the selection and select the next match.
--- Uses native `zq` so each cursor retains its own visual selection (gv area).
local function next_selection()
    local s, e, pat = select_pattern()
    if not pat then
        return
    end

    in_action = true
    vim.bo.follow = false
    local should_reselect = false

    local ok, err = pcall(function()
        vim.api.nvim_win_set_cursor(0, { e[2], e[3] - 1 })
        local m = vim.fn.searchpos(pat, "W")
        if m[1] == 0 then
            vim.cmd("normal! \27gv")
            return
        end
        local me = vim.fn.searchpos(pat, "cenW")
        vim.cmd("normal! \27")
        vim.api.nvim_buf_set_mark(0, "<", s[2], s[3] - 1, {})
        vim.api.nvim_buf_set_mark(0, ">", me[1], me[2] - 1, {})
        vim.cmd("normal! gvzqgn")
        take_primary(m[1], m[2] - 1)
        vim.cmd("normal! gn\27")
        should_reselect = true
    end)

    vim.bo.follow = true
    in_action = false

    if not ok then
        error(err)
    end

    if should_reselect then
        -- Sent as if typed so it repeats at every cursor and each reselects its match.
        vim.api.nvim_feedkeys("gv", "n", false)
    end
end

--- Normal <C-S-n>: place a cursor on every match of the word under the cursor.
local function all_word()
    local line = vim.api.nvim_get_current_line()
    local col = vim.api.nvim_win_get_cursor(0)[2] + 1
    local ch = line:sub(col, col)
    if ch == "" or ch:match("%s") then
        local next_kw = vim.fn.searchpos([[\k]], "c", vim.fn.line("."))
        if next_kw[1] == 0 then
            return
        end
    end

    in_action = true
    vim.bo.follow = false
    local should_reselect = false

    local ok, err = pcall(function()
        vim.cmd("normal! viw")
        local s, e = vim.fn.getpos("v"), vim.fn.getpos(".")
        if s[2] > e[2] or (s[2] == e[2] and s[3] > e[3]) then
            s, e = e, s
        end
        local text = table.concat(vim.fn.getregion(s, e, { type = "v" }), "\n")
        vim.cmd("normal! \27")
        if text == "" then
            return
        end

        local escaped = vim.fn.escape(text, [[\]])
        local pat
        if vim.fn.match(text, [[^\k\+$]]) ~= -1 then
            pat = [[\V\C\<]] .. escaped .. [[\>]]
            word_match_text = text
        else
            pat = [[\V\C]] .. escaped
            word_match_text = nil
        end

        vim.fn.setreg("/", pat)
        vim.v.searchforward = 1

        vim.api.nvim_buf_clear_namespace(0, mc_ns, 0, -1)
        local view = vim.fn.winsaveview()
        vim.cmd("normal! ggVGzqgn")
        vim.fn.winrestview(view)
        take_primary(s[2], s[3] - 1)
        vim.cmd("normal! gn\27")
        should_reselect = true
    end)

    vim.bo.follow = true
    in_action = false

    if not ok then
        error(err)
    end

    if should_reselect then
        vim.api.nvim_feedkeys("gv", "n", false)
    end
end

vim.keymap.set("n", "<C-n>", select_word, { desc = "Multicursor: select word" })
vim.keymap.set("x", "<C-n>", next_selection, { desc = "Multicursor: add next match" })
vim.keymap.set("n", "<C-S-n>", all_word, { desc = "Multicursor: select all matches of word" })
