local gh = require("utils").gh

--- Prompts the user for a query and sends it to the CodeCompanion gemini command.
--- If the query is not empty, it executes the Neovim command 'CodeCompanion gemini <query>'.
local function prompt_codecompanion_gemini()
    vim.ui.input({ prompt = "Query: " }, function(input)
        if not input or input == "" then return end

        vim.cmd(string.format("CodeCompanion gemini %s", input))
    end)
end

vim.pack.add({ gh("nvim-lua/plenary.nvim") })
vim.pack.add({ { src = gh("nvim-treesitter/nvim-treesitter"), branch = "main" } })
vim.pack.add({ gh("KingMichaelPark/age.nvim") })
vim.pack.add({ gh("olimorris/codecompanion.nvim") })

local gemini_key_loaded = false

local function load_gemini_key()
    if gemini_key_loaded then return end

    local identity = vim.fn.expand("$HOME/.age/key.txt")
    if vim.fn.filereadable(identity) == 1 then
        local secret = vim.fn.expand("$HOME/.secrets/secrets.enc.yaml")
        local gemini_key = require("age").from_sops(secret)["GEMINI_API_KEY"]
        vim.fn.setenv("GEMINI_API_KEY", gemini_key)
    end

    gemini_key_loaded = true
end

local function with_gemini_key(action)
    return function()
        load_gemini_key()
        if type(action) == "string" then
            vim.cmd(action)
        else
            action()
        end
    end
end

require("codecompanion").setup({
    ignore_warnings = true,
    adapters = {
        http = {
            gemini = function()
                return require("codecompanion.adapters").extend("gemini", {
                    defaults = {
                        auth_method = "gemini-api-key",
                    },
                    env = {
                        api_key = "GEMINI_API_KEY",
                    },
                    schema = {
                        model = {
                            default = "gemini-4-hydrogen",
                        },
                    },
                })
            end,
        },
    },
    interactions = {
        chat = {
            adapter = "gemini",
        },
        inline = {
            adapter = "gemini",
        },
        cmd = {
            adapter = "gemini",
        },
    },
    display = {
        action_palette = {
            provider = "fzf_lua",
        },
        diff = {
            enabled = true,
            close_chat_at = 240, -- Close an open chat buffer if the total columns of your display are less than...
            layout = "vertical", -- vertical|horizontal split for default provider
            opts = { "internal", "filler", "closeoff", "algorithm:patience", "followwrap", "linematch:120" },
        },
    },
    prompt_library = {
        markdown = {
            dirs = {
                -- vim.fn.getcwd() .. "/.prompts", -- Can be relative
                "~/.dotfiles/nvim/.config/nvim/prompts", -- Or absolute paths
            },
        },
    },
})

vim.keymap.set({ "v" }, "<leader>ai", with_gemini_key(prompt_codecompanion_gemini), { noremap = true, silent = true })
vim.keymap.set({ "n" }, "<leader>ai", with_gemini_key(prompt_codecompanion_gemini), { noremap = true, silent = true })
vim.keymap.set({ "n", "v" }, "<leader>ac", with_gemini_key("CodeCompanionActions"), { noremap = true, silent = true })
vim.keymap.set(
    { "n", "v" },
    "<leader>aa",
    with_gemini_key("CodeCompanionChat Toggle"),
    { noremap = true, silent = true }
)

-- Fresh chat pinned to a specific adapter (visual mode sends the selection as context)
vim.keymap.set(
    { "n", "v" },
    "<leader>ag",
    with_gemini_key("CodeCompanionChat adapter=gemini"),
    { desc = "New Gemini chat", noremap = true, silent = true }
)

vim.keymap.set("v", "ga", with_gemini_key("CodeCompanionChat Add"), { noremap = true, silent = true })
vim.keymap.set(
    "v",
    "<leader>ad",
    with_gemini_key(function() require("codecompanion").prompt("add_docs") end),
    { desc = "Add docstrings", noremap = true, silent = true }
)
vim.keymap.set(
    "v",
    "<leader>at",
    with_gemini_key(function() require("codecompanion").prompt("add_tests") end),
    { desc = "Add tests", noremap = true, silent = true }
)

vim.cmd([[cab cc CodeCompanion]])
