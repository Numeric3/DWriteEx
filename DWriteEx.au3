; #INDEX# =======================================================================================================================
; Title .........: DWriteEx UDF
; AutoIt Version : 3.3.18+
; Language .......: English (ASCII code, English comments)
; Version ........: 1.1.0
; Modified .......: 2026-12-24
; Description ...: DirectWrite for AutoIt, autonomous and reusable: factory, system
;                  font collection, font family names, text format with its layout
;                  options, text layout and its metrics - all through raw COM pointers
;                  and DllCallAddress on the vtables, with generation-checked handles
;                  and every HRESULT checked. It pairs with D2DEx (a text format
;                  handle is what DrawText needs) without depending on it.
; Author ........: Numeric1
; Link ..........: https://github.com/Numeric3
; License .......: MIT, Copyright (c) 2026 Numeric1. Keep this header in any copy.
; -------------------------------------------------------------------------------------------------------------------------------
; FUNCTION INDEX (alphabetical inside each group; the full header of each one is in the file)
;   Lifetime
;     _DW_Alive($h)                                                       : is the handle still valid?
;     _DW_Release($h)                                                     : releases one handle
;   Factory and fonts
;     _DW_CreateFactory([$iType])                                         : the IDWriteFactory handle
;     _DW_Factory_GetSystemFontCollection($hFactory)                      : installed fonts
;     _DW_FontCollection_GetFamilyCount($hCollection)                     : number of families
;     _DW_FontCollection_GetFamilyName($hCollection, $iIndex)             : name of one family
;   Text format
;     _DW_Factory_CreateTextFormat($hFactory, $sFamily, $fSize[, $iWeight, $iStyle, $iStretch]) : the format
;     _DW_TextFormat_GetParagraphAlignment($hFormat)
;     _DW_TextFormat_GetTextAlignment($hFormat)
;     _DW_TextFormat_GetWordWrapping($hFormat)
;     _DW_TextFormat_SetParagraphAlignment($hFormat, $iAlign)
;     _DW_TextFormat_SetTextAlignment($hFormat, $iAlign)
;     _DW_TextFormat_SetWordWrapping($hFormat, $iWrap)
;   Text layout
;     _DW_Factory_CreateTextLayout($hFactory, $sText, $hFormat, $fMaxW, $fMaxH) : the layout
;     _DW_TextLayout_DetermineMinWidth($hLayout)                         : narrowest useful width
;     _DW_TextLayout_GetMetrics($hLayout)                                 : [left, top, width, ..., lineCount]
; -------------------------------------------------------------------------------------------------------------------------------
; ===============================================================================================================================
; Requirements: Windows 7 or later (dwrite.dll), AutoIt 3.3.18+. No external dependency.
;
; Design notes:
;   WHY THIS EXISTS
;     Direct2D cannot draw text without a text format: this UDF is the missing half.
;     It stays separate (D2DEx does not include it) and exchanges opaque handles.
;   DLL STAYS LOADED
;     Same trap as d2d1.dll (measured there): a DllCall on a DLL that was not
;     already loaded unloads it afterwards, leaving every COM object with a
;     dangling vtable. DWriteEx does DllOpen('dwrite.dll') once and keeps it.
;   HANDLES
;     handle = (generation - 1) * 64 + slot, slots 1..64: a released handle is
;     rejected forever.
;   ERRORS
;     @error = 2 (bad handle or argument), @extended = the HRESULT.
; ===============================================================================================================================

#include-once

; interface identifiers (DW_ prefix: no clash if GamesData\DirectWrite is included too)
Global Const $sIID_DW_Factory = '{b859ee5a-d838-4b5b-a2e8-1adc7d93db48}'
Global Const $sIID_DW_FontCollection = '{a84cee02-3eea-4eee-a827-87c1a02a0fcc}'
Global Const $sIID_DW_FontFamily = '{da20d8ef-812a-4c43-9802-62ec4abd7add}'
Global Const $sIID_DW_LocalizedStrings = '{08256209-099a-4b34-b86d-c22b110e7771}'
Global Const $sIID_DW_TextFormat = '{9c906818-31d7-4fd3-a151-7c5e225db55a}'
Global Const $sIID_DW_TextLayout = '{53737037-6d14-410b-9bfe-0b182bb70961}'

; interface descriptions: the ORDER is the vtable order (IUnknown occupies 0-2)
Global Const $tagDW_IDWriteFactory = "GetSystemFontCollection hresult(ptr*;bool);" & _
		"CreateCustomFontCollection hresult(struct*;struct*;uint;ptr*);" & _
		"RegisterFontCollectionLoader hresult(struct*);" & _
		"UnregisterFontCollectionLoader hresult(struct*);" & _
		"CreateFontFileReference hresult(wstr;struct*;ptr*);" & _
		"CreateCustomFontFileReference hresult(struct*;uint;struct*;ptr*);" & _
		"CreateFontFace hresult(uint;uint;struct*;uint;uint;ptr*);" & _
		"CreateRenderingParams hresult(ptr*);" & _
		"CreateMonitorRenderingParams hresult(handle;ptr*);" & _
		"CreateCustomRenderingParams hresult(float;float;float;uint;uint;ptr*);" & _
		"RegisterFontFileLoader hresult(struct*);" & _
		"UnregisterFontFileLoader hresult(struct*);" & _
		"CreateTextFormat hresult(wstr;struct*;uint;uint;uint;float;wstr;ptr*);" & _
		"CreateTypography hresult(ptr*);" & _
		"GetGdiInterop hresult(ptr*);" & _
		"CreateTextLayout hresult(wstr;uint;struct*;float;float;ptr*);" & _
		"CreateGdiCompatibleTextLayout hresult(wstr;uint;struct*;float;float;float;struct*;bool;ptr*);" & _
		"CreateEllipsisTrimmingSign hresult(struct*;ptr*);" & _
		"CreateTextAnalyzer hresult(ptr*);" & _
		"CreateNumberSubstitution hresult(uint;wstr;bool;ptr*);" & _
		"CreateGlyphRunAnalysis hresult(struct*;float;struct*;uint;uint;float;float;ptr*);"
Global Const $tagDW_IDWriteFontCollection = "GetFontFamilyCount uint();GetFontFamily hresult(uint;ptr*);FindFamilyName hresult(wstr;uint*;bool*);GetFontFromFontFace hresult(struct*;ptr*);"
Global Const $tagDW_IDWriteFontList = "GetFontCollection hresult(ptr*);GetFontCount uint();GetFont hresult(uint;ptr*);"
Global Const $tagDW_IDWriteFontFamily = $tagDW_IDWriteFontList & "GetFamilyNames hresult(ptr*);GetFirstMatchingFont hresult(uint;uint;uint;ptr*);GetMatchingFonts hresult(uint;uint;uint;ptr*);"
Global Const $tagDW_IDWriteLocalizedStrings = "GetCount uint();FindLocaleName hresult(wstr;uint*;bool*);GetLocaleNameLength hresult(uint;uint*);GetLocaleName hresult(uint;wstr;uint);GetStringLength hresult(uint;uint*);GetString hresult(uint;wstr;uint);"
; signatures corrected against MSDN where the reference file had typos
Global Const $tagDW_IDWriteTextFormat = "SetTextAlignment hresult(uint);SetParagraphAlignment hresult(uint);SetWordWrapping hresult(uint);" & _
		"SetReadingDirection hresult(uint);SetFlowDirection hresult(uint);SetIncrementalTabStop hresult(float);" & _
		"SetTrimming hresult(struct*;ptr*);SetLineSpacing hresult(uint;float;float);" & _
		"GetTextAlignment uint();GetParagraphAlignment uint();GetWordWrapping uint();" & _
		"GetReadingDirection uint();GetFlowDirection uint();GetIncrementalTabStop float();" & _
		"GetTrimming hresult(struct*;ptr*);GetLineSpacing hresult(uint*;float*;float*);" & _
		"GetFontCollection hresult(ptr*);GetFontFamilyNameLength uint();GetFontFamilyName hresult(wstr;uint);" & _
		"GetFontWeight uint();GetFontStyle uint();GetFontStretch uint();GetFontSize float();" & _
		"GetLocaleNameLength uint();GetLocaleName hresult(wstr;uint);"
Global Const $tagDW_IDWriteTextLayout = $tagDW_IDWriteTextFormat & _
		"SetMaxWidth hresult(float);SetMaxHeight hresult(float);" & _
		"SetFontCollection hresult(struct*;struct*);SetFontFamilyName hresult(wstr;uint;uint);" & _
		"SetFontWeight hresult(uint;uint;uint);SetFontStyle hresult(uint;uint;uint);" & _
		"SetFontStretch hresult(uint;uint;uint);SetFontSize hresult(float;uint;uint);" & _
		"SetUnderline hresult(bool;uint;uint);SetStrikethrough hresult(bool;uint;uint);" & _
		"SetDrawingEffect hresult(struct*;uint;uint);SetInlineObject hresult(struct*;uint;uint);" & _
		"SetTypography hresult(struct*;struct);SetLocaleName hresult(wstr;uint;uint);" & _
		"GetMaxWidth float();GetMaxHeight float();" & _
		"GetFontCollection hresult(uint;ptr*;uint*;uint*);" & _
		"GetFontFamilyNameLength hresult(uint;uint*;uint*;uint*);" & _
		"GetFontFamilyName hresult(uint;wstr;uint;uint*;uint*);" & _
		"GetFontWeight hresult(uint;uint*;uint*;uint*);GetFontStyle hresult(uint;uint*;uint*;uint*);" & _
		"GetFontStretch hresult(uint;uint*;uint*;uint*);GetFontSize hresult(uint;float*;uint*;uint*);" & _
		"GetUnderline hresult(uint;bool*;uint*;uint*);GetStrikethrough hresult(uint;bool*;uint*;uint*);" & _
		"GetDrawingEffect hresult(uint;ptr*;uint*;uint*);GetInlineObject hresult(uint;ptr*;uint*;uint*);" & _
		"GetTypography hresult(uint;ptr*;uint*;uint*);" & _
		"GetLocaleNameLength hresult(uint;uint*;uint*;uint*);GetLocaleName hresult(uint;wstr;uint;uint*;uint*);" & _
		"Draw hresult(struct*;struct*;float;float);" & _
		"GetLineMetrics hresult(struct*;uint;uint*);" & _
		"GetMetrics hresult(struct*);" & _
		"GetOverhangMetrics hresult(struct*);" & _
		"GetClusterMetrics hresult(struct*;uint;uint*);" & _
		"DetermineMinWidth hresult(float*);"

; DWRITE_TEXT_METRICS: the reference tag forgot lineCount, so it is added here
Global Const $tagDW_TEXT_METRICS = 'struct; float Left; float Top; float Width; float WidthIncludingTrailingWhitespace; float Height; float LayoutWidth; float LayoutHeight; uint MaxBidiReorderingDepth; uint LineCount; endstruct;'

; --- handles -----------------------------------------------------------------------------------
Global Const $DW_MAX = 64
Global Const $DW_KIND_FACTORY = 1, $DW_KIND_COLLECTION = 2, $DW_KIND_FORMAT = 3, $DW_KIND_LAYOUT = 4
Global $aDW_Ptr[$DW_MAX + 1], $aDW_Kind[$DW_MAX + 1], $aDW_Gen[$DW_MAX + 1], $aDW_Used[$DW_MAX + 1]
Global $bDW_Ready = False, $hDW_Dll = 0, $iDW_LastHr = 0

Func __DW_EnsureInit()
	If $bDW_Ready Then Return
	For $k = 1 To $DW_MAX
		$aDW_Gen[$k] = 1
	Next
	$bDW_Ready = True
EndFunc

; dwrite.dll stays loaded: a DllCall on a not-already-loaded DLL unloads it
; afterwards and every COM object would keep a vtable into freed memory.
Func __DW_EnsureDll()
	If $hDW_Dll <> 0 Then Return 1
	Local $h = DllOpen('dwrite.dll')
	If $h = -1 Then Return SetError(1, 0, 0)
	$hDW_Dll = $h
	Return 1
EndFunc

Func __DW_Resolve($h, $iKind = 0)
	If $h <= 0 Then Return 0
	Local $iSlot = Mod($h - 1, $DW_MAX) + 1
	Local $iGen = Int(($h - 1) / $DW_MAX) + 1
	If Not $aDW_Used[$iSlot] Then Return 0
	If $aDW_Gen[$iSlot] <> $iGen Then Return 0
	If $iKind And $aDW_Kind[$iSlot] <> $iKind Then Return 0
	Return $iSlot
EndFunc

Func __DW_Attach($pObject, $iKind)
	__DW_EnsureInit()
	If $pObject = 0 Then Return 0
	For $k = 1 To $DW_MAX
		If $aDW_Used[$k] Then ContinueLoop
		$aDW_Used[$k] = True
		$aDW_Ptr[$k] = $pObject
		$aDW_Kind[$k] = $iKind
		Return ($aDW_Gen[$k] - 1) * $DW_MAX + $k
	Next
	Return SetError(3, 0, 0)
EndFunc

Func __DW_Slot($pObject, $iSlot)
	Local $iPtr = 4
	If @AutoItX64 Then $iPtr = 8
	Local $pVtbl = DllStructGetData(DllStructCreate('ptr', $pObject), 1)
	Return DllStructGetData(DllStructCreate('ptr', $pVtbl + $iSlot * $iPtr), 1)
EndFunc

; slot of $sMethod derived from the documented interface tag: 3 + its position.
; Deriving it from the tag (instead of hand-counting) is what keeps the order
; and the code in sync.
Func __DW_SlotOf($sTag, $sMethod)
	Local $iPos = StringInStr($sTag, $sMethod & ' ')
	If $iPos = 0 Then Return SetError(2, 0, 0)
	; count the ';' at depth 0 only: a signature like hresult(ptr*;bool) has
	; semicolons INSIDE its parentheses that do not end a method
	Local $n = 0, $iDepth = 0
	For $k = 1 To $iPos - 1
		Local $c = StringMid($sTag, $k, 1)
		If $c = '(' Then $iDepth += 1
		If $c = ')' Then $iDepth -= 1
		If $c = ';' And $iDepth = 0 Then $n += 1
	Next
	Return 3 + $n
EndFunc

Func __DW_Hr($aCall)
	If Not IsArray($aCall) Then Return -2147467259 ; E_FAIL
	Return $aCall[0]
EndFunc

Func __DW_ReleasePtr($pObject)
	If $pObject = 0 Then Return 1
	DllCallAddress('dword:stdcall', __DW_Slot($pObject, 2), 'ptr', $pObject)
	Return 1
EndFunc

Func __DW_Guid($tGuid, $sGuid)
	Local $a = StringSplit(StringRegExpReplace($sGuid, '[{}]', ''), '-')
	If $a[0] < 5 Then Return SetError(2, 0, 0)
	DllStructSetData($tGuid, 'Data1', Number('0x' & $a[1]))
	DllStructSetData($tGuid, 'Data2', Number('0x' & $a[2]))
	DllStructSetData($tGuid, 'Data3', Number('0x' & $a[3]))
	Local $s4 = $a[4] & $a[5]
	For $k = 1 To 8
		DllStructSetData($tGuid, 'Data4', Number('0x' & StringMid($s4, $k * 2 - 1, 2)), $k)
	Next
	Return 1
EndFunc

; Best string of an IDWriteLocalizedStrings: "en-us" when present, otherwise index 0.
Func __DW_LocalizedString($pStrings)
	Local $iCount = DllCallAddress('uint:stdcall', __DW_Slot($pStrings, __DW_SlotOf($tagDW_IDWriteLocalizedStrings, 'GetCount')), 'ptr', $pStrings)[0]
	If $iCount < 1 Then Return ""
	Local $iIndex = 0
	Local $tIndex = DllStructCreate('uint'), $tExists = DllStructCreate('int')
	Local $aCall = DllCallAddress('long:stdcall', __DW_Slot($pStrings, __DW_SlotOf($tagDW_IDWriteLocalizedStrings, 'FindLocaleName')), _
			'ptr', $pStrings, 'wstr', 'en-us', 'ptr', DllStructGetPtr($tIndex), 'ptr', DllStructGetPtr($tExists))
	If __DW_Hr($aCall) = 0 And DllStructGetData($tExists, 1) <> 0 Then
		Local $iFound = DllStructGetData($tIndex, 1)
		If $iFound < $iCount Then $iIndex = $iFound
	EndIf
	Local $tLen = DllStructCreate('uint')
	$aCall = DllCallAddress('long:stdcall', __DW_Slot($pStrings, __DW_SlotOf($tagDW_IDWriteLocalizedStrings, 'GetStringLength')), _
			'ptr', $pStrings, 'uint', $iIndex, 'ptr', DllStructGetPtr($tLen))
	If __DW_Hr($aCall) <> 0 Then Return ""
	Local $iLen = DllStructGetData($tLen, 1)
	If $iLen < 1 Then Return ""
	Local $tBuf = DllStructCreate('wchar[' & ($iLen + 1) & ']')
	$aCall = DllCallAddress('long:stdcall', __DW_Slot($pStrings, __DW_SlotOf($tagDW_IDWriteLocalizedStrings, 'GetString')), _
			'ptr', $pStrings, 'uint', $iIndex, 'ptr', DllStructGetPtr($tBuf), 'uint', $iLen + 1)
	If __DW_Hr($aCall) <> 0 Then Return ""
	Return DllStructGetData($tBuf, 1)
EndFunc

; #FUNCTION# ====================================================================================================================
; Name ..........: _DW_Alive
; Description ...: Whether a handle is still valid (slot alive, generation match).
; Syntax ........: _DW_Alive($h)
; Parameters ....: $h - Any handle.
; Return values .: True or False.
; Author ........: Numeric1
; ===============================================================================================================================
Func _DW_Alive($h)
	__DW_EnsureInit()
	Return (__DW_Resolve($h) > 0)
EndFunc   ;==>_DW_Alive

; #FUNCTION# ====================================================================================================================
; Name ..........: _DW_Ptr
; Description ...: Raw COM pointer behind a handle, for interop with another UDF.
; Syntax ........: _DW_Ptr($h)
; Parameters ....: $h - Any DWriteEx handle.
; Return values .: The interface pointer, or 0 with @error = 2 for a dead handle.
; Author ........: Numeric1
; Remarks .......: Escape hatch by design: the pointer is valid only while the
;                  handle lives (it is what _D2X_RT_DrawText expects as format).
; ===============================================================================================================================
Func _DW_Ptr($h)
	Local $i = __DW_Resolve($h)
	If $i = 0 Then Return SetError(2, 0, 0)
	Return $aDW_Ptr[$i]
EndFunc   ;==>_DW_Ptr

; #FUNCTION# ====================================================================================================================
; Name ..........: _DW_Release
; Description ...: Releases one handle (COM object released, slot gets a new generation).
; Syntax ........: _DW_Release($h)
; Parameters ....: $h - A handle from any _DW_ creation function.
; Return values .: Success: 1. Failure: 0 with @error = 2 (dead or invalid handle).
; Author ........: Numeric1
; ===============================================================================================================================
Func _DW_Release($h)
	__DW_EnsureInit()
	Local $i = __DW_Resolve($h)
	If $i = 0 Then Return SetError(2, 0, 0)
	__DW_ReleasePtr($aDW_Ptr[$i])
	$aDW_Used[$i] = False
	$aDW_Ptr[$i] = 0
	$aDW_Kind[$i] = 0
	$aDW_Gen[$i] += 1
	Return 1
EndFunc   ;==>_DW_Release

; #FUNCTION# ====================================================================================================================
; Name ..........: _DW_CreateFactory
; Description ...: Creates the DirectWrite factory (DWriteCreateFactory), root of every object.
; Syntax ........: _DW_CreateFactory([$iType = 0])
; Parameters ....: $iType - 0 shared (default), 1 isolated.
; Return values .: Success: the factory handle. Failure: 0 with @error = 1 (DllCall) or 2 (@extended = HRESULT).
; Author ........: Numeric1
; Remarks .......: dwrite.dll is kept loaded for the whole process (DllOpen).
; ===============================================================================================================================
Func _DW_CreateFactory($iType = 0)
	__DW_EnsureInit()
	If Not __DW_EnsureDll() Then Return SetError(1, 0, 0)
	Local $tIID = DllStructCreate('dword Data1; word Data2; word Data3; byte Data4[8]')
	__DW_Guid($tIID, $sIID_DW_Factory)
	Local $tFactory = DllStructCreate('ptr')
	Local $aCall = DllCall($hDW_Dll, 'long', 'DWriteCreateFactory', 'int', $iType, _
			'ptr', DllStructGetPtr($tIID), 'ptr', DllStructGetPtr($tFactory))
	If @error Then Return SetError(1, @error, 0)
	If $aCall[0] <> 0 Then Return SetError(2, $aCall[0], 0)
	Local $pFactory = DllStructGetData($tFactory, 1)
	If Not $pFactory Then Return SetError(2, 0, 0)
	Return __DW_Attach($pFactory, $DW_KIND_FACTORY)
EndFunc   ;==>_DW_CreateFactory

; #FUNCTION# ====================================================================================================================
; Name ..........: _DW_Factory_GetSystemFontCollection
; Description ...: The collection of fonts installed on the machine.
; Syntax ........: _DW_Factory_GetSystemFontCollection($hFactory)
; Parameters ....: $hFactory - From _DW_CreateFactory.
; Return values .: Success: the font collection handle. Failure: 0 with @error = 2 (@extended = HRESULT).
; Author ........: Numeric1
; ===============================================================================================================================
Func _DW_Factory_GetSystemFontCollection($hFactory)
	Local $i = __DW_Resolve($hFactory, $DW_KIND_FACTORY)
	If $i = 0 Then Return SetError(2, 0, 0)
	Local $tOut = DllStructCreate('ptr')
	Local $aCall = DllCallAddress('long:stdcall', __DW_Slot($aDW_Ptr[$i], __DW_SlotOf($tagDW_IDWriteFactory, 'GetSystemFontCollection')), _
			'ptr', $aDW_Ptr[$i], 'ptr', DllStructGetPtr($tOut), 'bool', False)
	Local $hr = __DW_Hr($aCall)
	$iDW_LastHr = $hr
	If $hr <> 0 Or DllStructGetData($tOut, 1) = 0 Then Return SetError(2, $hr, 0)
	Return __DW_Attach(DllStructGetData($tOut, 1), $DW_KIND_COLLECTION)
EndFunc   ;==>_DW_Factory_GetSystemFontCollection

; #FUNCTION# ====================================================================================================================
; Name ..........: _DW_FontCollection_GetFamilyCount
; Description ...: Number of font families in a collection.
; Syntax ........: _DW_FontCollection_GetFamilyCount($hCollection)
; Parameters ....: $hCollection - From _DW_Factory_GetSystemFontCollection.
; Return values .: The count, or -1 with @error = 2.
; Author ........: Numeric1
; ===============================================================================================================================
Func _DW_FontCollection_GetFamilyCount($hCollection)
	Local $i = __DW_Resolve($hCollection, $DW_KIND_COLLECTION)
	If $i = 0 Then Return SetError(2, 0, -1)
	Return DllCallAddress('uint:stdcall', __DW_Slot($aDW_Ptr[$i], __DW_SlotOf($tagDW_IDWriteFontCollection, 'GetFontFamilyCount')), 'ptr', $aDW_Ptr[$i])[0]
EndFunc   ;==>_DW_FontCollection_GetFamilyCount

; #FUNCTION# ====================================================================================================================
; Name ..........: _DW_FontCollection_GetFamilyName
; Description ...: Name of one font family of a collection (the "en-us" name when the family provides it).
; Syntax ........: _DW_FontCollection_GetFamilyName($hCollection, $iIndex)
; Parameters ....: $hCollection - From _DW_Factory_GetSystemFontCollection.
;                  $iIndex      - 0-based family index, 0 .. _DW_FontCollection_GetFamilyCount - 1.
; Return values .: Success: the family name ("Arial", "Segoe UI"...).
;                  Failure: "" with @error = 2 (@extended = HRESULT when the call failed).
; Author ........: Numeric1
; Remarks .......: The collection is not sorted: use the index returned by a loop over the count.
; Related .......: _DW_FontCollection_GetFamilyCount, _DW_Factory_CreateTextFormat
; ===============================================================================================================================
Func _DW_FontCollection_GetFamilyName($hCollection, $iIndex)
	Local $i = __DW_Resolve($hCollection, $DW_KIND_COLLECTION)
	If $i = 0 Then Return SetError(2, 0, "")
	$iIndex = Int($iIndex)
	If $iIndex < 0 Then Return SetError(2, 0, "")
	Local $iCount = _DW_FontCollection_GetFamilyCount($hCollection)
	If $iIndex >= $iCount Then Return SetError(2, 0, "")
	Local $tFamily = DllStructCreate('ptr')
	Local $aCall = DllCallAddress('long:stdcall', __DW_Slot($aDW_Ptr[$i], __DW_SlotOf($tagDW_IDWriteFontCollection, 'GetFontFamily')), _
			'ptr', $aDW_Ptr[$i], 'uint', $iIndex, 'ptr', DllStructGetPtr($tFamily))
	Local $hr = __DW_Hr($aCall)
	$iDW_LastHr = $hr
	Local $pFamily = DllStructGetData($tFamily, 1)
	If $hr <> 0 Or $pFamily = 0 Then Return SetError(2, $hr, "")
	Local $tNames = DllStructCreate('ptr')
	$aCall = DllCallAddress('long:stdcall', __DW_Slot($pFamily, __DW_SlotOf($tagDW_IDWriteFontFamily, 'GetFamilyNames')), _
			'ptr', $pFamily, 'ptr', DllStructGetPtr($tNames))
	$hr = __DW_Hr($aCall)
	$iDW_LastHr = $hr
	__DW_ReleasePtr($pFamily)
	Local $pNames = DllStructGetData($tNames, 1)
	If $hr <> 0 Or $pNames = 0 Then Return SetError(2, $hr, "")
	Local $sName = __DW_LocalizedString($pNames)
	__DW_ReleasePtr($pNames)
	If $sName = "" Then Return SetError(2, 0, "")
	Return $sName
EndFunc   ;==>_DW_FontCollection_GetFamilyName

; #FUNCTION# ====================================================================================================================
; Name ..........: _DW_Factory_CreateTextFormat
; Description ...: A text format: font family, size, weight, style, stretch.
; Syntax ........: _DW_Factory_CreateTextFormat($hFactory, $sFamily, $fSize[, $iWeight = 400[, $iStyle = 0[, $iStretch = 5]]])
; Parameters ....: $hFactory - From _DW_CreateFactory.
;                  $sFamily  - Font family ("Arial", "Segoe UI"...).
;                  $fSize    - Size in DIPs.
;                  $iWeight  - DWRITE_FONT_WEIGHT (400 normal, 700 bold).
;                  $iStyle   - DWRITE_FONT_STYLE (0 normal, 1 oblique, 2 italic).
;                  $iStretch - DWRITE_FONT_STRETCH (5 normal).
; Return values .: Success: the format handle. Failure: 0 with @error = 2 (@extended = HRESULT).
; Author ........: Numeric1
; Remarks .......: The system collection and the "en-us" locale are passed explicitly:
;                  with a NULL collection CreateTextFormat answers E_INVALIDARG on this
;                  Windows build (measured).
; ===============================================================================================================================
Func _DW_Factory_CreateTextFormat($hFactory, $sFamily, $fSize, $iWeight = 400, $iStyle = 0, $iStretch = 5)
	Local $i = __DW_Resolve($hFactory, $DW_KIND_FACTORY)
	If $i = 0 Then Return SetError(2, 0, 0)
	Local $pFactory = $aDW_Ptr[$i]
	Local $hColl = _DW_Factory_GetSystemFontCollection($hFactory)
	If $hColl = 0 Then Return SetError(2, 0, 0)
	Local $pColl = $aDW_Ptr[__DW_Resolve($hColl, $DW_KIND_COLLECTION)]
	Local $tFamily = DllStructCreate('wchar[' & (StringLen($sFamily) + 1) & ']')
	DllStructSetData($tFamily, 1, $sFamily)
	Local $tLocale = DllStructCreate('wchar[16]')
	DllStructSetData($tLocale, 1, 'en-us')
	Local $tOut = DllStructCreate('ptr')
	Local $aCall = DllCallAddress('long:stdcall', __DW_Slot($pFactory, __DW_SlotOf($tagDW_IDWriteFactory, 'CreateTextFormat')), _
			'ptr', $pFactory, 'ptr', DllStructGetPtr($tFamily), 'ptr', $pColl, 'dword', $iWeight, 'dword', $iStyle, _
			'dword', $iStretch, 'float', $fSize, 'ptr', DllStructGetPtr($tLocale), 'ptr', DllStructGetPtr($tOut))
	Local $hr = __DW_Hr($aCall)
	$iDW_LastHr = $hr
	_DW_Release($hColl)
	If $hr <> 0 Or DllStructGetData($tOut, 1) = 0 Then Return SetError(2, $hr, 0)
	Return __DW_Attach(DllStructGetData($tOut, 1), $DW_KIND_FORMAT)
EndFunc   ;==>_DW_Factory_CreateTextFormat

; #FUNCTION# ====================================================================================================================
; Name ..........: _DW_TextFormat_SetTextAlignment
; Description ...: Horizontal alignment (leading 0, trailing 1, center 2).
; Syntax ........: _DW_TextFormat_SetTextAlignment($hFormat, $iAlign)
; Parameters ....: $hFormat - A text format. $iAlign - DWRITE_TEXT_ALIGNMENT.
; Return values .: Success: 1. Failure: 0 with @error = 2 (@extended = HRESULT).
; Author ........: Numeric1
; ===============================================================================================================================
Func _DW_TextFormat_SetTextAlignment($hFormat, $iAlign)
	Local $i = __DW_Resolve($hFormat, $DW_KIND_FORMAT)
	If $i = 0 Then Return SetError(2, 0, 0)
	Local $aCall = DllCallAddress('long:stdcall', __DW_Slot($aDW_Ptr[$i], __DW_SlotOf($tagDW_IDWriteTextFormat, 'SetTextAlignment')), _
			'ptr', $aDW_Ptr[$i], 'dword', $iAlign)
	Local $hr = __DW_Hr($aCall)
	If $hr <> 0 Then Return SetError(2, $hr, 0)
	Return 1
EndFunc   ;==>_DW_TextFormat_SetTextAlignment

; #FUNCTION# ====================================================================================================================
; Name ..........: _DW_TextFormat_GetTextAlignment
; Description ...: Current horizontal alignment.
; Syntax ........: _DW_TextFormat_GetTextAlignment($hFormat)
; Parameters ....: $hFormat - A text format.
; Return values .: The DWRITE_TEXT_ALIGNMENT value, or -1 with @error = 2.
; Author ........: Numeric1
; ===============================================================================================================================
Func _DW_TextFormat_GetTextAlignment($hFormat)
	Local $i = __DW_Resolve($hFormat, $DW_KIND_FORMAT)
	If $i = 0 Then Return SetError(2, 0, -1)
	Return DllCallAddress('uint:stdcall', __DW_Slot($aDW_Ptr[$i], __DW_SlotOf($tagDW_IDWriteTextFormat, 'GetTextAlignment')), 'ptr', $aDW_Ptr[$i])[0]
EndFunc   ;==>_DW_TextFormat_GetTextAlignment

; #FUNCTION# ====================================================================================================================
; Name ..........: _DW_TextFormat_SetParagraphAlignment
; Description ...: Vertical alignment (near 0, far 1, center 2).
; Syntax ........: _DW_TextFormat_SetParagraphAlignment($hFormat, $iAlign)
; Parameters ....: $hFormat - A text format. $iAlign - DWRITE_PARAGRAPH_ALIGNMENT.
; Return values .: Success: 1. Failure: 0 with @error = 2 (@extended = HRESULT).
; Author ........: Numeric1
; ===============================================================================================================================
Func _DW_TextFormat_SetParagraphAlignment($hFormat, $iAlign)
	Local $i = __DW_Resolve($hFormat, $DW_KIND_FORMAT)
	If $i = 0 Then Return SetError(2, 0, 0)
	Local $aCall = DllCallAddress('long:stdcall', __DW_Slot($aDW_Ptr[$i], __DW_SlotOf($tagDW_IDWriteTextFormat, 'SetParagraphAlignment')), _
			'ptr', $aDW_Ptr[$i], 'dword', $iAlign)
	Local $hr = __DW_Hr($aCall)
	If $hr <> 0 Then Return SetError(2, $hr, 0)
	Return 1
EndFunc   ;==>_DW_TextFormat_SetParagraphAlignment

; #FUNCTION# ====================================================================================================================
; Name ..........: _DW_TextFormat_GetParagraphAlignment
; Description ...: Current vertical alignment.
; Syntax ........: _DW_TextFormat_GetParagraphAlignment($hFormat)
; Parameters ....: $hFormat - A text format.
; Return values .: The DWRITE_PARAGRAPH_ALIGNMENT value, or -1 with @error = 2.
; Author ........: Numeric1
; ===============================================================================================================================
Func _DW_TextFormat_GetParagraphAlignment($hFormat)
	Local $i = __DW_Resolve($hFormat, $DW_KIND_FORMAT)
	If $i = 0 Then Return SetError(2, 0, -1)
	Return DllCallAddress('uint:stdcall', __DW_Slot($aDW_Ptr[$i], __DW_SlotOf($tagDW_IDWriteTextFormat, 'GetParagraphAlignment')), 'ptr', $aDW_Ptr[$i])[0]
EndFunc   ;==>_DW_TextFormat_GetParagraphAlignment

; #FUNCTION# ====================================================================================================================
; Name ..........: _DW_TextFormat_SetWordWrapping
; Description ...: Wrap or not (DWRITE_WORD_WRAPPING: 0 wrap, 1 no wrap).
; Syntax ........: _DW_TextFormat_SetWordWrapping($hFormat, $iWrap)
; Parameters ....: $hFormat - A text format. $iWrap - DWRITE_WORD_WRAPPING.
; Return values .: Success: 1. Failure: 0 with @error = 2 (@extended = HRESULT).
; Author ........: Numeric1
; ===============================================================================================================================
Func _DW_TextFormat_SetWordWrapping($hFormat, $iWrap)
	Local $i = __DW_Resolve($hFormat, $DW_KIND_FORMAT)
	If $i = 0 Then Return SetError(2, 0, 0)
	Local $aCall = DllCallAddress('long:stdcall', __DW_Slot($aDW_Ptr[$i], __DW_SlotOf($tagDW_IDWriteTextFormat, 'SetWordWrapping')), _
			'ptr', $aDW_Ptr[$i], 'dword', $iWrap)
	Local $hr = __DW_Hr($aCall)
	If $hr <> 0 Then Return SetError(2, $hr, 0)
	Return 1
EndFunc   ;==>_DW_TextFormat_SetWordWrapping

; #FUNCTION# ====================================================================================================================
; Name ..........: _DW_TextFormat_GetWordWrapping
; Description ...: Current wrapping mode.
; Syntax ........: _DW_TextFormat_GetWordWrapping($hFormat)
; Parameters ....: $hFormat - A text format.
; Return values .: The DWRITE_WORD_WRAPPING value, or -1 with @error = 2.
; Author ........: Numeric1
; ===============================================================================================================================
Func _DW_TextFormat_GetWordWrapping($hFormat)
	Local $i = __DW_Resolve($hFormat, $DW_KIND_FORMAT)
	If $i = 0 Then Return SetError(2, 0, -1)
	Return DllCallAddress('uint:stdcall', __DW_Slot($aDW_Ptr[$i], __DW_SlotOf($tagDW_IDWriteTextFormat, 'GetWordWrapping')), 'ptr', $aDW_Ptr[$i])[0]
EndFunc   ;==>_DW_TextFormat_GetWordWrapping

; #FUNCTION# ====================================================================================================================
; Name ..........: _DW_Factory_CreateTextLayout
; Description ...: Lays out a text with a format in a box (measures and draws).
; Syntax ........: _DW_Factory_CreateTextLayout($hFactory, $sText, $hFormat, $fMaxWidth, $fMaxHeight)
; Parameters ....: $hFactory - From _DW_CreateFactory.
;                  $sText    - The text (may contain @CRLF).
;                  $hFormat  - From _DW_Factory_CreateTextFormat.
;                  $fMaxWidth, $fMaxHeight - The box in DIPs.
; Return values .: Success: the layout handle. Failure: 0 with @error = 2 (@extended = HRESULT).
; Author ........: Numeric1
; Related .......: _DW_TextLayout_GetMetrics
; ===============================================================================================================================
Func _DW_Factory_CreateTextLayout($hFactory, $sText, $hFormat, $fMaxWidth, $fMaxHeight)
	Local $i = __DW_Resolve($hFactory, $DW_KIND_FACTORY), $j = __DW_Resolve($hFormat, $DW_KIND_FORMAT)
	If $i = 0 Or $j = 0 Then Return SetError(2, 0, 0)
	Local $tOut = DllStructCreate('ptr')
	Local $aCall = DllCallAddress('long:stdcall', __DW_Slot($aDW_Ptr[$i], __DW_SlotOf($tagDW_IDWriteFactory, 'CreateTextLayout')), _
			'ptr', $aDW_Ptr[$i], 'wstr', $sText, 'uint', StringLen($sText), 'ptr', $aDW_Ptr[$j], _
			'float', $fMaxWidth, 'float', $fMaxHeight, 'ptr', DllStructGetPtr($tOut))
	Local $hr = __DW_Hr($aCall)
	$iDW_LastHr = $hr
	If $hr <> 0 Or DllStructGetData($tOut, 1) = 0 Then Return SetError(2, $hr, 0)
	Return __DW_Attach(DllStructGetData($tOut, 1), $DW_KIND_LAYOUT)
EndFunc   ;==>_DW_Factory_CreateTextLayout

; #FUNCTION# ====================================================================================================================
; Name ..........: _DW_TextLayout_GetMetrics
; Description ...: Measured geometry of a laid-out text.
; Syntax ........: _DW_TextLayout_GetMetrics($hLayout)
; Parameters ....: $hLayout - From _DW_Factory_CreateTextLayout.
; Return values .: Success: array [left, top, width, height, lineCount].
;                  Failure: 0 with @error = 2 (@extended = HRESULT).
; Author ........: Numeric1
; ===============================================================================================================================
Func _DW_TextLayout_GetMetrics($hLayout)
	Local $i = __DW_Resolve($hLayout, $DW_KIND_LAYOUT)
	If $i = 0 Then Return SetError(2, 0, 0)
	Local $tMetrics = DllStructCreate($tagDW_TEXT_METRICS)
	Local $aCall = DllCallAddress('long:stdcall', __DW_Slot($aDW_Ptr[$i], __DW_SlotOf($tagDW_IDWriteTextLayout, 'GetMetrics')), _
			'ptr', $aDW_Ptr[$i], 'ptr', DllStructGetPtr($tMetrics))
	Local $hr = __DW_Hr($aCall)
	If $hr <> 0 Then Return SetError(2, $hr, 0)
	Local $a[5] = [DllStructGetData($tMetrics, 'Left'), DllStructGetData($tMetrics, 'Top'), _
			DllStructGetData($tMetrics, 'Width'), DllStructGetData($tMetrics, 'Height'), DllStructGetData($tMetrics, 'LineCount')]
	Return $a
EndFunc   ;==>_DW_TextLayout_GetMetrics

; #FUNCTION# ====================================================================================================================
; Name ..........: _DW_TextLayout_DetermineMinWidth
; Description ...: Narrowest width the text can take without breaking words.
; Syntax ........: _DW_TextLayout_DetermineMinWidth($hLayout)
; Parameters ....: $hLayout - A text layout.
; Return values .: The minimum width in DIPs, or -1 with @error = 2 (@extended = HRESULT).
; Author ........: Numeric1
; ===============================================================================================================================
Func _DW_TextLayout_DetermineMinWidth($hLayout)
	Local $i = __DW_Resolve($hLayout, $DW_KIND_LAYOUT)
	If $i = 0 Then Return SetError(2, 0, -1)
	Local $tMin = DllStructCreate('float')
	Local $aCall = DllCallAddress('long:stdcall', __DW_Slot($aDW_Ptr[$i], __DW_SlotOf($tagDW_IDWriteTextLayout, 'DetermineMinWidth')), _
			'ptr', $aDW_Ptr[$i], 'ptr', DllStructGetPtr($tMin))
	Local $hr = __DW_Hr($aCall)
	If $hr <> 0 Then Return SetError(2, $hr, -1)
	Return DllStructGetData($tMin, 1)
EndFunc   ;==>_DW_TextLayout_DetermineMinWidth





