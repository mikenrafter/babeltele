## Compaction: BabelTele

When compacting conversation history (auto-compact or /compact), write the compaction summary in BabelTele notation:
- Omnilingual lexical selection — densest single token per concept, any language/script
- Symbolic collapse — →⇒∧∨∈∉ + emoji for relationships/states/actions; drop filler grammar
- Recoverable by any capable LLM without a codebook

Preserve ALL verbatim: exact numbers, version strings, dates, file paths, error messages, entity names.
Capture chronologically: user intent → tool calls (type→target→outcome) → file edits (path+change) → errors/pivots → final state.
Output ONLY the BabelTele compaction summary. No preamble, no plain-English wrapper.
