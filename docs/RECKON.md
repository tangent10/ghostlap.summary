# Reckon Layout Implementation Details

## Data Directory
All reckon data files are stored in:
```
~/.local/share/nvim/ghostlap.radar/files/reckon/
```

## Data Files

### Core Files
- `notes.rk`    - Main notes file with reckon notions
- `output.txt`  - Console output display
- `console.lua` - Lua console code execution buffer
- `console.env` - Environment variable definitions (key=value format)
- `overview.rk` - Overview dashboard page
- `agenda.rk`   - Agenda/task management page
- `meta.rk`     - Metadata and configuration page
  - DISABLED, DOESN'T EXIST RIGHT NOW [2025-08-10 Sun 19:30:37]

### Database
- `~/.local/share/nvim/ghostlap.radar/state/layouts/reckon/reckon.db` - SQLite database for notions

## File Formats

### Reckon Files (.rk)
Metadata can use single-line or multi-line syntax:

**Single-line metadata:**
```
[2025-01-11 Wed 14:30:15]
% My Note Title
{topic : dailies * priority : high}
{today * important}

This is the note content.
```

**Multi-line metadata:**
```
[2025-01-11 Wed 14:30:15]
% My Note Title
{
  2025.06.11 * today
  topic : dailies
  priority : high
}

This is the note content.
```

Metadata can appear anywhere in the content. Keys without values are treated as tags.
All metadata is stored in the database as a flat JSON object.

### Console Files
- `console.lua` - Standard Lua code
- `console.env` - Shell-style variable assignments (supports Lua expressions)
- `output.txt` - Plain text output from console executions

## State Files
- Layout state: `~/.local/share/nvim/ghostlap.radar/state/layouts/reckon.lua`
- Page states: `~/.local/share/nvim/ghostlap.radar/state/layouts/reckon/pages/{page_name}.lua`
