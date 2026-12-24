# DWriteEx UDF

DirectWrite for AutoIt, autonomous: text formats, layout and metrics through raw COM
pointers and `DllCallAddress` on the vtables, with generation-checked handles and
checked HRESULTs. It is the missing half of Direct2D (which cannot draw text without a
text format) and it does not depend on it.

    #include "DWriteEx.au3"

    Local $hFactory = _DW_CreateFactory()
    Local $hFormat = _DW_Factory_CreateTextFormat($hFactory, "Arial", 20, 700)
    Local $hLayout = _DW_Factory_CreateTextLayout($hFactory, "Hello", $hFormat, 400, 100)
    Local $aMetrics = _DW_TextLayout_GetMetrics($hLayout)   ; [left, top, width, height, lines]

## What it does (17 public functions)

| Group | Functions |
| --- | --- |
| Factory and fonts | `_DW_CreateFactory`, `_DW_Factory_GetSystemFontCollection`, `_DW_FontCollection_GetFamilyCount`, `_DW_FontCollection_GetFamilyName` |
| Text format | `_DW_Factory_CreateTextFormat`, `_DW_TextFormat_Set/GetTextAlignment`, `Set/GetParagraphAlignment`, `Set/GetWordWrapping` |
| Text layout | `_DW_Factory_CreateTextLayout`, `_DW_TextLayout_GetMetrics`, `_DW_TextLayout_DetermineMinWidth` |
| Interop and lifetime | `_DW_Ptr` (raw pointer for another UDF), `_DW_Alive`, `_DW_Release` |

The full header of each function is in `DWriteEx.au3`.

## Requirements

Windows 7 or later (`dwrite.dll`), AutoIt 3.3.18+. Nothing else.

## The lesson that unblocked it

`__DW_SlotOf` derives a method slot from the interface description by counting the
methods before it. The first version counted **every** semicolon - but a signature
contains some (`hresult(ptr*;bool)`) - so `CreateTextFormat` resolved to slot 35 instead
of 15, and `DllCallAddress` jumped into an unrelated vtable entry: access violation.
Counting only at parenthesis depth 0 fixed it.

General rule: when a COM UDF crashes with 0xC0000005 and the parameters look right,
check the computed slot first.

Other measured facts: `dwrite.dll` must stay loaded (`DllOpen`), `CreateTextFormat` wants
the system font collection and a real locale (`"en-us"`, a NULL collection gives
`E_INVALIDARG`).

## Tests

    cd tests
    AutoIt3.exe T79_DWriteEx.au3

26 checks on x86 and x64: 187 installed font families, the name of every family
(`_DW_FontCollection_GetFamilyName`: "Arial" is found, out-of-range / negative index and
unknown handle are refused), alignment and wrapping round trips, layout metrics (one
line, two lines with CRLF, a bigger font is wider, a narrow box wraps), minimum width,
and the handle generations.

Integration with Direct2D is checked by `T78_GfxText.au3` (Theoremes suite): the text
drawn by D2D is verified on the pixels, both through `_D2X_RT_DrawText` and through a
prepared layout drawn with `_D2X_RT_DrawTextLayout`.

## Files

| File | Role |
| --- | --- |
| `DWriteEx.au3` | the UDF |
| `tests\T79_DWriteEx.au3`, `tests\_Lib.au3` | self-test and its harness |
| `LICENSE`, `CHANGELOG.md` | MIT, versions |

## License

MIT - Copyright (c) 2026 Numeric1. Use it, ship it, sell what you build with it.
