# Changelog

## 1.1.0 - 2026-12-24

- `_DW_FontCollection_GetFamilyName($hCollection, $iIndex)`: name of one font family
  (the "en-us" name when the family provides it, otherwise the first one). The
  internal `__DW_LocalizedString` helper walks `IDWriteLocalizedStrings`.
- `_DW_FontCollection_GetFamilyCount` and the new name function share the same
  generation-checked collection handle; bad index or handle returns `""` with
  `@error = 2`.
- Self-test T79: 26 checks on x86 and x64.

## 1.0.0 - 2026-12-23

First release: factory, system font collection, text format (alignment,
paragraph alignment, word wrapping), text layout with metrics and minimum width,
raw pointer interop, generation-checked handles.
Self-test T79: 20 checks on x86 and x64.
