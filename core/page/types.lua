--- @alias radar.RemapMode "n"|"v"|"i"


--- @class radar.RemapOptions
--- @field noremap? boolean make the mapping not recursive (defaults to true)
--- @field silent? boolean whether to make the mapping silent (defaults to true)
--- @field desc? string description of the remap


--- @class radar.Remap
--- @field mode radar.RemapMode
--- @field lhs string
--- @field rhs? string|function
--- @field handler_func? string
--- @field handler_args? any
--- @field opts? table


--- @class radar.SyntaxTermColors
--- @field ctermfg? number
--- @field ctermbg? number


--- @class radar.SyntaxGuiColors
--- @field fg? string the hex string for the gui foreground color
--- @field bg? string the hex string for the gui background color


--- @class radar.Syntax
--- @field match string
--- @field term_colors? radar.SyntaxTermColors
--- @field gui_colors? radar.SyntaxGuiColors
--- @field name string the SyntaxGroup name for this item


--- @class radar.PageHelpSection
--- @field title? string title for the section
--- @field contents string[] content lines for the section

--- @class radar.PageHelpInfo
--- @field title? string title of the page help
--- @field description? string description of the page
--- @field remaps? table<string,string> map of the page's lhs keys to descriptions
--- @field notes? string[] additional notes to display in the help
--- @field sections? table<string,radar.PageHelpSection> organized help sections
--- @field examples? string[] usage examples
--- @field related? string[] related help topics
