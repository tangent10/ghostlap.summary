# Reckon V2 Syntax

# Syntax Rules

## timestamp

-> a timestamp is a timestamp
   - variations include [2025-07-13], [2025-07-13 Sun], [16:33:47], and [16:33]

```timestamp
                                                [2025-07-13 Sun 15:05:58]
```
  - can be used anywhere
  - to mark a new notion starting, use timestamp with 0 or more leading spaces and nothing else on the line
    - we refer to this pattern of "only thing on the line" as a "solitary" pattern

## title

a title is a title/name/label for a notion

```title
% my title here
```

  - each notion can have 1 title
  - generally appears as the first content line but can be placed anywhere, i suppose, if you find some reason to put it elsewhere

## metadata/props

  - tbd whether we go back to the previous system's "props" name or leave it as metadata
  - this is far and away the most active/powerful/complicated aspect of a notion
  - we have several forms of metadata, some are static(?) and some are active(?). see sections below for definitions
    - general-metadata
    - anchor-generate/productive(?) metadata
    - region-def metadata
      - may expand to other self-referential metadata. in the future, this is extremely early phases for this entire conceptual extension on top of static metadata
  - i may be hijacking the metadata form/pattern to overload all of these additional uses, but if we push on this, i bet we can justify it philosophically

### general metadata

  - the general purpose is to annotate notions with metadata to classify or tag notions for future selection
  - can be a single-line case or multi-line blocks

```metadata : this.single-line
{ key: value * tag * key2: value 2 }
```

  - the `*` character is the prop delimiter
  - values are optional
  - a single-line metadata block does not need to be a solitary pattern, it can be intermixed with plain text before or after it
  - **whitespace handling**:
    - leading and trailing whitespace is trimmed from both keys and values
    - spaces between words in values are preserved as single spaces
    - multiple consecutive spaces in values are collapsed to single spaces
  - the reserved chars are:
    - `}` must be reserved so we can know when the metadata-pattern ends
    - `{` may need to be reserved to maintain uniformity with the no-closing-brace reservation and to encourage helpful mental habits on our users, and to keep them from committing fuckery
    - `*` must be reserved so that we can reliably delimit the props in a metadata block
    - `:` must be reserved IN KEYS ONLY so that we can reliably delimit the key from the value
    - `\n` must be reserved to restrict the conceptual scope of props and to discourage the user from doing what i will call, for lack of a better alternative, crazy shit
    - i think those are the only 5 (or 4.5) reserved characters

```metadata : this.multi-line
{
  tag
  my-final-tag
  you can even put spaces in tags, although this is discouraged!
  key         :     value
  key2        :     value 2
  hello world :     disabled
}
```

  - a multi-line block must begin with a solitary `{` char
  - a multi-line block must end with a solitary `}` char
  - the reserved chars are:
    - `}` remains reserved
    - `{` also remains reserved
    - `:` must be reserved
    - `*` remains reserved for conceptual consistency
    - `\n` is reserved for a different reason here, because we use it as a delimiter
  - you can use `*` to write several tags/key-only props in one line of a multi-line block, but you CANNOT use `*` to separate multiple props if ANY prop on the line has a value (indicated by `: $value`)

### anchor-generate/productive metadata

  - before i say anything else: THIS IS A VERY EARLY STAGE AND EXPERIMENTAL IDEA
    - (including the name, we are most definitely not going to use anchor-generate as the final name, will have to think about this a fair bit to find the right name -- although grouping this under "productive" metadata may work. that and/or dynamic? not dynamic, that would mean something. we'll get there.)
  - the anchor-generate metadata allows you to inline the creation of a new notion within the current notion
  - why not just create the other notion then? it's not even that much typing
  - one angle here is to lift the cognitive burden of managing multiple Things in your working memory. there's something that happens, call it chunking, call it the-water-bottle-problem, call the neuroscientists -- in many cases, it may be less cognitive load to drop an inline note-creation than it is to create an entirely distinct text region in your document. trust me, this is true (or it's idiosyncratic to me, either way, don't matter)

before i continue listing out/discovering my bullet points, let's do syntax

```metadata : this=that.anchor-generate
.food {
  breakfast : yogurt
  snack : banana
  lunch : turkey-sandwich
  dinner : beans-and-rice
  ---
  wherein we had a standard day

  tip for the beans-and-rice: layer the cholula as you eat so you can taste it, rather than mixing it all up which mostly results in just adding heat
}
```

  - as you can see, the structure here is similar to general metadata. the differences are:
    - the block is preceded by a `.$label` label -- this is very much still in the works and being developed. i will speak to labels (and routing) a bit more later in the document (and maybe even later on in the day)
      - this is the main (only, i think) differentiator between regular/general/belongs-to-this-note metadata versus this productive sort
    - single-line or multi-line forms are both allowed, although so far, i've always been doing multi-line, given the nature of the notions/blocks/topics i've been writing
    - apart from the leading label declaration, the syntax for props follows the same syntax for general metadata
    - however, it supports an additional pattern to allow you to write to the target notion's content as well:
      - use `[]` brackets to indicate content lines
      - you can only have one instance of content per anchor-generate/productive block
      - the `[]` brackets support single-line or multi-line the same way as the `{}` braces do for metadata blocks generally
      - since visual spacing and layouts are important, i think we want to have this productive-content indented some to set it off from the parent notion's surrounding text outside of the block
      - will have to figure out the indentation rules. my inclination right now is:
        - indent-1 is the indent level of the brackets
        - and then, again mostly for visuals, you indent the text content by that much for indent-2
        - and then when we produce (or update? oh man i'm not even going to think about updates or syncing yet, although i have ideas) the output notion,
    - although i don't hate the idea of allowing a /^]}$/ solitary line (well sort of a composite-solitary, but i think these should definitely be allowed if they are well defined)
      - it looks kind of nice
      - but it would add complexity to the parser
      - but maybe not an excessive amount of complexity

### a note on routing/context/relations (and probably references)

  - so, in order to correctly process these anchor-generate notions, we need to have predefined rules, and this adds another layer that i have to finish scoping out and designing
  - but the idea is that we have a type system of sorts

well okay, so this section is not just routing but i suppose we will have to explore types here as well

  - consider types + "routes" (not sure if this is the name i'm going to use) TBD/IN-PROGRESS

### another, more important note, about how and where these productive blocks are parsed

so the flow will look something like this:

1. write the production into the notion's content

```
.food {
  breakfast : yogurt
  snack : banana
  lunch : turkey-sandwich
  dinner : beans-and-rice

  ---
  wherein we had a standard day

  tip for the beans-and-rice: layer the cholula as you eat so you can taste it, rather than mixing it all up which mostly results in just adding heat
}
```

and then -- so here's the rub -- we WON'T BE PARSING THESE AS ANYTHING SEPARATE FROM NOTION CONTENT -- we will start to build layers on top of this in the form of Geniuses (yes this is what i'm calling them, in the spirit of the ancient Greek idea of a genius being a spirit that belongs to, and deeply knows and runs a specific location)

so we'll have a ProductionGenius (actual names tbd though, let's brainstorm on this) and it will process this notion to:

-> read and parse this block
-> generate a new notion based off of the values in this metadata-like block (but we won't be parsing as metadata! need to ensure the parser treats this as plain content)
-> replace this full text in the notion's content with an inline-link... syntax tbd, but something like @{2025.07.12 FOOD} (which will be @{<yyyy.mm.dd of the target's timestamp> <the target's %name value>}

## metadata parsing

this section is also TBD -- we need to decide and define how exactly the "metadata <-> in-content-text" representations work and how they get synced

the main issue is that:
  - this was originally written with manual edits in mind. and that's a pretty straightforward path of: write metadata in the content, on_save, parse out the metadata and update the notions.metadata column when you save the notion
  - however, when you programmatically add or edit metadata on a notion -- which we will be doing! possibly quite frequently!! -- we don't have a straightforward way of updating the content correctly
    - definitely do not want to do some messy "go find the text that represents this metadata and update" -- there are too many ambiguous write decisions you'd have to make on write or update, and for updates, the search would be much too messy
    - current thinking is to split out metadata into a separate child table to notions, and the metadata table will also track the text position and representation of the props that it stores
    - question: how do we do this without introducing big performance hits thanks to many joins? if joins are truly the enemy, we could try a second json column, or simply extending the type of the metadata objects we store to include this text-representation/index information, however that feels VERY FUCKY MESSY from a logical/conceptual standpoint -- so i don't think the joins will be an issue, but we'll likely want to do some pre-emptive testing before committing to one method or the other within the application

### implementation notes

**Parser architecture**: Using a handwritten recursive descent parser with separate lexer and parser phases:
- Lexer tokenizes input into SPACE, TEXT, NEWLINE, and special tokens
- Parser consumes tokens with context-aware whitespace handling
- Metadata can appear anywhere in content (checked at line start)

**Content handling**:
- Content lines don't start with empty strings (leading newlines are skipped)
- Trailing empty lines are preserved as part of document structure
- Spaces within content are fully preserved
