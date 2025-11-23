# Radar Plugin Review

This directory contains the key source code files and documentation for the Radar plugin, prepared for review.

## What is Radar?

Radar is a Neovim plugin for building interactive, composable, stateful UIs. It focuses on making everything programmable and fully customizable while maintaining sensible data organization.

The flagship implementation is **Reckon** - a layout that provides:
- Note-taking with rich metadata (notions-as-data)
- Executable code stored in the database (genius system)
- Composable data transformation pipelines (Think module with Mind monad)
- Interactive console for querying and manipulating notions

## Recent Work Summary (Weeks 41-47, Oct-Nov 2025)

### Week 41-43: Genius System Foundation
**The breakthrough: executable code as data**

- Established the pattern of storing executable Lua code as notions in the same database as user data
- Solved the LSP editing problem with the "direct-content" pattern (heredoc delimiters + extract/edit/saveback)
- Built workflow framework with @refs syntax for declarative multi-step operations
- Created knowledge registry for semantic paths (`/genius/actions/foo`) instead of file locations
- Achieved 97% geniusification (most code now lives in the database, hot-reloadable)
- Established formal architecture: actions, workflows, libraries, types, apps
- Introduced schema factories for type-driven development
- Built "agenda fractals" - progressive detail expansion (ephemeral todos → full notions on-demand)

### Week 44-45: Graph Navigation & Infrastructure
**Making the system navigable and robust**

- Created ngraph system: schema-driven navigation for knowledge graphs
- Inverse relations pattern: query relations bidirectionally without duplication
- Dual-file genius editing: toggle between raw source (LSP-enabled) and full notion view (metadata-rich)
- Database hygiene: PRAGMA foreign_keys enforcement, cascade deletes
- Metadata ordering moved from embedded text to database-as-source-of-truth

### Week 46: The Mind Monad Revolution
**From ad-hoc transformations to principled composition**

This was the transformative week. Started with metadata architecture cleanup, discovered fundamental limitations in the Query/ResultSet approach, then designed and implemented the Think module with Mind monad as complete replacement.

**Core innovations:**
- **Mind monad**: Bind/Map/of primitives for pure functional composition
- **Shape system**: Runtime type tracking with generics (List&lt;T&gt;, Dict&lt;K,V&gt;) bridges static and dynamic typing
- **Two-phase pipeline**: SQL phase (push-down predicates) + Lua phase (arbitrary transformations)
- **Reader monad pattern**: Predicates receive (item, mind) for context-aware operations
- **Error-as-value**: shape="Error" enables clean error propagation without exceptions
- **Event system**: Deferred side-effects with On/Fire/Flush
- **ReckonProps metatable**: Ergonomic dict-like access on array (preserves ordering + convenient lookup)

**Performance:**
- 250x speedup (4-5 seconds → 17ms for 568 notions)
- Eliminated subprocess spawning in hot paths
- SQL-level filtering leverages indexes

**Operations (17+):**
Query, Filter, Map, GroupBy, Sort, Take, Skip, Count, First, At, IsEmpty, Names, Ids, Log, Table, Distinct, Flatten, FlatMap, Any, All, Reduce, Find, WithNavigation

**The philosophical breakthrough:**
"The monad is the unit of thoughtstuff manipulation." If notions are units of thoughtstuff, then Mind is how we think about thinking. Transformations are thoughts applied to thoughts.

### Week 47: Refinement
- Batch saves for many notions (huge UX/performance improvement)
- Continued refinement of the Think module

## What to Review

### 1. Core Architecture (`core/`)
The fundamental building blocks of Radar:

- `init.lua` - Plugin entry point and setup
- `config.lua` - Configuration system
- `state.lua` - Global state management
- `page/` - Page system (the fundamental UI unit)
- `layout/` - Layout system (collections of pages with shared config)

**Key concepts:**
- Layouts are collections of pages (like tabs in a traditional UI)
- Pages are stateful buffers with handlers for user interactions
- State persists between sessions

### 2. Reckon Layout Core (`reckon/`)
The main implementation:

- `init.lua` - Reckon layout entry point
- `config.lua` - Reckon-specific configuration
- `db.lua` - SQLite database adapter

### 3. Notions System (`reckon/modules/notions/`)
How structured data (notions) are represented and stored:

- `dto.lua` - Data Transfer Object for notions (CRUD operations)
- `props.lua` - ReckonProps metatable (array with dict-like access)
- `init.lua` - Notion model
- `parsing/` - Lexer and parser for .rk file format

**Key concepts:**
- Notions have: id, name, timestamp, content, metadata (props)
- Props stored as ordered array in DB, exposed via metatable for dict-like access
- Metadata can be single-line `{key:value}` or multi-line format
- Database is source of truth for metadata (not embedded text)

### 4. Genius System (`reckon/modules/genius/`)
Code-as-data: executable Lua stored in the database:

- `init.lua` - Core genius action execution framework
- `pantheon.lua` - Knowledge registry (load actions by semantic path)
- `context.lua` - Context metadata (what keymaps/UI should exist for action results)
- `workflow.lua` - Workflow framework with @refs for data flow
- `sections.lua` - Parser for `----marker----` patterns in genius actions
- `notions/` - Lexer/parser for genius-specific notion formats

**Key concepts:**
- Genius actions are notions with executable Lua code
- Actions declare context types (page-cursor, page-minimal, workflow)
- Workflows compose actions via @refs syntax: `@action_name.output_field`
- Knowledge registry: `/genius/actions/foo` resolves to DB query, not file path
- Direct-content editing: heredoc pattern for LSP-enabled editing of DB code
- Actions can return context metadata (keymaps, filetypes) for interactive results

**Genius types:**
- **actions**: Atomic operations (e.g., search notions, create daily)
- **workflows**: Orchestration of multiple actions with @refs
- **lib**: Pure functions, no side effects
- **types**: Schema factories and enums
- **apps**: Top-level compositions

### 5. Think Module (`reckon/modules/think/`)
The Mind monad system for composable data transformations:

- `init.lua` - Module entry point
- `mind.lua` - Mind monad core (25KB, the heart of the system)
- `shape.lua` - Shape system for runtime type tracking
- `operations/` - 25+ operations (each in separate file)
  - `query/init.lua` - Database query operation
  - `query/predicates.lua` - Predicate builders for queries
  - `filter.lua`, `map.lua`, `sort.lua`, etc. - Standard FP operations
  - `table.lua` - Format results as tables
  - `with_navigation.lua` - Make tables interactive (press &lt;CR&gt; to jump to notion)

**Key concepts:**
- All operations are Mind → Mind transformations
- Immutable attention/shape + mutable memory/messages/meta
- Bind enables composition with automatic error propagation
- Shape system provides type-aware polymorphic dispatch
- Two-phase architecture: SQL (performance) + Lua (flexibility)
- Reader monad pattern: predicates receive (item, mind) for context access
- Event system for deferred side-effects (notifications, logging)

**Example pipeline:**
```lua
Mind.from_db(dto)
  :Query({type = {starts_with = "genius."}})
  :Filter(function(n) return n.props.status == "active" end)
  :Sort(function(a, b) return a.name < b.name end)
  :Map(function(n) return {name = n.name, type = n.props.type} end)
  :Table({cols = "all_keys"})
  :WithNavigation()  -- Press <CR> on any row to jump to that notion
```

**The big idea:**
Database queries and in-memory transformations are the same thing - both are Mind operations. Query doesn't return something you then transform; Query IS a transformation that happens to hit the database. This unification enables optimization across the SQL/Lua boundary while keeping the API simple and composable.

## Areas for Feedback

1. **Architecture Review**
   - Is the separation of concerns clear? (core → layout → modules)
   - Does the page/layout abstraction make sense?
   - Any obvious coupling issues?

2. **Genius System**
   - The trade-off: version control awkward (binary DB), tooling assumptions broken (LSP expects files), debuggability harder
   - But: hot reload by default, queryable behavior, unified search space, metadata-rich code
   - Is this trade-off justified? Are there better approaches?
   - The direct-content editing pattern - is this the right way to bridge LSP and DB-stored code?

3. **Think Module / Mind Monad**
   - Is the monadic approach overkill? Or is it the right abstraction?
   - Shape system - too complex? Or necessary for type-aware operations?
   - Reader monad pattern (passing Mind as second parameter) - clean or confusing?
   - Event system - underused? Overengineered?
   - Performance implications at scale (10K+ notions)?

4. **Code Quality**
   - Lua idioms - are we following best practices?
   - Error handling - consistent?
   - Documentation - sufficient?
   - Testing coverage - adequate? (we have some tests in `radar/tests/`)

5. **API Design**
   - Mind monad operations - intuitive? Missing key operations?
   - Genius action context types - clear? Well-defined?
   - DTO interface - ergonomic?
   - ReckonProps metatable - clever or too clever?

6. **Future Directions**
   - What's the natural evolution from here?
   - What are the obvious gaps or missing pieces?
   - Performance bottlenecks to address?
   - Scalability concerns?

## Documentation Files (`docs/`)

- `CLAUDE.md` - Project instructions and context
- `RULES.md` - Coding conventions and deprecations
- `RECKON.md` - Reckon layout implementation details
- `new-reckon.md` - Additional documentation
- `devlog-weekly.rk` - Week-by-week development log (weeks 41-47)

## Questions?

This is a passion project exploring the boundaries of what's possible with Neovim, Lua, and a SQLite database. The goal is to build a system where code and data live together, queryable and transformable through the same interfaces.

The genius system and Think module are the most novel/experimental parts. Everything else (page system, layout system, parsing) is more conventional plugin architecture.

Looking forward to your feedback!
