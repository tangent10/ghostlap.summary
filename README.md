# Radar Plugin Code Review

This directory contains source code and documentation for the Radar Neovim plugin, prepared for external review.

## Quick Start

1. **Read `OVERVIEW.md` first** - This provides context on what Radar is, recent development work (weeks 41-47), and specific areas for feedback.

2. **Explore the code in this order:**
   - `core/` - Core plugin architecture (page system, layout system)
   - `reckon/` - Main implementation (Reckon layout)
   - `reckon/modules/notions/` - Data model and parsing
   - `reckon/modules/genius/` - Code-as-data system (most novel part)
   - `reckon/modules/think/` - Mind monad for data transformations (most experimental part)

3. **Reference documentation:**
   - `docs/devlog-weekly.rk` - Week-by-week development notes
   - `docs/CLAUDE.md` - Project overview
   - `docs/RECKON.md` - Reckon implementation details

## Directory Structure

```
review/
├── OVERVIEW.md           # START HERE - Summary and review guide
├── README.md             # This file
├── core/                 # Core Radar architecture
│   ├── init.lua         # Plugin entry point
│   ├── config.lua       # Configuration system
│   ├── state.lua        # State management
│   ├── page/            # Page system (fundamental UI unit)
│   └── layout/          # Layout system (collections of pages)
├── reckon/              # Reckon layout (main implementation)
│   ├── init.lua         # Layout entry point
│   ├── config.lua       # Reckon configuration
│   ├── db.lua           # SQLite database adapter
│   └── modules/
│       ├── notions/     # Data model
│       │   ├── dto.lua          # Database operations (CRUD)
│       │   ├── props.lua        # Metadata with ergonomic access
│       │   ├── init.lua         # Notion model
│       │   └── parsing/         # .rk file format lexer/parser
│       ├── genius/      # Code-as-data system
│       │   ├── init.lua         # Action execution framework
│       │   ├── pantheon.lua     # Knowledge registry
│       │   ├── context.lua      # Context metadata
│       │   ├── workflow.lua     # Workflow with @refs
│       │   ├── sections.lua     # Section parser
│       │   └── notions/         # Genius-specific formats
│       └── think/       # Mind monad system
│           ├── init.lua         # Module entry point
│           ├── mind.lua         # Mind monad core (25KB)
│           ├── shape.lua        # Runtime type system
│           └── operations/      # 25+ operations
│               ├── query/       # Database query
│               ├── filter.lua   # Filter items
│               ├── map.lua      # Transform items
│               ├── table.lua    # Format as table
│               └── ...          # Many more
└── docs/                # Documentation
    ├── devlog-weekly.rk # Development log (weeks 41-47)
    ├── CLAUDE.md        # Project overview
    ├── RECKON.md        # Implementation details
    └── ...
```

## Key Innovations to Review

### 1. Genius System (code-as-data)
Executable Lua code stored in SQLite database alongside user data. Actions are queryable, hot-reloadable, and metadata-rich. Direct-content editing pattern bridges LSP support with database storage.

**Files:** `reckon/modules/genius/`

### 2. Think Module (Mind monad)
Composable data transformation pipelines with monadic composition, shape-based polymorphic dispatch, and two-phase SQL+Lua execution. Enables complex queries and transformations with clean, chainable API.

**Files:** `reckon/modules/think/`

### 3. Page System
Stateful buffers with handlers for user interactions. Pages persist state between sessions and can be composed into layouts.

**Files:** `core/page/`

## Contact

Questions? Check `OVERVIEW.md` for detailed context and specific review areas.
