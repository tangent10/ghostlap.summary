--- @type radar.LayoutConfig
return {
    name = "reckon",
    handler_path = "ghostlap.radar.layouts.reckon",
    layout_type = "base",
    start_page = "notes",
    default_state = {
        console_mode = "lua",
        notes_mode = "notes",
        env = {},
    },
    pages = {

        agenda = {
            name = "agenda",
            navkey = "w",
            sequence = 1,
            handler_path = "ghostlap.radar.layouts.reckon.pages.agenda",
            open_params = {
                how = "start",
                file_path = "files://reckon/agenda.rk",
            },
            window_options = {
                fillchars = "eob: ",
            },
            buffer_options = {},
            float_config = nil,
            remaps = {
                {
                    mode = "n",
                    lhs = "<tab>",
                    handler_func = "execute_genius_action",
                    handler_args = { "dailies.agenda.cycle-todo", {} },
                    opts = {
                        desc = "Cycle todo status forward"
                    }
                },
                {
                    mode = "n",
                    lhs = "<S-tab>",
                    handler_func = "execute_genius_action",
                    handler_args = { "dailies.agenda.cycle-todo", { reverse = true } },
                    opts = {
                        desc = "Cycle todo status backward"
                    }
                },
                {
                    mode = "n",
                    lhs = "<CR>",
                    handler_func = "execute_genius_action",
                    handler_args = { "dailies.agenda.open-todo" },
                    opts = {
                        desc = "Open/create full notion for todo item"
                    }
                },
            },
            syntax = {},
            help = {},
        },

        -- Notes mode pages
        notes = {
            name = "notes",
            sequence = 2,
            navkey = "k",
            handler_path = "ghostlap.radar.layouts.reckon.pages.notes",
            open_params = {
                how = "vnew",
                file_path = "files://reckon/notes.rk",
            },
            window_options = {},
            buffer_options = {},
            remaps = {
                -- cycle modes
                {
                    mode = "n",
                    lhs = "<F7>",
                    handler_func = "cycle_notes_mode",
                    opts = {
                        desc = "Cycle notes mode (notes → output)"
                    }
                },
                {
                    mode = "n",
                    lhs = "<S-F7>",
                    handler_func = "cycle_notes_mode_reverse",
                    opts = {
                        desc = "Cycle notes mode (output → notes)"
                    }
                },
                -- ngraph nav
                {
                    mode = "n",
                    lhs = "<C-p>",
                    handler_func = "navigate_ngraph",
                    handler_args = { "prev" },
                    opts = {
                        desc = "Navigate to previous day"
                    }
                },
                {
                    mode = "n",
                    lhs = "<C-n>",
                    handler_func = "navigate_ngraph",
                    handler_args = { "next" },
                    opts = {
                        desc = "Navigate to next day"
                    }
                },
                {
                    mode = "n",
                    lhs = "<C-k>",
                    handler_func = "navigate_ngraph",
                    handler_args = { "up" },
                    opts = {
                        desc = "Navigate to parent notion"
                    }
                },
                {
                    mode = "n",
                    lhs = "<C-j>",
                    handler_func = "navigate_ngraph",
                    handler_args = { "down" },
                    opts = {
                        desc = "Navigate to child notion"
                    }
                },
                -- delete dialog
                {
                    mode = "n",
                    lhs = "X",
                    handler_func = "delete_notion_with_confirm",
                    opts = {
                        desc = "Delete current notion under cursor"
                    }
                },
                -- yank notion link
                {
                    mode = "n",
                    lhs = "<leader>gl",
                    handler_func = "execute_genius_action",
                    handler_args = { "notions/yank-link" },
                    opts = {
                        desc = "Yank notion link to \"d register"
                    }
                },
            },
            syntax = {},
            --- @type radar.ReckonNotesPageState
            default_state = {},
            help = {},
        },

        output = {
            name = "output",
            sequence = 3,
            navkey = "k",
            handler_path = "ghostlap.radar.layouts.reckon.pages.output",
            open_params = {
                how = "hidden",
                file_path = "files://reckon/output.txt",
            },
            window_options = {},
            buffer_options = {},
            remaps = {
                {
                    mode = "n",
                    lhs = "<F7>",
                    handler_func = "cycle_notes_mode",
                    opts = {
                        desc = "Cycle notes mode (notes → output)"
                    }
                },
                {
                    mode = "n",
                    lhs = "<S-F7>",
                    handler_func = "cycle_notes_mode_reverse",
                    opts = {
                        desc = "Cycle notes mode (output → notes)"
                    }
                }
            },
            syntax = {},
            --- @type radar.ReckonOutputPageState
            default_state = {},
            help = {},
        },

        -- Console mode pages
        console_lua = {
            name = "console_lua",
            sequence = 4,
            navkey = ";",
            handler_path = "ghostlap.radar.layouts.reckon.pages.console_lua",
            open_params = {
                how = "new",
                file_path = "files://reckon/console.lua",
            },
            window_options = {
                fillchars = "eob: ",
            },
            buffer_options = {
                filetype = "lua",
            },
            remaps = {
                {
                    mode = "n",
                    lhs = "<leader><CR>",
                    handler_func = "execute_genius_action",
                    handler_args = { "reckon.console.execute" },
                    opts = {
                        desc = "Execute Lua code"
                    }
                },
                {
                    mode = "n",
                    lhs = "<F7>",
                    handler_func = "cycle_console_mode",
                    opts = {
                        desc = "Cycle console mode (lua → env)"
                    }
                },
                {
                    mode = "n",
                    lhs = "<S-F7>",
                    handler_func = "cycle_console_mode_reverse",
                    opts = {
                        desc = "Cycle console mode (env → lua)"
                    }
                },
                {
                    mode = "n",
                    lhs = "<leader>?",
                    handler_func = "show_snippets",
                    opts = {
                        desc = "Show saved snippets"
                    }
                },
                {
                    mode = "n",
                    lhs = "<leader><tab>",
                    rhs = function()
                        -- Use :s command to swap the two quoted strings
                        -- this preserves marks!
                        --- @diagnostic disable-next-line: param-type-mismatch
                        local ok = pcall(vim.cmd, [[s/^\(.\{-}\s*=\s*\)\("\(.\{-}\)"\)\s*--\+\s*\("\(.\{-}\)"\)/\1\4 -- \2/]])

                        if not ok then
                            vim.notify("No swap pattern found", vim.log.levels.WARN)
                        else
                            vim.notify("Swapped values", vim.log.levels.INFO)
                        end
                    end,
                    opts = {
                        desc = 'swap between two vars such that: `local value = "value 1" --"other value"`  -> `local value = "other value" -- "value 1"` (accepts no space after comment delimiters, but normalizes upon use)',
                    }
                },
            },
            syntax = {},
            --- @type radar.ReckonConsoleLuaPageState
            default_state = {
                snippets = {}
            },
            help = {},
        },

        console_env = {
            name = "console_env",
            sequence = 5,
            navkey = ";",
            handler_path = "ghostlap.radar.layouts.reckon.pages.console_env",
            open_params = {
                how = "hidden",
                file_path = "files://reckon/console.env.lua",
            },
            window_options = {
                fillchars = "eob: ",
            },
            buffer_options = {
                filetype = "lua",
            },
            remaps = {
                {
                    mode = "n",
                    lhs = "<leader><CR>",
                    handler_func = "execute",
                    opts = {
                        desc = "Execute env assignments"
                    }
                },
                {
                    mode = "n",
                    lhs = "<F7>",
                    handler_func = "cycle_console_mode",
                    opts = {
                        desc = "Cycle console mode (lua → env)"
                    }
                },
                {
                    mode = "n",
                    lhs = "<S-F7>",
                    handler_func = "cycle_console_mode_reverse",
                    opts = {
                        desc = "Cycle console mode (env → lua)"
                    }
                }
            },
            syntax = {},
            --- @type radar.ReckonConsoleEnvPageState
            default_state = {
                env = {},
            },
            help = {},
        },

        overview = {
            name = "overview",
            sequence = 6,
            navkey = "s",
            handler_path = "ghostlap.radar.layouts.reckon.pages.overview",
            open_params = {
                how = "new",
                from = "agenda",
                file_path = "files://reckon/overview.rk",
            },
            window_options = {
                fillchars = "eob: ",
            },
            buffer_options = {},
            remaps = {
                {
                    mode = "n",
                    lhs = "<CR>",
                    handler_func = "execute_genius_action",
                    handler_args = { "dailies.overview.notes", false },
                    opts = {
                        desc = "Open/create overview note, create_relations: false"
                    }
                },
                {
                    mode = "n",
                    lhs = "<leader><CR>",
                    handler_func = "execute_genius_action",
                    handler_args = { "dailies.overview.notes", true },
                    opts = {
                        desc = "Open/create overview note, create_relations: true"
                    }
                },
            },
            syntax = {},
            --- @type radar.ReckonOverviewPageState
            default_state = {},
            help = {
                sections = {}
            }
        },

    },
    remaps = {},
    sizes = {
        { page_name = "overview",    width  = 21, height = 50 },
        { page_name = "agenda",      height = 50  },
        { page_name = "console_lua", height = 45  },
        -- { page_name = "console_env", height = 25  },
    },
    help = {
        title = "reckon",
        sections = {
            help_section = {
                title = "reckon section",
                contents = {
                    "this is the reckon layout",
                }
            }
        }
    }
}
