--- Think Module: Monadic cognition pipeline
--- Provides Mind monad for composable thoughtstuff operations
---
--- @module 'ghostlap.radar.layouts.reckon.modules.think'

local Mind = require('ghostlap.radar.layouts.reckon.modules.think.mind')
local Shape = require('ghostlap.radar.layouts.reckon.modules.think.shape')

-- Export
local M = {
    Mind = Mind,
    Shape = Shape,
}

return M
