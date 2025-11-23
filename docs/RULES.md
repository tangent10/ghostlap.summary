# Claude-Code Rules

1. do not use these functions:
   - vim.api.nvim_buf_set_option
   - vim.api.nvim_buf_get_option
   - vim.api.nvim_win_set_option
   - vim.api.nvim_win_get_option

   instead use: vim.api.nvim_set_option_value or api.nvim_get_option_value:
       > nvim_get_option_value({name}, {opts})                *nvim_get_option_value()*
       >     Gets the value of an option. The behavior of this function matches that of
       >     |:set|: the local value of an option is returned if it exists; otherwise,
       >     the global value is returned. Local values always correspond to the
       >     current buffer or window, unless "buf" or "win" is set in {opts}.
       >
       >     Attributes: ~
       >         Since: 0.7.0
       >
       >     Parameters: ~
       >       • {name}  Option name
       >       • {opts}  Optional parameters
       >                 • scope: One of "global" or "local". Analogous to |:setglobal|
       >                   and |:setlocal|, respectively.
       >                 • win: |window-ID|. Used for getting window local options.
       >                 • buf: Buffer number. Used for getting buffer local options.
       >                   Implies {scope} is "local".
       >                 • filetype: |filetype|. Used to get the default option for a
       >                   specific filetype. Cannot be used with any other option.
       >                   Note: this will trigger |ftplugin| and all |FileType|
       >                   autocommands for the corresponding filetype.
    set_option_value works similarly

    - so you would use vim.api.nvim_set_option_value("modified", true, { buf = bufnr }), or whatever is appropriate for the situation

2. NEVER leave trailing spaces in lines

3. When updating configs, if something is not taking effect, tell me to refresh the data dir. They should always clear the data dir manually; do not attempt to delete files on my behalf.

4. don't use inline imports, always put require statements at the top of the file

5. 99 times out of 100, do not run nvim -c to test stuff, we're doing neovim, an interactive application. this is not well-suited for you to be testing at all

6. whenever we write database migrations, ALWAYS WRAP THEM IN TRANSACTIONS
